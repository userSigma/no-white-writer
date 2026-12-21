import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart'
    show InputDecoration, Material, MaterialType, TextField;

import '../core/chapter_display.dart';
import '../core/i18n/i18n.dart';
import '../core/models.dart';
import '../core/platform/platform_services.dart';
import '../core/storage/app_paths.dart';
import '../core/text/word_count.dart';
import '../state/editor_controller.dart';
import '../state/export_controller.dart';
import '../state/library_controller.dart';
import '../state/settings_controller.dart';
import '../state/ui_operation_guards.dart';
import '../state/workspace_controller.dart';
import 'app_notice.dart';
import 'breakpoints.dart';
import 'chapter_pane.dart';
import 'editor_keyboard_toolbar.dart';
import 'format.dart';
import 'input_mode.dart';
import 'page_frame.dart';
import 'settings_menu.dart';
import 'shelf_page.dart';
import 'sidebar_toggle_button.dart';
import 'sidebar_transition.dart';
import 'text_context_menu.dart';
import 'theme/app_font.dart';
import 'theme/tokens.dart';
import 'window_title_bar.dart';

/// 作品的唯一写作工作区：卷章管理、标题和正文不再分属两个页面。
class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.library,
    required this.editor,
    required this.exporter,
    required this.settings,
    required this.i18n,
    required this.platform,
    required this.paths,
    required this.uiGuards,
    required this.book,
    this.recoveredChapterCount = 0,
    this.volume,
    this.chapter,
    this.showTitleBar = true,
    this.onRequestBack,
  });
  final LibraryController library;
  final EditorController editor;
  final ExportController exporter;
  final SettingsController settings;
  final I18nController i18n;
  final PlatformServices platform;
  final AppPaths paths;
  final UiOperationGuards uiGuards;
  // 根路由进入编辑器时，回书架仍保留启动恢复提示；无需暴露恢复记录本身。
  final int recoveredChapterCount;
  final BookIndex book;
  final Volume? volume;
  final ChapterMeta? chapter;

  /// 是否在页面内部绘制顶栏；嵌入 [WorkspaceShell] 时由共享标签顶栏接管。
  final bool showTitleBar;

  /// 嵌入外壳时响应系统返回的回调；为空时走传统路由退出。
  final Future<void> Function()? onRequestBack;
  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  final FocusNode _bodyFocus = FocusNode(debugLabel: 'chapter-body');
  final FocusNode _titleFocus = FocusNode(debugLabel: 'chapter-title');
  final ScrollController _manuscriptScroll = ScrollController();
  final UndoHistoryController _bodyUndo = UndoHistoryController();
  final _paneDraft = ChapterPaneDraft();
  late final Set<String> _expanded;
  late final WorkspaceController workspace;
  late final Object _uiGuard;
  String? _lastChapterId;
  int _bodyUndoEpoch = 0;
  bool _wasLoading = false;
  bool _allowPop = false;
  bool _closing = false;
  bool _disposing = false;
  bool _wide = false;
  late bool _paneOpen = _wide && !widget.settings.settings.sidebarCollapsed;
  bool _paneClosing = false;
  bool _pendingTitleFocus = false;
  AppNoticeController? _hostedNotices;
  AppNoticeController? _fallbackNotices;
  String? _syncedFailure;
  String? _syncedNotice;
  bool _failureDialogOpen = false;
  BuildContext? _failureDialogContext;
  EditorController get editor => widget.editor;
  AppNoticeController get _notices =>
      _hostedNotices ?? (_fallbackNotices ??= AppNoticeController());

  @override
  void initState() {
    super.initState();
    _expanded = widget.library.expandedVolumesOf(widget.book);
    workspace = WorkspaceController(
      book: widget.book,
      library: widget.library,
      editor: editor,
      exportBusy: () => widget.exporter.busy,
    );
    _uiGuard = widget.uiGuards.register(() async {
      if (workspace.editingLocked || editor.isComposing) return false;
      return _paneDraft.flush();
    });
    widget.exporter.addListener(_onChanged);
    _paneDraft.addListener(_onChanged);
    workspace.addListener(_onChanged);
    editor.addListener(_onChanged);
    widget.settings.addListener(_onChanged);
    _bodyFocus.addListener(_bodyFocusChanged);
    _titleFocus.addListener(_titleFocusChanged);
    workspace.initialize(preferredChapter: widget.chapter);
    _lastChapterId = workspace.chapter?.id;
    _wasLoading = editor.loading;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncNotices());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hostedNotices = AppNoticeScope.maybeOf(context);
  }

  void _scheduleRebuild() {
    if (_disposing || !mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      setState(() {});
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposing && mounted) setState(() {});
      });
    }
  }

  void _resetBodyUndo() {
    _bodyUndoEpoch++;
    _bodyUndo.value = UndoHistoryValue.empty;
  }

  void _bodyFocusChanged() {
    if (!_bodyFocus.hasFocus) _flushOnBlur();
    _scheduleRebuild();
  }

  void _titleFocusChanged() {
    if (!_titleFocus.hasFocus) _flushOnBlur();
    _scheduleRebuild();
  }

  void _flushOnBlur() {
    if (_disposing ||
        _failureDialogOpen ||
        editor.state == SaveState.failed ||
        editor.state == SaveState.blocked ||
        workspace.busy ||
        editor.loading ||
        editor.isComposing ||
        workspace.chapter == null) {
      return;
    }
    editor.flush();
  }

  void _onChanged() {
    _expanded
      ..clear()
      ..addAll(widget.library.expandedVolumesOf(widget.book));
    final String? currentChapterId = workspace.chapter?.id;
    final bool chapterChanged = currentChapterId != _lastChapterId;
    final bool finishedLoading = _wasLoading && !editor.loading;
    _wasLoading = editor.loading;
    if (chapterChanged) {
      _lastChapterId = currentChapterId;
      if (_manuscriptScroll.hasClients) {
        _manuscriptScroll.jumpTo(0);
      }
    }
    if (chapterChanged || finishedLoading) {
      _resetBodyUndo();
    }
    _syncNotices();
    if (mounted) setState(() {});
  }

  void _syncNotices() {
    if (_disposing || !mounted) return;
    final AppNoticeController notices = _notices;
    final String? failure = workspace.error ?? editor.errorMessage;
    if (failure != _syncedFailure) {
      if (failure == null) {
        _syncedFailure = null;
        _dismissFailureDialog();
      } else if (editor.state != SaveState.saving &&
          ModalRoute.of(context)?.isCurrent == true &&
          !_paneDraft.value) {
        _syncedFailure = failure;
        _scheduleFailureDialog(failure);
      } else if (editor.state != SaveState.saving) {
        _syncedFailure = failure;
      }
    }
    final String? notice = editor.noticeMessage;
    if (notice != _syncedNotice) {
      _syncedNotice = notice;
      if (notice == null) {
        notices.dismissSlot('editor-notice');
      } else {
        notices.show(
          slot: 'editor-notice',
          title: notice,
          severity: InfoBarSeverity.warning,
          autoDismiss: true,
          onDismiss: editor.clearError,
        );
      }
    }
  }

  void _dismissFailureDialog() {
    if (_failureDialogOpen &&
        _failureDialogContext != null &&
        _failureDialogContext!.mounted) {
      Navigator.of(_failureDialogContext!).pop(false);
    }
  }

  void _scheduleFailureDialog(String failure) {
    if (_failureDialogOpen) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      unawaited(_showFailureDialog(failure));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposing && mounted) {
          final String? current = workspace.error ?? editor.errorMessage;
          if (current != null &&
              !_failureDialogOpen &&
              ModalRoute.of(context)?.isCurrent == true &&
              !_paneDraft.value) {
            unawaited(_showFailureDialog(current));
          }
        }
      });
    }
  }

  Future<void> _showFailureDialog(String failure) async {
    if (_disposing || !mounted || _failureDialogOpen) return;
    _failureDialogOpen = true;
    bool? retry;
    try {
      retry = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          _failureDialogContext = dialogContext;
          return ContentDialog(
            key: const ValueKey('editor-failure-dialog'),
            title: const Text('请留意'),
            content: Text(failure),
            actions: <Widget>[
              Button(
                key: const ValueKey('editor-failure-dismiss'),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('知道了'),
              ),
              FilledButton(
                key: const ValueKey('editor-failure-retry'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('重试保存'),
              ),
            ],
          );
        },
      );
    } finally {
      _failureDialogOpen = false;
      _failureDialogContext = null;
    }
    if (retry == true && !_disposing && mounted) {
      _syncedFailure = null;
      unawaited(editor.flush());
    }
  }

  @override
  void dispose() {
    _disposing = true;
    _hostedNotices?.dismissSlot('editor-notice');
    _fallbackNotices?.dispose();
    widget.uiGuards.remove(_uiGuard);
    widget.exporter.removeListener(_onChanged);
    _paneDraft.removeListener(_onChanged);
    _paneDraft.dispose();
    workspace.removeListener(_onChanged);
    editor.removeListener(_onChanged);
    widget.settings.removeListener(_onChanged);
    _bodyFocus.removeListener(_bodyFocusChanged);
    _titleFocus.removeListener(_titleFocusChanged);
    _bodyFocus.dispose();
    _titleFocus.dispose();
    _bodyUndo.dispose();
    _manuscriptScroll.dispose();
    workspace.dispose();
    // 不在 dispose 强写：当前绑定可能刚被删除流程解除。
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (widget.onRequestBack != null) {
      await widget.onRequestBack!();
      return;
    }
    if (_closing || workspace.busy || editor.isComposing || _paneDraft.value) {
      return;
    }
    _closing = true;
    if (!await _paneDraft.flush()) {
      _closing = false;
      return;
    }
    final bool saved = await workspace.close();
    if (!mounted) return;
    if (!saved) {
      _closing = false;
      return;
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final NavigatorState navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        navigator.pushReplacement<void, void>(
          PageRouteBuilder<void>(
            pageBuilder: (BuildContext context, _, _) => ShelfPage(
              library: widget.library,
              editor: widget.editor,
              exporter: widget.exporter,
              settings: widget.settings,
              i18n: widget.i18n,
              platform: widget.platform,
              paths: widget.paths,
              uiGuards: widget.uiGuards,
              recoveredChapterCount: widget.recoveredChapterCount,
            ),
          ),
        );
      }
    });
  }

  void _created() {
    _pendingTitleFocus = true;
    if (!_wide && _paneOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (!_wide && _paneOpen) || workspace.editingLocked) return;
      _pendingTitleFocus = false;
      _titleFocus.requestFocus();
      editor.title.selection = TextSelection(
        baseOffset: 0,
        extentOffset: editor.title.text.length,
      );
    });
  }

  /// 切换目录前保留组词、内联草稿及工作区锁的守卫。
  bool get _carrierBlocked =>
      _paneClosing ||
      _paneDraft.value ||
      editor.isComposing ||
      workspace.editingLocked;

  void _setPaneOpen(bool open) {
    setState(() => _paneOpen = open);
    if (_wide) widget.settings.setSidebarCollapsed(!open);
  }

  void _openPane() {
    if (!_paneOpen && !_carrierBlocked) _setPaneOpen(true);
  }

  Future<void> _closePane() async {
    if (!_paneOpen || _carrierBlocked) return;
    _paneClosing = true;
    try {
      if (!await _paneDraft.flush() || !mounted) return;
      _setPaneOpen(false);
      if (_pendingTitleFocus) _created();
    } finally {
      _paneClosing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool compact = Breakpoints.isCompact(context);
    final AppNoticeController? hosted = AppNoticeScope.maybeOf(context);
    if (hosted != null) _hostedNotices = hosted;
    final Widget page = PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          if (workspace.moving) {
            workspace.exitMove();
          } else if (_paneOpen) {
            _closePane();
          } else {
            _handleBack();
          }
        }
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
              editor.flush(),
          const SingleActivator(
            LogicalKeyboardKey.backslash,
            control: true,
          ): () {
            if (_paneOpen) {
              _closePane();
            } else {
              _openPane();
            }
          },
          const SingleActivator(LogicalKeyboardKey.escape): _closePane,
        },
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            _wide = constraints.maxWidth >= 1200;
            return Container(
              color: compact
                  ? paperOrInk(context)
                  : tabBarSurfaceColor(context),
              child: Column(
                children: [
                  if (widget.showTitleBar && !compact)
                    WindowTitleBar(platform: widget.platform),
                  Expanded(
                    child: _body(constraints.maxWidth, compact: compact),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (hosted != null) return page;
    return AppNoticeHost(
      controller: _fallbackNotices ??= AppNoticeController(),
      child: page,
    );
  }

  Widget _footer(BuildContext context) {
    final bool blocked = workspace.editingLocked || _paneDraft.value;
    return Container(
      key: const ValueKey('sidebar-footer'),
      height: math.max(
        46,
        MediaQuery.textScalerOf(context).scale(12) * 2.4 + 10,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: hairlineColor(context))),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: <Widget>[
            SettingsMenuButton(
              editor: widget.editor,
              exporter: widget.exporter,
              settings: widget.settings,
              i18n: widget.i18n,
              platform: widget.platform,
              paths: widget.paths,
              uiGuards: widget.uiGuards,
              enabled: !blocked,
              beforeOpen: () async => _paneDraft.flush(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarFrame(
    BuildContext context, {
    required bool hidden,
    required bool compact,
  }) {
    final Widget inner = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ChapterPane(
            key: const ValueKey('chapter-pane-host'),
            workspace: workspace,
            expanded: _expanded,
            onCreated: _created,
            onSelected: compact
                ? () {
                    if (!workspace.moving) unawaited(_closePane());
                  }
                : null,
            draft: _paneDraft,
            exporter: widget.exporter,
            selectDirectory: widget.platform.selectDirectory,
            fallbackExportDirectory: widget.paths.documentsRoot.path,
            resolveDirectDirectory: widget.platform.usesDirectExport
                ? () async => (await widget.platform.exportDefaultRoot()).path
                : null,
            shareFile: widget.platform.supportsShareFile
                ? (path) => widget.platform.shareFile(
                    path,
                    subject: workspace.book.title,
                  )
                : null,
            revealPath: widget.platform.supportsRevealInFileManager
                ? widget.platform.revealInFileManager
                : null,
          ),
        ),
        if (!compact) _footer(context),
      ],
    );
    return Offstage(
      offstage: hidden,
      child: TickerMode(
        enabled: !hidden,
        child: IgnorePointer(
          ignoring: !_paneOpen,
          child: ExcludeFocus(
            excluding: !_paneOpen,
            child: GestureDetector(
              onHorizontalDragEnd: (!_wide && _paneOpen && !workspace.moving)
                  ? (details) {
                      if ((details.primaryVelocity ?? 0) < -250) {
                        _closePane();
                      }
                    }
                  : null,
              child: Container(
                key: const ValueKey('chapter-pane-frame'),
                decoration: BoxDecoration(color: tabBarSurfaceColor(context)),
                child: compact ? SafeArea(right: false, child: inner) : inner,
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _mobileTopBarTitle(BuildContext context) {
    final ChapterMeta? chapter = workspace.chapter;
    if (chapter != null) {
      final Volume? liveVolume = workspace.book.volumeOfChapter(chapter.id);
      if (liveVolume != null) {
        final String chapterTitle = displayChapterTitle(
          workspace.book,
          liveVolume,
          chapter,
          rawTitle: editor.title.text,
          untitledLabel: t(context, 'common.untitledChapter'),
        );
        if (chapterTitle.trim().isNotEmpty) return chapterTitle;
      }
    }
    return workspace.book.title;
  }

  Widget _mobileTopBar(BuildContext context) {
    final feedback = _saveFeedback(context);
    final String words = formatWordCount(
      workspace.chapter == null ? 0 : editor.wordCount,
    );
    final String description = '${feedback.label} · $words';
    final bool settingsBlocked = workspace.editingLocked || _paneDraft.value;
    final Color hover = hoverSurfaceColor(context);
    final ButtonStyle barButtonStyle = ButtonStyle(
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed)) {
          return hover;
        }
        return hover.withValues(alpha: 0);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return bodyTextColor(context);
      }),
    );
    return ColoredBox(
      color: paperOrInk(context),
      child: SafeArea(
        bottom: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Container(
            key: const ValueKey('mobile-editor-topbar'),
            decoration: BoxDecoration(
              color: paperOrInk(context),
              border: Border(bottom: BorderSide(color: hairlineColor(context))),
            ),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Tooltip(
                    message: t(context, 'mobile.backToShelf'),
                    triggerMode: TooltipTriggerMode.manual,
                    child: IconButton(
                      key: const ValueKey('mobile-editor-back'),
                      icon: const Icon(FluentIcons.back, size: 16),
                      style: barButtonStyle,
                      onPressed:
                          _closing ||
                              workspace.editingLocked ||
                              editor.isComposing
                          ? null
                          : () => unawaited(_handleBack()),
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Tooltip(
                    message: t(context, 'mobile.openCatalog'),
                    triggerMode: TooltipTriggerMode.manual,
                    child: IconButton(
                      key: const ValueKey('mobile-editor-catalog'),
                      icon: const Icon(FluentIcons.side_panel, size: 16),
                      style: barButtonStyle,
                      onPressed: _carrierBlocked
                          ? null
                          : (_paneOpen ? _closePane : _openPane),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      _mobileTopBarTitle(context),
                      key: const ValueKey('mobile-editor-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kSystemUiTextStyle.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: bodyTextColor(context),
                      ),
                    ),
                  ),
                ),
                Tooltip(
                  message: description,
                  triggerMode: TooltipTriggerMode.manual,
                  child: Semantics(
                    label: description,
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _statusDot(
                            feedback.dot,
                            key: const ValueKey('editor-save-dot'),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            words,
                            key: const ValueKey('editor-compact-word-count'),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: mutedTextColor(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: SettingsMenuButton(
                    editor: widget.editor,
                    exporter: widget.exporter,
                    settings: widget.settings,
                    i18n: widget.i18n,
                    platform: widget.platform,
                    paths: widget.paths,
                    uiGuards: widget.uiGuards,
                    style: barButtonStyle,
                    enabled: !settingsBlocked,
                    beforeOpen: () async => _paneDraft.flush(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 侧栏在所有窗口宽度下均为左侧圆角外框底槽的自然延伸；共用同一个目录实例。
  Widget _body(double width, {required bool compact}) {
    final double paneWidth = compact
        ? math.min(300.0, width * 0.82)
        : _wide
        ? 264.0
        : math.min(248.0, math.max(180.0, width - 320.0));
    return SidebarValueBuilder(
      expanded: _paneOpen,
      builder: (context, value) {
        final hidden = value <= 0.0001;
        final double canvasLeft = compact
            ? 0.0
            : kPageFrameInset + (paneWidth - kPageFrameInset) * value;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              key: const ValueKey('writing-canvas-layer'),
              left: canvasLeft,
              top: 0,
              right: 0,
              bottom: 0,
              child: ExcludeFocus(
                excluding: compact && _paneOpen,
                child: ExcludeSemantics(
                  excluding: compact && _paneOpen,
                  child: AppPageFrame(
                    platform: widget.platform,
                    leftInset: 0,
                    rightInset: kPageFrameInset,
                    bottomInset: kPageFrameInset,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (compact)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _mobileTopBar(context),
                              Expanded(
                                child: _writingArea(context, compact: true),
                              ),
                            ],
                          )
                        else ...[
                          _writingArea(context, compact: false),
                          Positioned(
                            left: 12,
                            top: 12,
                            child: SidebarToggleButton(
                              key: const ValueKey('sidebar-toggle'),
                              expanded: _paneOpen,
                              disabled: _carrierBlocked,
                              onToggle: _paneOpen ? _closePane : _openPane,
                            ),
                          ),
                          if (!(widget.platform.isMobile &&
                              MediaQuery.viewInsetsOf(context).bottom > 0))
                            Positioned(
                              right: 16,
                              bottom: 12,
                              child: _compactStatus(context),
                            ),
                        ],
                        if (!_paneOpen && InputModeScope.isTouchOf(context))
                          Positioned(
                            left: 0,
                            top: compact
                                ? 48 + MediaQuery.paddingOf(context).top
                                : 52,
                            bottom: 0,
                            width: 18,
                            child: GestureDetector(
                              key: const ValueKey('sidebar-touch-edge'),
                              behavior: HitTestBehavior.translucent,
                              onHorizontalDragEnd: (details) {
                                if ((details.primaryVelocity ?? 0) > 250) {
                                  _openPane();
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (compact && !hidden)
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('mobile-sidebar-scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (workspace.moving) {
                      workspace.exitMove();
                    } else {
                      _closePane();
                    }
                  },
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.35 * value),
                  ),
                ),
              ),
            Positioned(
              key: const ValueKey('sidebar-layer'),
              left: -paneWidth * (1 - value),
              top: 0,
              bottom: 0,
              width: paneWidth,
              child: SizedBox(
                key: const ValueKey('sidebar-frame'),
                child: _buildSidebarFrame(
                  context,
                  hidden: hidden,
                  compact: compact,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  ({Color dot, String label}) _saveFeedback(BuildContext context) {
    final Color dot = switch (editor.state) {
      SaveState.clean => AppColors.saveClean,
      SaveState.saving => accentSoftColor(context),
      SaveState.dirty => AppColors.saveDirty,
      SaveState.failed => AppColors.saveFailed,
      SaveState.blocked => mutedTextColor(context),
    };
    final String label = workspace.busy
        ? '正在处理…'
        : saveStateLabel(editor.state.name, editor.lastSavedAt);
    return (dot: dot, label: label);
  }

  Widget _statusDot(Color color, {Key? key, double size = 6}) => Container(
    key: key,
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _compactStatus(BuildContext context) {
    final feedback = _saveFeedback(context);
    final words = formatWordCount(
      workspace.chapter == null ? 0 : editor.wordCount,
    );
    final description = '${feedback.label} · $words';
    return Tooltip(
      key: const ValueKey('editor-compact-status'),
      message: description,
      style: const TooltipThemeData(preferBelow: false),
      child: Semantics(
        label: description,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: cardSurfaceColor(context).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: hairlineColor(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _statusDot(feedback.dot, key: const ValueKey('editor-save-dot')),
              const SizedBox(width: 6),
              Text(
                words,
                key: const ValueKey('editor-compact-word-count'),
                style: TextStyle(fontSize: 11, color: mutedTextColor(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _writingArea(BuildContext context, {required bool compact}) {
    final bool readOnly =
        workspace.editingLocked ||
        editor.loading ||
        editor.state == SaveState.blocked;
    final Color cursorColor = appThemeOf(context).builtin
        ? AppColors.faCui
        : accentColor(context);
    final bool mobileOrCompact = widget.platform.isMobile || compact;
    final double rawKeyboardInset = mobileOrCompact
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;
    final double keyboardInset = mobileOrCompact && rawKeyboardInset > 0
        ? math.max(0.0, rawKeyboardInset - (compact ? 0.0 : kPageFrameInset))
        : 0.0;
    final bool showKeyboardToolbar =
        mobileOrCompact &&
        rawKeyboardInset > 0 &&
        workspace.chapter != null &&
        !editor.loading;
    return DefaultSelectionStyle(
      selectionColor: selectionFillColor(context),
      cursorColor: cursorColor,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints areaConstraints) {
            final double effectiveKeyboardInset = keyboardInset.clamp(
              0.0,
              areaConstraints.maxHeight,
            );
            final double availableHeight =
                areaConstraints.maxHeight - effectiveKeyboardInset;
            final bool renderToolbar =
                showKeyboardToolbar &&
                availableHeight >= EditorKeyboardToolbar.height;
            final ({Color dot, String label})? feedback = renderToolbar
                ? _saveFeedback(context)
                : null;
            return Padding(
              padding: EdgeInsets.only(bottom: effectiveKeyboardInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: workspace.chapter == null
                        ? Center(
                            child: workspace.busy
                                ? const ProgressRing()
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        '还没有章节',
                                        style: TextStyle(
                                          fontSize: 20,
                                          color: bodyTextColor(context),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      const Text('在目录中新建卷和章节，然后开始写作。'),
                                      const SizedBox(height: 16),
                                      Button(
                                        onPressed: _openPane,
                                        child: const Text('打开目录管理'),
                                      ),
                                    ],
                                  ),
                          )
                        : LayoutBuilder(
                            builder:
                                (
                                  BuildContext context,
                                  BoxConstraints viewport,
                                ) {
                                  final double viewportHeight =
                                      viewport.maxHeight;
                                  final double fontSize =
                                      widget.settings.settings.fontSize;
                                  final double lineHeight =
                                      widget.settings.settings.lineHeight;
                                  final TextStyle bodyStyle = kLiteraryTextStyle
                                      .copyWith(
                                        fontSize: fontSize,
                                        height: lineHeight,
                                        color: bodyTextColor(context),
                                        letterSpacing: 0.2,
                                      );
                                  final double bottomBuffer = math.max(
                                    180.0,
                                    viewportHeight * 0.35,
                                  );
                                  return SingleChildScrollView(
                                    key: const ValueKey('manuscript-scroll'),
                                    controller: _manuscriptScroll,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 760,
                                        ),
                                        child: Padding(
                                          key: const ValueKey(
                                            'manuscript-padding',
                                          ),
                                          padding: compact
                                              ? const EdgeInsets.fromLTRB(
                                                  20,
                                                  20,
                                                  20,
                                                  0,
                                                )
                                              : const EdgeInsets.fromLTRB(
                                                  44,
                                                  52,
                                                  44,
                                                  0,
                                                ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: <Widget>[
                                              if (workspace.book
                                                      .volumeOfChapter(
                                                        workspace.chapter!.id,
                                                      )
                                                  case final Volume liveVolume)
                                                if (chapterNumberLabel(
                                                      workspace.book,
                                                      liveVolume,
                                                      workspace.chapter!.id,
                                                    )
                                                    case final label?) ...<
                                                  Widget
                                                >[
                                                  Text(
                                                    label,
                                                    key: const ValueKey(
                                                      'chapter-number',
                                                    ),
                                                    style: kLiteraryTextStyle
                                                        .copyWith(
                                                          fontSize: 14,
                                                          letterSpacing: 1.0,
                                                          color: mutedTextColor(
                                                            context,
                                                          ),
                                                        ),
                                                  ),
                                                  const SizedBox(height: 10),
                                                ],
                                              TextField(
                                                key: const ValueKey(
                                                  'chapter-title',
                                                ),
                                                contextMenuBuilder:
                                                    buildAppTextContextMenu,
                                                controller: editor.title,
                                                focusNode: _titleFocus,
                                                onTapOutside: editor.isComposing
                                                    ? (_) {}
                                                    : null,
                                                readOnly: readOnly,
                                                maxLines: 1,
                                                style: kLiteraryTextStyle
                                                    .copyWith(
                                                      fontSize: 26,
                                                      height: 1.35,
                                                      color: bodyTextColor(
                                                        context,
                                                      ),
                                                    ),
                                                cursorColor: cursorColor,
                                                cursorWidth: 1.6,
                                                decoration:
                                                    InputDecoration.collapsed(
                                                      hintText: '输入章节标题…',
                                                      hintStyle:
                                                          kLiteraryTextStyle
                                                              .copyWith(
                                                                fontSize: 26,
                                                                height: 1.35,
                                                                color:
                                                                    hintTextColor(
                                                                      context,
                                                                    ),
                                                              ),
                                                    ),
                                              ),
                                              const SizedBox(height: 32),
                                              KeyedSubtree(
                                                key: ValueKey<int>(
                                                  _bodyUndoEpoch,
                                                ),
                                                child: TextField(
                                                  key: const ValueKey(
                                                    'chapter-body',
                                                  ),
                                                  contextMenuBuilder:
                                                      buildAppTextContextMenu,
                                                  controller: editor.text,
                                                  undoController: _bodyUndo,
                                                  focusNode: _bodyFocus,
                                                  onTapOutside:
                                                      editor.isComposing
                                                      ? (_) {}
                                                      : null,
                                                  readOnly: readOnly,
                                                  autofocus:
                                                      !_pendingTitleFocus &&
                                                      !_titleFocus.hasFocus,
                                                  maxLines: null,
                                                  expands: false,
                                                  scrollPadding:
                                                      EdgeInsets.fromLTRB(
                                                        24,
                                                        24,
                                                        24,
                                                        math.min(
                                                          140.0,
                                                          viewportHeight * 0.25,
                                                        ),
                                                      ),
                                                  style: bodyStyle,
                                                  cursorColor: cursorColor,
                                                  cursorWidth: 1.6,
                                                  decoration:
                                                      InputDecoration.collapsed(
                                                        hintText: '从这里开始写…',
                                                        hintStyle: bodyStyle
                                                            .copyWith(
                                                              color:
                                                                  hintTextColor(
                                                                    context,
                                                                  ),
                                                            ),
                                                      ),
                                                ),
                                              ),
                                              GestureDetector(
                                                key: const ValueKey(
                                                  'manuscript-bottom-buffer',
                                                ),
                                                behavior:
                                                    HitTestBehavior.translucent,
                                                onTap: () {
                                                  if (readOnly ||
                                                      editor.isComposing) {
                                                    return;
                                                  }
                                                  _bodyFocus.requestFocus();
                                                  editor.text.selection =
                                                      TextSelection.collapsed(
                                                        offset: editor
                                                            .text
                                                            .text
                                                            .length,
                                                      );
                                                },
                                                child: SizedBox(
                                                  width: double.infinity,
                                                  height: bottomBuffer,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                          ),
                  ),
                  if (renderToolbar)
                    EditorKeyboardToolbar(
                      controller: editor.text,
                      undoController: _bodyUndo,
                      disabled: readOnly || !_bodyFocus.hasFocus,
                      composing: editor.isComposing,
                      wordCount: editor.wordCount,
                      statusDotColor: feedback!.dot,
                      statusSemanticsLabel:
                          '${feedback.label} · ${formatWordCount(editor.wordCount)}',
                      onDismissKeyboard: () =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
