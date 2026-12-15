import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../core/chapter_display.dart';
import '../core/i18n/i18n.dart';
import '../core/logging/app_logger.dart';
import '../core/models.dart';
import '../core/platform/platform_services.dart';
import '../core/storage/app_paths.dart';
import '../state/editor_controller.dart';
import '../state/export_controller.dart';
import '../state/library_controller.dart';
import '../state/settings_controller.dart';
import '../state/ui_operation_guards.dart';
import '../state/workspace_tabs_controller.dart';
import 'app_notice.dart';
import 'editor_page.dart';
import 'page_frame.dart';
import 'shelf_page.dart';
import 'theme/tokens.dart';
import 'window_tab_strip.dart';
import 'window_title_bar.dart';

/// 浏览器式多标签工作区外壳：顶部常驻固定主页标签 + 书籍标签，下方承接书架与当前活动作品。
///
/// 显式接收各控制器与平台依赖，不持有整个应用容器；所有切离操作复用现有保存、组词、草稿与导出守卫。
class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.library,
    required this.editor,
    required this.exporter,
    required this.settings,
    required this.i18n,
    required this.platform,
    required this.paths,
    required this.uiGuards,
    this.recoveredChapterCount = 0,
    this.autoOpenSettings = false,
    this.initialBook,
    this.tabs,
  });

  final LibraryController library;
  final EditorController editor;
  final ExportController exporter;
  final SettingsController settings;
  final I18nController i18n;
  final PlatformServices platform;
  final AppPaths paths;
  final UiOperationGuards uiGuards;
  final int recoveredChapterCount;
  final bool autoOpenSettings;

  /// 验收入口（如 NWW_DEV_PAGE=editor）预打开指定书籍标签。
  final BookIndex? initialBook;

  /// 可选外部标签控制器（便于测试观测或装配）。
  final WorkspaceTabsController? tabs;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  late final WorkspaceTabsController _tabs;
  late final bool _ownsTabs;
  BookIndex? _activeBook;
  bool _switching = false;
  bool _recoveryConsumed = false;
  bool _autoSettingsConsumed = false;
  AppNoticeController? _fallbackNotices;

  @override
  void initState() {
    super.initState();
    _ownsTabs = widget.tabs == null;
    _tabs = widget.tabs ?? WorkspaceTabsController();
    final BookIndex? initial = widget.initialBook;
    if (initial != null) {
      _activeBook = initial;
      _tabs.openOrActivate(initial.id, initial.title);
    }
    _tabs.addListener(_changed);
    widget.library.addListener(_onLibraryChanged);
    widget.editor.addListener(_changed);
    widget.exporter.addListener(_changed);
  }

  @override
  void dispose() {
    _tabs.removeListener(_changed);
    widget.library.removeListener(_onLibraryChanged);
    widget.editor.removeListener(_changed);
    widget.exporter.removeListener(_changed);
    if (_ownsTabs) _tabs.dispose();
    _fallbackNotices?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _onLibraryChanged() {
    if (!widget.library.loading) {
      _tabs.syncFromLibrary(widget.library.books);
      if (_activeBook != null && !_tabs.containsBook(_activeBook!.id)) {
        _activeBook = null;
        final String? fallbackId = _tabs.activeBookId;
        if (fallbackId != null) {
          unawaited(_selectBook(fallbackId));
        }
      }
    }
    _changed();
  }

  bool get _tabBarDisabled =>
      _switching ||
      widget.exporter.busy ||
      widget.editor.isComposing ||
      widget.editor.structuralBusy;

  void _notice(String title, String message) {
    if (!mounted) return;
    final AppNoticeController notices =
        AppNoticeScope.readOf(context) ??
        (_fallbackNotices ??= AppNoticeController());
    notices.show(
      title: title,
      content: message,
      severity: InfoBarSeverity.warning,
      autoDismiss: true,
    );
  }

  BookSummary? _summaryById(String bookId) {
    for (final BookSummary summary in widget.library.books) {
      if (summary.id == bookId) return summary;
    }
    return null;
  }

  Future<void> _openBook(BookSummary summary) async {
    if (_switching || widget.exporter.busy) return;
    if (_tabs.activeBookId == summary.id && _activeBook?.id == summary.id) {
      return;
    }
    if (widget.editor.isComposing || widget.editor.structuralBusy) return;
    _switching = true;
    _changed();
    try {
      if (_activeBook != null) {
        if (!await widget.uiGuards.flush()) return;
        if (!await widget.editor.flush()) return;
      }
      final BookIndex loaded = await widget.library.openBook(summary);
      if (!mounted) return;
      if (_activeBook != null && !await widget.editor.close()) return;
      if (!mounted) return;
      if (_activeBook == null) {
        _recoveryConsumed = true;
        _autoSettingsConsumed = true;
      }
      _activeBook = loaded;
      _tabs.openOrActivate(loaded.id, loaded.title);
    } catch (error, stackTrace) {
      AppLogger.instance.recordError(
        'tab.open.failed',
        error,
        stackTrace,
        <String, Object?>{'bookId': summary.id},
      );
      _notice('打开作品失败', '$error');
    } finally {
      _switching = false;
      _changed();
    }
  }

  Future<void> _selectHome() async {
    if (_tabs.isHomeActive && _activeBook == null) return;
    if (_tabBarDisabled) return;
    _switching = true;
    _changed();
    try {
      if (!await widget.uiGuards.flush()) return;
      if (!await widget.editor.close()) return;
      if (!mounted) return;
      _activeBook = null;
      _tabs.activateHome();
    } finally {
      _switching = false;
      _changed();
    }
  }

  Future<void> _selectBook(String bookId) async {
    if (_tabs.activeBookId == bookId && _activeBook?.id == bookId) return;
    if (_tabBarDisabled) return;
    final BookSummary? summary = _summaryById(bookId);
    if (summary == null) {
      _tabs.closeBook(bookId);
      return;
    }
    await _openBook(summary);
  }

  Future<void> _closeBook(String bookId) async {
    if (_tabBarDisabled) return;
    if (!_tabs.containsBook(bookId)) return;
    if (_tabs.activeBookId != bookId) {
      _tabs.closeBook(bookId);
      return;
    }
    _switching = true;
    _changed();
    try {
      if (!await widget.uiGuards.flush()) return;
      if (!await widget.editor.close()) return;
      if (!mounted) return;
      String? nextId = _tabs.closeBook(bookId);
      _activeBook = null;
      while (nextId != null) {
        final BookSummary? nextSummary = _summaryById(nextId);
        if (nextSummary == null) {
          nextId = _tabs.closeBook(nextId);
          continue;
        }
        try {
          final BookIndex loaded = await widget.library.openBook(nextSummary);
          if (!mounted) return;
          _activeBook = loaded;
          return;
        } catch (error, stackTrace) {
          AppLogger.instance.recordError(
            'tab.switch.failed',
            error,
            stackTrace,
            <String, Object?>{'bookId': nextId},
          );
          _notice('切换作品失败', '$error');
          _tabs.activateHome();
          return;
        }
      }
    } finally {
      _switching = false;
      _changed();
    }
  }

  String? _activeChapterTitle() {
    final EditorController editor = widget.editor;
    if (_activeBook == null ||
        editor.book?.id != _activeBook!.id ||
        editor.chapter == null) {
      return null;
    }
    final Volume? currentVolume = editor.book?.volumeOfChapter(
      editor.chapter!.id,
    );
    if (currentVolume == null) return null;
    return displayChapterTitle(
      editor.book!,
      currentVolume,
      editor.chapter!,
      rawTitle: editor.title.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool onHome = _tabs.isHomeActive || _activeBook == null;
    final BookIndex? activeBook = onHome ? null : _activeBook;
    final Widget shell = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
          final String? currentId = _tabs.activeBookId;
          if (currentId != null) unawaited(_closeBook(currentId));
        },
      },
      child: FocusScope(
        autofocus: true,
        child: Container(
          color: tabBarSurfaceColor(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WindowTitleBar(
                platform: widget.platform,
                bottomLineLeftInset: onHome
                    ? kPageFrameInset
                    : kPageFrameInset + kPageFrameRadius,
                bottomLineRightInset: kPageFrameInset + kPageFrameRadius,
                tabs: WindowTabStrip(
                  platform: widget.platform,
                  tabs: _tabs.tabs,
                  activeBookId: onHome ? null : activeBook?.id,
                  activeChapterTitle: _activeChapterTitle(),
                  disabled: _tabBarDisabled,
                  onSelectHome: () => unawaited(_selectHome()),
                  onSelectBook: (String id) => unawaited(_selectBook(id)),
                  onCloseBook: (String id) => unawaited(_closeBook(id)),
                ),
              ),
              Expanded(
                child: AppPageFrame(
                  platform: widget.platform,
                  connectTopLeft: onHome,
                  child: onHome
                      ? ShelfPage(
                          library: widget.library,
                          editor: widget.editor,
                          exporter: widget.exporter,
                          settings: widget.settings,
                          i18n: widget.i18n,
                          platform: widget.platform,
                          paths: widget.paths,
                          uiGuards: widget.uiGuards,
                          autoOpenSettings:
                              !_autoSettingsConsumed && widget.autoOpenSettings,
                          recoveredChapterCount: _recoveryConsumed
                              ? 0
                              : widget.recoveredChapterCount,
                          showTitleBar: false,
                          onOpenBook: _openBook,
                        )
                      : EditorPage(
                          key: ValueKey('editor-tab-${activeBook!.id}'),
                          library: widget.library,
                          editor: widget.editor,
                          exporter: widget.exporter,
                          settings: widget.settings,
                          i18n: widget.i18n,
                          platform: widget.platform,
                          paths: widget.paths,
                          uiGuards: widget.uiGuards,
                          recoveredChapterCount: widget.recoveredChapterCount,
                          book: activeBook,
                          showTitleBar: false,
                          onRequestBack: _selectHome,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (AppNoticeScope.maybeOf(context) != null) return shell;
    return AppNoticeHost(
      controller: _fallbackNotices ??= AppNoticeController(),
      child: shell,
    );
  }
}
