import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show kReleaseMode, visibleForTesting;

import 'app.dart';
import 'app_context.dart';
import 'core/i18n/i18n.dart';
import 'core/logging/app_logger.dart';
import 'core/logging/error_reporting.dart';
import 'core/models.dart';
import 'core/platform/platform_services.dart';
import 'core/storage/app_paths.dart';
import 'core/storage/atomic_file_writer.dart';
import 'core/storage/book_store.dart';
import 'core/storage/chapter_store.dart';
import 'core/storage/export_service.dart';
import 'core/storage/export_snapshot_store.dart';
import 'core/storage/instance_lock.dart';
import 'core/storage/library_store.dart';
import 'state/editor_controller.dart';
import 'state/export_controller.dart';
import 'state/library_controller.dart';
import 'state/settings_controller.dart';
import 'ui/page_frame.dart';
import 'ui/storage_permission_screen.dart';
import 'ui/window_title_bar.dart';
import 'ui/workspace_shell.dart';
import 'ui/theme/tokens.dart';

/// 进程入口：装配平台层、日志、全局错误捕获、单实例锁、存储与控制器（PLAN.md §5.2 / §5.7）。
void main() {
  runWithErrorLogging(_bootstrap);
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  installGlobalErrorHandlers();
  if (kReleaseMode) {
    ErrorWidget.builder = (FlutterErrorDetails details) => ColoredBox(
      color: AppColors.paper,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '界面渲染出现异常，详细信息已写入错误日志。',
            style: TextStyle(color: AppColors.textOnPaper, fontSize: 14),
          ),
        ),
      ),
    );
  }

  final PlatformServices platform = createPlatformServices();
  await bootstrapWithPlatform(platform);
}

/// 启动门禁编排：需要外置存储权限且尚未授权时先挂载权限引导页，授权后再继续完整启动。
@visibleForTesting
Future<void> bootstrapWithPlatform(
  PlatformServices platform, {
  void Function(Widget app)? mountApp,
  Future<void> Function(PlatformServices platform)? onContinue,
}) async {
  final void Function(Widget app) mount = mountApp ?? runApp;
  final Future<void> Function(PlatformServices platform) proceed =
      onContinue ??
      (PlatformServices p) => continueBootstrapWithPlatform(p, mountApp: mount);

  Future<void>? inFlight;
  Future<void> runContinueOnce() => inFlight ??= proceed(platform);

  if (platform.requiresStoragePermission &&
      !await platform.hasStoragePermission()) {
    mount(
      StoragePermissionScreen(
        platform: platform,
        onGranted: () => unawaited(runContinueOnce()),
      ),
    );
    return;
  }
  await runContinueOnce();
}

