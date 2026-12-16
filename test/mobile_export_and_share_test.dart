import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/app_context.dart';
import 'package:no_white_writer/core/chapter_numbering.dart';
import 'package:no_white_writer/core/i18n/i18n.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/storage/app_paths.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/core/storage/book_store.dart';
import 'package:no_white_writer/core/storage/chapter_store.dart';
import 'package:no_white_writer/core/storage/data_directory_config.dart';
import 'package:no_white_writer/core/storage/export_service.dart';
import 'package:no_white_writer/core/storage/export_snapshot_store.dart';
import 'package:no_white_writer/core/storage/instance_lock.dart';
import 'package:no_white_writer/core/storage/library_store.dart';
import 'package:no_white_writer/state/editor_controller.dart';
import 'package:no_white_writer/state/export_controller.dart';
import 'package:no_white_writer/state/library_controller.dart';
import 'package:no_white_writer/state/settings_controller.dart';
import 'package:no_white_writer/ui/export_actions.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'support/app_harness.dart';
import 'support/fake_platform.dart';
import 'support/page_harness.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

void _configureAndroidPlatform(
  FakePlatformServices platform, {
  Directory? exportDir,
}) {
  platform
    ..isMobile = true
    ..usesDirectExport = true
    ..supportsShareFile = true
    ..supportsRevealInFileManager = false
    ..supportsCustomTitleBar = false
    ..exportDir = exportDir;
}

Future<void> _pickExportFormat(
  WidgetTester tester,
  String parentLabel, {
  String formatLabel = 'TXT (.txt)',
}) async {
  expect(find.text(parentLabel), findsOneWidget);
  await tester.tap(find.text(parentLabel));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('context-submenu-1')), findsOneWidget);
  await tester.tap(find.text(formatLabel));
}

Future<void> _openFilesSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('settings-button')));
  await finishIo(
    tester,
    until: () =>
        find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('settings-category-files')));
  await tester.pumpAndSettle();
}

Future<({AppHarness harness, Directory storageRoot, Directory customVault})>
_createAndroidStorageHarness(WidgetTester tester) async {
  PackageInfo.setMockInitialValues(
    appName: '不白写作',
    packageName: 'no_white_writer',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  tester.view.physicalSize = const Size(400, 840);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late Directory storageRoot;
  late Directory configDir;
  late Directory customVault;
  final AppHarness harness = (await tester.runAsync(() async {
    storageRoot = await Directory.systemTemp.createTemp('nww_android_storage_');
    configDir = await Directory.systemTemp.createTemp('nww_android_cfg_');
    final Directory docsDir = Directory(pathJoin(storageRoot.path, 'Documents'))
      ..createSync(recursive: true);
    final Directory dataRoot = Directory(
      pathJoin(docsDir.path, AppPaths.defaultDataFolderName),
    )..createSync(recursive: true);
    final Directory exportDir = Directory(
      pathJoin(pathJoin(storageRoot.path, 'Download'), '不白写作'),
    );
    customVault = Directory(pathJoin(storageRoot.path, 'CustomVault'))
      ..createSync(recursive: true);

    final AppPaths paths = AppPaths(
      dataRoot: dataRoot,
      documentsRoot: docsDir,
      defaultDataRoot: dataRoot,
    );
    await paths.ensureLayout();
    const AtomicFileWriter writer = AtomicFileWriter();
    final SettingsStore settingsStore = SettingsStore(paths, writer);
    final SettingsController settings = SettingsController(
      store: settingsStore,
      initial: AppSettings(autoIndent: false),
    );
    final ChapterStore chapters = ChapterStore(paths);
    final BookStore books = BookStore(paths, writer, chapters);
    final LibraryStore libraryStore = LibraryStore(paths, writer);
    final LibraryController library = LibraryController(
      paths: paths,
      libraryStore: libraryStore,
      bookStore: books,
      chapterStore: chapters,
      settings: settings,
    );
    final ExportService exports = ExportService(paths, writer);
    final EditorController editor = EditorController(
      chapters: chapters,
      books: books,
      exports: exports,
      library: library,
      settings: settings,
    );
    final I18nController i18n = I18nController();
    await library.load();

    final FakePlatformServices platform = FakePlatformServices(
      root: dataRoot,
      documents: docsDir,
      configDir: configDir,
      defaultDataDir: dataRoot,
      exportDir: exportDir,
    );
    _configureAndroidPlatform(platform, exportDir: exportDir);

    return AppHarness(
      AppContext(
        platform: platform,
        paths: paths,
        libraryStore: libraryStore,
        settingsStore: settingsStore,
        bookStore: books,
        chapterStore: chapters,
        exports: exports,
        settings: settings,
        library: library,
        editor: editor,
        i18n: i18n,
        exporter: ExportController(
          reader: ExportSnapshotStore(paths),
          editor: editor,
          library: library,
          settings: settings,
          service: exports,
        ),
        instanceLock: InstanceLock(pathJoin(dataRoot.path, 'instance.lock')),
      ),
      storageRoot,
      configDir,
    );
  }))!;

  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    bool finished = false;
    Object? failure;
    harness.dispose().then<void>(
      (_) => finished = true,
      onError: (Object error) {
        failure = error;
        finished = true;
      },
    );
    await finishIo(tester, until: () => finished);
    expect(finished, isTrue);
    expect(failure, isNull);
  });

  return (harness: harness, storageRoot: storageRoot, customVault: customVault);
}

