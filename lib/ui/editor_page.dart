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
import 'chapter_pane.dart';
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
  final _paneDraft = ChapterPaneDraft();
  late final Set<String> _expanded;
  late final WorkspaceController workspace;
  late final Object _uiGuard;
  String? _lastChapterId;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncNotices());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hostedNotices = AppNoticeScope.maybeOf(context);
  }

  void _bodyFocusChanged() {
    if (!_bodyFocus.hasFocus) _flushOnBlur();
  }

  void _titleFocusChanged() {
    if (!_titleFocus.hasFocus) _flushOnBlur();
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
    if (currentChapterId != _lastChapterId) {
      _lastChapterId = currentChapterId;
      if (_manuscriptScroll.hasClients) {
        _manuscriptScroll.jumpTo(0);
      }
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
    _manuscriptScroll.dispose();
    workspace.dispose();
    // 不在 dispose 强写：当前绑定可能刚被删除流程解除。
    super.dispose();
  }

  Future<void> _back() async {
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
    final AppNoticeController? hosted = AppNoticeScope.maybeOf(context);
    if (hosted != null) _hostedNotices = hosted;
    final Widget page = PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          if (_paneOpen) {
            _closePane();
          } else {
            _back();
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
              color: tabBarSurfaceColor(context),
              child: Column(
                children: [
                  if (widget.showTitleBar)
                    WindowTitleBar(platform: widget.platform),
                  Expanded(child: _body(constraints.maxWidth)),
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

  Widget _buildSidebarFrame(BuildContext context, {required bool hidden}) =>
      Offstage(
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ChapterPane(
                          key: const ValueKey('chapter-pane-host'),
                          workspace: workspace,
                          expanded: _expanded,
                          onCreated: _created,
                          draft: _paneDraft,
                          exporter: widget.exporter,
                          selectDirectory: widget.platform.selectDirectory,
                          fallbackExportDirectory:
                              widget.paths.documentsRoot.path,
                          revealPath: widget.platform.revealInFileManager,
                        ),
                      ),
                      _footer(context),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  /// 侧栏在所有窗口宽度下均为左侧圆角外框底槽的自然延伸；共用同一个目录实例。
  Widget _body(double width) {
    final double paneWidth = _wide
        ? 264.0
        : math.min(248.0, math.max(180.0, width - 320.0));
    return SidebarValueBuilder(
      expanded: _paneOpen,
      builder: (context, value) {
        final hidden = value <= 0.0001;
        final double canvasLeft =
            kPageFrameInset + (paneWidth - kPageFrameInset) * value;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              key: const ValueKey('writing-canvas-layer'),
              left: canvasLeft,
              top: 0,
              right: 0,
              bottom: 0,
              child: AppPageFrame(
                platform: widget.platform,
                leftInset: 0,
                rightInset: kPageFrameInset,
                bottomInset: kPageFrameInset,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _writingArea(context),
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
                    Positioned(
                      right: 16,
                      bottom: 12,
                      child: _compactStatus(context),
                    ),
                    if (!_paneOpen && InputModeScope.isTouchOf(context))
                      Positioned(
                        left: 0,
                        top: 52,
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
            Positioned(
              key: const ValueKey('sidebar-layer'),
              left: -paneWidth * (1 - value),
              top: 0,
              bottom: 0,
              width: paneWidth,
              child: SizedBox(
                key: const ValueKey('sidebar-frame'),
                child: _buildSidebarFrame(context, hidden: hidden),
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

  Widget _writingArea(BuildContext context) {
    final bool readOnly =
        workspace.editingLocked ||
        editor.loading ||
        editor.state == SaveState.blocked;
    final Color cursorColor = appThemeOf(context).builtin
        ? AppColors.faCui
        : accentColor(context);
    return DefaultSelectionStyle(
      selectionColor: selectionFillColor(context),
      cursorColor: cursorColor,
      child: Material(
        type: MaterialType.transparency,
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
                      builder: (BuildContext context, BoxConstraints viewport) {
                        final double viewportHeight = viewport.maxHeight;
                        final double fontSize =
                            widget.settings.settings.fontSize;
                        final double lineHeight =
                            widget.settings.settings.lineHeight;
                        final TextStyle bodyStyle = kLiteraryTextStyle.copyWith(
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
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  44,
                                  52,
                                  44,
                                  0,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    if (workspace.book.volumeOfChapter(
                                          workspace.chapter!.id,
                                        )
                                        case final Volume liveVolume)
                                      if (chapterNumberLabel(
                                            workspace.book,
                                            liveVolume,
                                            workspace.chapter!.id,
                                          )
                                          case final label?) ...<Widget>[
                                        Text(
                                          label,
                                          key: const ValueKey('chapter-number'),
                                          style: kLiteraryTextStyle.copyWith(
                                            fontSize: 14,
                                            letterSpacing: 1.0,
                                            color: mutedTextColor(context),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                    TextField(
                                      key: const ValueKey('chapter-title'),
                                      contextMenuBuilder:
                                          buildAppTextContextMenu,
                                      controller: editor.title,
                                      focusNode: _titleFocus,
                                      onTapOutside: editor.isComposing
                                          ? (_) {}
                                          : null,
                                      readOnly: readOnly,
                                      maxLines: 1,
                                      style: kLiteraryTextStyle.copyWith(
                                        fontSize: 26,
                                        height: 1.35,
                                        color: bodyTextColor(context),
                                      ),
                                      cursorColor: cursorColor,
                                      cursorWidth: 1.6,
                                      decoration: InputDecoration.collapsed(
                                        hintText: '输入章节标题…',
                                        hintStyle: kLiteraryTextStyle.copyWith(
                                          fontSize: 26,
                                          height: 1.35,
                                          color: hintTextColor(context),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 32),
                                    TextField(
                                      key: const ValueKey('chapter-body'),
                                      contextMenuBuilder:
                                          buildAppTextContextMenu,
                                      controller: editor.text,
                                      focusNode: _bodyFocus,
                                      onTapOutside: editor.isComposing
                                          ? (_) {}
                                          : null,
                                      readOnly: readOnly,
                                      autofocus: true,
                                      maxLines: null,
                                      expands: false,
                                      scrollPadding: EdgeInsets.fromLTRB(
                                        24,
                                        24,
                                        24,
                                        math.min(140.0, viewportHeight * 0.25),
                                      ),
                                      style: bodyStyle,
                                      cursorColor: cursorColor,
                                      cursorWidth: 1.6,
                                      decoration: InputDecoration.collapsed(
                                        hintText: '从这里开始写…',
                                        hintStyle: bodyStyle.copyWith(
                                          color: hintTextColor(context),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      key: const ValueKey(
                                        'manuscript-bottom-buffer',
                                      ),
                                      behavior: HitTestBehavior.translucent,
                                      onTap: () {
                                        if (readOnly || editor.isComposing) {
                                          return;
                                        }
                                        _bodyFocus.requestFocus();
                                        editor.text.selection =
                                            TextSelection.collapsed(
                                              offset: editor.text.text.length,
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
          ],
        ),
      ),
    );
  }
}