/// 权限就绪后的主启动流程：落盘目录初始化、日志、桌面单实例锁、存储与控制器装配。
@visibleForTesting
Future<void> continueBootstrapWithPlatform(
  PlatformServices platform, {
  void Function(Widget app)? mountApp,
  InstanceLock Function(String filePath)? instanceLockFactory,
}) async {
  final void Function(Widget app) mount = mountApp ?? runApp;
  final Directory documentsRoot = await platform.documentsRoot();
  final Directory defaultDataRoot = await platform.defaultDataRoot();
  final Directory dataRoot = await platform.dataRoot();
  final AppPaths paths = AppPaths(
    dataRoot: dataRoot,
    documentsRoot: documentsRoot,
    defaultDataRoot: defaultDataRoot,
  );
  await paths.ensureLayout();
  await AppLogger.instance.init(Directory(paths.logsDir));
  AppLogger.instance.info('app.start', <String, Object?>{
    'platform': platform.platformLabel,
    'dataRoot': paths.dataRootPath,
    'pid': pid,
  });

  final InstanceLock lock = (instanceLockFactory ?? InstanceLock.new)(
    paths.instanceLockFile.path,
  );
  if (platform.usesInstanceLockFile && !await lock.tryAcquire()) {
    await platform.initialize();
    await platform.setWindowTitle('不白写作已在运行');
    mount(_AlreadyRunningApp(platform: platform));
    return;
  }

  const AtomicFileWriter writer = AtomicFileWriter();
  final SettingsStore settingsStore = SettingsStore(paths, writer);
  final AppSettings settings = await settingsStore.load();

  final double? width = settings.windowWidth;
  final double? height = settings.windowHeight;
  final WindowGeometry? geometry = (width != null && height != null)
      ? WindowGeometry(
          x: settings.windowX ?? 0,
          y: settings.windowY ?? 0,
          width: width,
          height: height,
          maximized: settings.windowMaximized,
        )
      : null;
  await platform.initialize(
    geometry: geometry,
    maximized: settings.windowMaximized,
  );
  await platform.setMinimumWindowSize(const Size(800, 600));

  final ChapterStore chapterStore = ChapterStore(paths);
  final BookStore bookStore = BookStore(paths, writer, chapterStore);
  final LibraryStore libraryStore = LibraryStore(paths, writer);
  final ExportService exports = ExportService(paths, writer);

  final SettingsController settingsController = SettingsController(
    store: settingsStore,
    initial: settings,
  );
  final LibraryController library = LibraryController(
    paths: paths,
    libraryStore: libraryStore,
    bookStore: bookStore,
    chapterStore: chapterStore,
    settings: settingsController,
  );
  final EditorController editor = EditorController(
    chapters: chapterStore,
    books: bookStore,
    exports: exports,
    library: library,
    settings: settingsController,
  );

  // i18n：先扫描外部语言包（languages/*.json），再应用持久化的语言选择；
  // 坏语言包逐个记日志跳过，不阻断启动。
  final I18nController i18n = I18nController();
  final List<String> languageErrors = await i18n.loadExternal(
    Directory(paths.languagesDir),
  );
  for (final String error in languageErrors) {
    AppLogger.instance.warn('i18n.pack.skipped', error);
  }
  if (!i18n.applySaved(settings.language)) {
    AppLogger.instance.warn('i18n.language.unknown', settings.language);
  }

  // 崩溃恢复必须在书架页面加载之前：恢复后的正文长度会影响书架字数统计。
  final List<RecoveryRecord> recovered = <RecoveryRecord>[];
  final LibraryIndex rawLibrary = await libraryStore.loadOrRebuild(bookStore);
  for (final BookSummary summary in rawLibrary.books) {
    final BookIndex book = await bookStore.load(summary);
    recovered.addAll(await chapterStore.recover(book));
  }
  if (recovered.isNotEmpty) {
    AppLogger.instance.warn('app.recover.applied', <String, Object?>{
      'count': recovered.length,
      'chapters': recovered
          .map(
            (RecoveryRecord record) =>
                '${record.chapterTitle}:${record.source}',
          )
          .join(', '),
    });
  }

  // 崩溃恢复的记录传进 AppContext，书架首帧弹提示（Q12）。
  final List<RecoveryRecord> restored = recovered
      .where((RecoveryRecord record) => record.source != 'missing')
      .toList(growable: false);

  // 恢复后的正文可能与索引里的字数不一致，重建受影响书的统计（不改正文）。
  if (restored.isNotEmpty) {
    final LibraryIndex index = await libraryStore.load();
    final Set<String> affected = restored
        .map((RecoveryRecord record) => record.bookId)
        .toSet();
    for (final BookSummary summary in index.books) {
      if (!affected.contains(summary.id)) continue;
      final BookIndex book = await bookStore.load(summary);
      await bookStore.refreshWordCounts(book);
      summary
        ..volumeCount = book.volumes.length
        ..chapterCount = book.allChapters.length
        ..wordCount = book.totalWordCount
        ..updatedAt = DateTime.now();
    }
    await libraryStore.save(index);
  }

  final ExportController exporter = ExportController(
    reader: ExportSnapshotStore(paths),
    editor: editor,
    library: library,
    settings: settingsController,
    service: exports,
  );

  final AppContext context = AppContext(
    platform: platform,
    paths: paths,
    libraryStore: libraryStore,
    settingsStore: settingsStore,
    bookStore: bookStore,
    chapterStore: chapterStore,
    exports: exports,
    settings: settingsController,
    library: library,
    editor: editor,
    i18n: i18n,
    instanceLock: lock,
    recoveredChapterCount: restored.length,
    exporter: exporter,
  );

  await library.load();

  // 验收辅助：NWW_DEV_PAGE=editor|catalog 从工作区启动，settings 在书架上
  // 自动弹出同一个设置选单；都不影响默认书架入口。
  Widget? devHome;
  final String devPage = Platform.environment['NWW_DEV_PAGE'] ?? '';
  if (devPage == 'settings') {
    devHome = WorkspaceShell(
      library: context.library,
      editor: context.editor,
      exporter: context.exporter,
      settings: context.settings,
      i18n: context.i18n,
      platform: context.platform,
      paths: context.paths,
      uiGuards: context.uiGuards,
      recoveredChapterCount: context.recoveredChapterCount,
      autoOpenSettings: true,
    );
  } else if (devPage.isNotEmpty) {
    final List<BookSummary> books = library.books;
    if (books.isNotEmpty) {
      final BookIndex book = await library.openBook(books.first);
      if (devPage == 'editor' || devPage == 'catalog') {
        // catalog 旧验收入口也映射到统一标签工作区；空作品同样可以打开。
        devHome = WorkspaceShell(
          library: context.library,
          editor: context.editor,
          exporter: context.exporter,
          settings: context.settings,
          i18n: context.i18n,
          platform: context.platform,
          paths: context.paths,
          uiGuards: context.uiGuards,
          recoveredChapterCount: context.recoveredChapterCount,
          initialBook: book,
        );
        final String devType = Platform.environment['NWW_DEV_TYPE'] ?? '';
        if (devType.isNotEmpty) {
          void prefill() {
            if (!editor.hasChapter || editor.loading) return;
            editor.removeListener(prefill);
            final String text = '${editor.text.text}$devType';
            editor.text.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }

          editor.addListener(prefill);
        }
      }
    }
  }

  mount(NoWhiteWriterApp(app: context, home: devHome));
}