void main() {
  group('Android 直存导出与系统分享', () {
    testWidgets('书架整书直存导出（TXT 与 EPUB）跳过目录选择器、落盘默认导出目录并支持分享及失败提示', (
      tester,
    ) async {
      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;
      final downloadsExport = Directory(
        pathJoin(pathJoin(h.root.path, 'Download'), '不白写作'),
      );
      _configureAndroidPlatform(platform, exportDir: downloadsExport);

      final BookSummary summary = (await tester.runAsync(() async {
        final s = await h.app.library.createBook('直存分享书');
        final book = await h.app.library.openBook(s);
        final volume = book.volumes.first;
        final chapter = volume.chapters.first;
        await h.app.library.structure.renameChapter(book, chapter, '开篇');
        await h.app.chapterStore.writeText(
          book.id,
          volume.id,
          chapter.id,
          '直存正文内容',
        );
        return s;
      }))!;

      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      // 1. TXT 直存导出 + 分享成功
      await tapWithMouse(
        tester,
        find.byKey(ValueKey('book-menu-${summary.id}')),
      );
      await tester.pumpAndSettle();
      await _pickExportFormat(tester, '导出本书', formatLabel: 'TXT (.txt)');
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(platform.selectDirectoryCalls, 0);
      expect(find.byKey(const ValueKey('export-share-file')), findsOneWidget);
      expect(find.byKey(const ValueKey('export-open-directory')), findsNothing);

      final String exportedTxtPath = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('export-result-path')),
          )
          .data!;
      expect(File(exportedTxtPath).existsSync(), isTrue);
      expect(
        normalizeDirectoryPath(File(exportedTxtPath).parent.path),
        normalizeDirectoryPath(downloadsExport.path),
      );

      await tester.tap(find.byKey(const ValueKey('export-share-file')));
      await finishIo(tester, until: () => platform.sharedFiles.isNotEmpty);
      expect(platform.sharedFiles, hasLength(1));
      expect(platform.sharedFiles.single.path, exportedTxtPath);
      expect(platform.sharedFiles.single.subject, summary.title);
      expect(find.byKey(const ValueKey('export-share-error')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();

      // 2. EPUB 直存导出 + 分享失败显示 export-share-error
      platform.shareFileResult = false;
      await tapWithMouse(
        tester,
        find.byKey(ValueKey('book-menu-${summary.id}')),
      );
      await tester.pumpAndSettle();
      await _pickExportFormat(tester, '导出本书', formatLabel: 'EPUB (.epub)');
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(platform.selectDirectoryCalls, 0);
      final String exportedEpubPath = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('export-result-path')),
          )
          .data!;
      expect(exportedEpubPath.endsWith('.epub'), isTrue);
      expect(File(exportedEpubPath).existsSync(), isTrue);

      await tester.tap(find.byKey(const ValueKey('export-share-file')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-share-error'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byKey(const ValueKey('export-share-error')), findsOneWidget);
      final String shareErrorText = tester
          .widget<Text>(find.byKey(const ValueKey('export-share-error')))
          .data!;
      expect(shareErrorText, contains('分享文件失败'));
      expect(shareErrorText, isNot(contains('Bad state')));
      expect(find.byKey(const ValueKey('export-result-path')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });

    testWidgets('直存目录解析期间锁定导出忙碌状态拦截并发，且空路径展示可重试错误提示', (tester) async {
      final h = await widgetHarness(tester);
      final downloadsExport = Directory(
        pathJoin(pathJoin(h.root.path, 'Download'), '不白写作'),
      );
      final BookSummary summary = (await tester.runAsync(() async {
        final s = await h.app.library.createBook('直存并发与空路径书');
        final book = await h.app.library.openBook(s);
        final volume = book.volumes.first;
        final chapter = volume.chapters.first;
        await h.app.chapterStore.writeText(
          book.id,
          volume.id,
          chapter.id,
          '测试正文',
        );
        return s;
      }))!;

      late BuildContext pageContext;
      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: Builder(
            builder: (context) {
              pageContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. 解析期间 exporter.busy == true，并发导出被拦截并提示忙碌
      final Completer<String> dirCompleter = Completer<String>();
      final Future<void> firstExport = runInteractiveExport(
        context: pageContext,
        exporter: h.app.exporter,
        buildTarget: () => ExportTarget.book(summary.id),
        label: '导出本书',
        format: ExportFormat.txt,
        fallbackDirectory: h.app.paths.documentsRoot.path,
        resolveDirectDirectory: () => dirCompleter.future,
      );
      await tester.pump();
      expect(h.app.exporter.busy, isTrue);

      final Future<void> concurrentExport = runInteractiveExport(
        context: pageContext,
        exporter: h.app.exporter,
        buildTarget: () => ExportTarget.book(summary.id),
        label: '导出本书',
        format: ExportFormat.txt,
        fallbackDirectory: h.app.paths.documentsRoot.path,
        resolveDirectDirectory: () async => downloadsExport.path,
      );
      await tester.pumpAndSettle();
      expect(find.text('正在导出，请稍候。'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await concurrentExport;

      dirCompleter.complete(downloadsExport.path);
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await firstExport;
      expect(h.app.exporter.busy, isFalse);

      // 2. 空路径触发可重试错误，修复路径后点击重试成功落盘
      String nextDirectPath = '   ';
      unawaited(
        runInteractiveExport(
          context: pageContext,
          exporter: h.app.exporter,
          buildTarget: () => ExportTarget.book(summary.id),
          label: '导出本书',
          format: ExportFormat.txt,
          fallbackDirectory: h.app.paths.documentsRoot.path,
          resolveDirectDirectory: () async => nextDirectPath,
        ),
      );
      await finishIo(
        tester,
        until: () =>
            find.byKey(const ValueKey('export-retry')).evaluate().isNotEmpty,
      );
      expect(find.textContaining('导出本书失败'), findsOneWidget);
      expect(find.byKey(const ValueKey('export-retry')), findsOneWidget);

      nextDirectPath = downloadsExport.path;
      await tester.tap(find.byKey(const ValueKey('export-retry')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byKey(const ValueKey('export-result-path')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });

    testWidgets('编辑器卷与章菜单在移动端直存导出并分享，不触发系统目录选择器', (tester) async {
      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;
      final downloadsExport = Directory(
        pathJoin(pathJoin(h.root.path, 'Download'), '不白写作'),
      );
      _configureAndroidPlatform(platform, exportDir: downloadsExport);

      final BookIndex book = (await tester.runAsync(() async {
        final s = await h.app.library.createBook('编辑器直存书');
        final opening = await h.app.library.openBook(s);
        await h.app.library.structure.setGlobalNumbering(
          opening,
          const ChapterNumbering(),
        );
        final volume = opening.volumes.first;
        await h.app.library.setVolumeExpanded(opening, volume.id, true);
        await h.app.library.structure.renameVolume(opening, volume, '第一卷');
        final chapter = volume.chapters.first;
        await h.app.library.structure.renameChapter(opening, chapter, '第一章');
        await h.app.chapterStore.writeText(
          opening.id,
          volume.id,
          chapter.id,
          '章节直存正文',
        );
        final fresh = await h.app.library.openBook(s);
        await h.app.editor.open(
          inBook: fresh,
          inVolume: fresh.volumes.first,
          inChapter: fresh.volumes.first.chapters.first,
        );
        return fresh;
      }))!;

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: editorPage(app: h.app, book: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));

      final Volume volume = book.volumes.first;
      final ChapterMeta chapter = volume.chapters.first;

      // 章导出 + 分享
      await tapWithMouse(
        tester,
        find.byKey(ValueKey('chapter-menu-${chapter.id}')),
      );
      await tester.pumpAndSettle();
      await _pickExportFormat(tester, '导出本章');
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(platform.selectDirectoryCalls, 0);
      expect(find.byKey(const ValueKey('export-share-file')), findsOneWidget);
      expect(find.byKey(const ValueKey('export-open-directory')), findsNothing);
      final String chapterExportPath = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('export-result-path')),
          )
          .data!;
      expect(File(chapterExportPath).existsSync(), isTrue);
      expect(
        normalizeDirectoryPath(File(chapterExportPath).parent.path),
        normalizeDirectoryPath(downloadsExport.path),
      );

      await tester.tap(find.byKey(const ValueKey('export-share-file')));
      await finishIo(tester, until: () => platform.sharedFiles.length == 1);
      expect(platform.sharedFiles.last.path, chapterExportPath);

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();

      // 卷导出 + 分享
      await tapWithMouse(
        tester,
        find.byKey(ValueKey('volume-menu-${volume.id}')),
      );
      await tester.pumpAndSettle();
      await _pickExportFormat(tester, '导出本卷');
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(platform.selectDirectoryCalls, 0);
      expect(find.byKey(const ValueKey('export-share-file')), findsOneWidget);
      expect(find.byKey(const ValueKey('export-open-directory')), findsNothing);
      final String volumeExportPath = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('export-result-path')),
          )
          .data!;
      expect(File(volumeExportPath).existsSync(), isTrue);
      expect(
        normalizeDirectoryPath(File(volumeExportPath).parent.path),
        normalizeDirectoryPath(downloadsExport.path),
      );

      await tester.tap(find.byKey(const ValueKey('export-share-file')));
      await finishIo(tester, until: () => platform.sharedFiles.length == 2);
      expect(platform.sharedFiles.last.path, volumeExportPath);

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });
  });

  group('移动端设置：文件分类与自定义目录选择器', () {
    testWidgets('隐藏打开目录按钮，展示分享最新日志，空日志提示且有日志时分享最新文件', (tester) async {
      final h = await widgetHarness(tester, width: 400, height: 840);
      final platform = h.app.platform as FakePlatformServices;
      _configureAndroidPlatform(platform);

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: shelfPage(app: h.app),
        ),
      );
      await finishIo(tester);
      await _openFilesSettings(tester);

      expect(
        find.byKey(const ValueKey('settings-open-data-path')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('settings-system-logs-dir')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('settings-share-latest-log')),
        findsOneWidget,
      );

      // 日志目录为空时提示并跳过分享
      await tester.tap(find.byKey(const ValueKey('settings-share-latest-log')));
      await finishIo(
        tester,
        until: () => find.text('当前还没有日志文件').evaluate().isNotEmpty,
      );
      expect(find.text('当前还没有日志文件'), findsOneWidget);
      expect(platform.sharedFiles, isEmpty);

      // 写入新旧两个日志文件，验证分享最新修改的那一个
      late File olderLog;
      late File newerLog;
      await tester.runAsync(() async {
        olderLog = File(pathJoin(h.app.paths.logsDir, 'app-2026-01-01.log'));
        newerLog = File(pathJoin(h.app.paths.logsDir, 'app-2026-01-02.log'));
        await olderLog.writeAsString('old log');
        await newerLog.writeAsString('new log');
        await olderLog.setLastModified(DateTime(2026, 1, 1, 10, 0));
        await newerLog.setLastModified(DateTime(2026, 1, 2, 12, 0));
      });

      await tester.tap(find.byKey(const ValueKey('settings-share-latest-log')));
      await finishIo(tester, until: () => platform.sharedFiles.isNotEmpty);
      expect(platform.sharedFiles, hasLength(1));
      expect(platform.sharedFiles.single.path, newerLog.path);
      expect(platform.sharedFiles.single.mimeType, 'text/plain');

      // 分享日志失败时展示干净错误提示（不含 Bad state）
      platform.shareFileResult = false;
      await tester.tap(find.byKey(const ValueKey('settings-share-latest-log')));
      await finishIo(
        tester,
        until: () => find.textContaining('分享文件失败').evaluate().isNotEmpty,
      );
      final String logErrorNotice = tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('settings-notice')),
                  matching: find.byType(Text),
                )
                .first,
          )
          .data!;
      expect(logErrorNotice, contains('分享文件失败'));
      expect(logErrorNotice, isNot(contains('Bad state')));

      await finishWidget(tester, h);
    });

    testWidgets('移动端更改数据目录弹出自定义目录选择器并完成切换', (tester) async {
      final setup = await _createAndroidStorageHarness(tester);
      final h = setup.harness;
      final platform = h.app.platform as FakePlatformServices;

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: shelfPage(app: h.app),
        ),
      );
      await finishIo(tester);
      await _openFilesSettings(tester);

      await tester.tap(find.byKey(const ValueKey('settings-change-data-path')));
      await finishIo(
        tester,
        until: () =>
            find
                .byKey(const ValueKey('dir-picker-current-path'))
                .evaluate()
                .isNotEmpty &&
            find.byKey(const ValueKey('dir-picker-loading')).evaluate().isEmpty,
      );

      expect(platform.selectDirectoryCalls, 0);
      expect(
        find.byKey(const ValueKey('dir-picker-current-path')),
        findsOneWidget,
      );

      // 从 Documents/No White Writer 返回到 Documents，再返回到 storageRoot
      await tester.tap(find.byKey(const ValueKey('dir-picker-up')));
      await finishIo(
        tester,
        until: () =>
            find
                .byKey(const ValueKey('dir-picker-loading'))
                .evaluate()
                .isEmpty &&
            find.text('No White Writer').evaluate().isNotEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('dir-picker-up')));
      await finishIo(
        tester,
        until: () =>
            find
                .byKey(const ValueKey('dir-picker-loading'))
                .evaluate()
                .isEmpty &&
            find.text('CustomVault').evaluate().isNotEmpty,
      );

      // 进入 CustomVault 并确认选择
      await tester.tap(find.text('CustomVault'));
      await finishIo(
        tester,
        until: () {
          if (find
              .byKey(const ValueKey('dir-picker-loading'))
              .evaluate()
              .isNotEmpty) {
            return false;
          }
          final text = tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data;
          return text != null && text.contains('CustomVault');
        },
      );

      await tester.tap(find.byKey(const ValueKey('dir-picker-select')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('settings-data-pending'))
            .evaluate()
            .isNotEmpty,
      );

      expect(platform.selectDirectoryCalls, 0);
      final saved = await tester.runAsync(
        () => DataDirectoryStore(h.configDir).loadCustomDirectory(),
      );
      expect(saved, normalizeDirectoryPath(setup.customVault.path));
      expect(
        find.byKey(const ValueKey('settings-data-pending')),
        findsOneWidget,
      );

      await finishWidget(tester, h);
    });
  });

  group('桌面端导出行为回归', () {
    testWidgets('桌面端仍调用系统目录选择器并展示打开目录而非分享按钮', (tester) async {
      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;
      final out = Directory(pathJoin(h.root.path, 'desktop-exports'))
        ..createSync(recursive: true);
      platform.directoryToSelect = out.path;

      final BookSummary summary = (await tester.runAsync(() async {
        final s = await h.app.library.createBook('桌面回归书');
        final book = await h.app.library.openBook(s);
        final volume = book.volumes.first;
        final chapter = volume.chapters.first;
        await h.app.chapterStore.writeText(
          book.id,
          volume.id,
          chapter.id,
          '桌面正文',
        );
        return s;
      }))!;

      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      await tapWithMouse(
        tester,
        find.byKey(ValueKey('book-menu-${summary.id}')),
      );
      await tester.pumpAndSettle();
      await _pickExportFormat(tester, '导出本书');
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('export-result-path'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(platform.selectDirectoryCalls, 1);
      expect(
        find.byKey(const ValueKey('export-open-directory')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('export-share-file')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });
  });
}