/// 第二个实例：不抢锁、不写数据，只提示切回已有的窗口。
class _AlreadyRunningApp extends StatelessWidget {
  const _AlreadyRunningApp({required this.platform});
  final PlatformServices platform;

  @override
  Widget build(BuildContext context) {
    return FluentApp(
      title: '不白写作已在运行',
      debugShowCheckedModeBanner: false,
      theme: buildFluentTheme(AppThemeData.light),
      darkTheme: buildFluentTheme(AppThemeData.dark),
      themeMode: ThemeMode.system,
      locale: const Locale('zh'),
      localizationsDelegates: FluentLocalizations.localizationsDelegates,
      supportedLocales: FluentLocalizations.supportedLocales,
      builder: (context, child) => WindowFrame(
        platform: platform,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (BuildContext context) => Container(
          color: tabBarSurfaceColor(context),
          child: Column(
            children: [
              WindowTitleBar(
                platform: platform,
                leading: const WindowBrand(title: '不白写作已在运行'),
                draggableLeading: true,
              ),
              Expanded(
                child: AppPageFrame(
                  platform: platform,
                  child: ScaffoldPage(
                    content: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(FluentIcons.info, size: 40),
                            const SizedBox(height: 16),
                            const Text(
                              '不白写作已经在运行了',
                              style: TextStyle(fontSize: 18),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '请从任务栏切回刚才的窗口；这一份实例不会再动磁盘上的作品。',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: mutedTextColor(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
