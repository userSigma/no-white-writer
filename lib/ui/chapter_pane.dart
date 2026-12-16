import 'package:fluent_ui/fluent_ui.dart';

import '../core/chapter_display.dart';
import '../core/i18n/i18n.dart';
import '../core/models.dart';
import '../core/text/word_count.dart';
import '../state/export_controller.dart';
import '../state/workspace_controller.dart';
import 'app_notice.dart';
import 'menu_surface.dart';
import 'hover_actions.dart';
import 'input_mode.dart';
import 'context_menu_trigger.dart';
import 'chapter_catalog_menus.dart';
import 'chapter_drag_interaction.dart';
import 'chapter_volume_name_editor.dart';
import 'theme/tokens.dart';

export 'chapter_volume_name_editor.dart' show ChapterPaneDraft;

/// 宽屏侧栏与窄屏浮层共用；纯交互，磁盘变更仅经 workspace 排他入口。
class ChapterPane extends StatefulWidget {
  const ChapterPane({
    super.key,
    required this.workspace,
    required this.expanded,
    this.onCreated,
    this.onSelected,
    this.draft,
    this.exporter,
    this.selectDirectory,
    this.fallbackExportDirectory,
    this.resolveDirectDirectory,
    this.shareFile,
    this.revealPath,
  });
  final WorkspaceController workspace;
  final Set<String> expanded;
  final VoidCallback? onCreated;
  final VoidCallback? onSelected;
  final ChapterPaneDraft? draft;

  /// 稳定 ID 导出入口；为空时菜单不提供导出项。
  final ExportController? exporter;

  /// 原生目录选择器（由页面注入平台能力）。
  final Future<String?> Function({String? initialDirectory})? selectDirectory;

  /// 尚无历史导出目录时的初始目录回退路径。
  final String? fallbackExportDirectory;

  /// 移动端直存导出目录解析回调；非空时跳过目录选择器。
  final Future<String> Function()? resolveDirectDirectory;

  /// 移动端系统分享回调。
  final Future<bool> Function(String path)? shareFile;

  /// 打开导出文件所在目录（由页面注入平台能力）。
  final Future<bool> Function(String path)? revealPath;
  @override
  State<ChapterPane> createState() => _ChapterPaneState();
}

class _ChapterPaneState extends State<ChapterPane> {
  WorkspaceController get w => widget.workspace;
  BookIndex get book => w.book;
  late ChapterVolumeNameEditor _nameEditor;
  late ChapterDragInteraction _drag;
  String? get _editingId => _nameEditor.editingId;
  String? get _nameError => _nameEditor.error;
  bool get _savingName => _nameEditor.saving;
  bool get _composing => _nameEditor.composing;
  String? _contextChapterId;
  AppNoticeController? _notices;
  String? _syncedNameError;
  ChapterCatalogMenus get _menus => ChapterCatalogMenus(
    context: context,
    workspace: w,
    nameEditor: _nameEditor,
    drag: _drag,
    exporter: widget.exporter,
    selectDirectory: widget.selectDirectory,
    fallbackExportDirectory: widget.fallbackExportDirectory,
    resolveDirectDirectory: widget.resolveDirectDirectory,
    shareFile: widget.shareFile,
    revealPath: widget.revealPath,
    onCreated: widget.onCreated,
    onChapterMenuDismissed: _clearContextChapter,
  );

  void _createInteractions() {
    _nameEditor = ChapterVolumeNameEditor(
      workspace: w,
      draft: widget.draft,
      saveFailedLabel: () => t(context, 'volume.save.failed'),
    );
    _nameEditor.addListener(_nameChanged);
    _drag = ChapterDragInteraction(
      workspace: w,
      nameEditor: _nameEditor,
      viewportContext: () => context,
    );
  }

  void _clearContextChapter() {
    if (mounted && _contextChapterId != null) {
      setState(() => _contextChapterId = null);
    }
  }

  Future<void> _showChapterContextMenu(
    Volume volume,
    ChapterMeta chapter,
    Offset position,
  ) async {
    setState(() => _contextChapterId = chapter.id);
    try {
      await _menus.chapterMenu(context, volume, chapter, position);
    } finally {
      _clearContextChapter();
    }
  }

  void _nameChanged() {
    if (!mounted) return;
    final String? error = _nameError;
    if (error != _syncedNameError) {
      _syncedNameError = error;
      if (error == null) {
        _notices?.dismissSlot('sidebar-name-error');
      } else {
        _notices?.show(
          slot: 'sidebar-name-error',
          title: t(context, 'sidebar.errorTitle'),
          content: error,
          severity: InfoBarSeverity.error,
          autoDismiss: true,
        );
      }
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _createInteractions();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notices = AppNoticeScope.maybeOf(context);
  }

  @override
  void didUpdateWidget(covariant ChapterPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.workspace, widget.workspace)) {
      _drag.dispose();
      _nameEditor.dispose();
      _createInteractions();
    } else {
      _nameEditor.bindDraft(widget.draft);
    }
  }

  @override
  void dispose() {
    _notices?.dismissSlot('sidebar-name-error');
    _drag.dispose();
    _nameEditor.dispose();
    super.dispose();
  }

  Future<void> _toggle(Volume volume) async {
    if (_editingId != null || w.editingLocked) return;
    final open = !widget.expanded.contains(volume.id);
    setState(() {
      open ? widget.expanded.add(volume.id) : widget.expanded.remove(volume.id);
    });
    await w.setVolumeExpanded(volume.id, open);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _drag.focus,
    onKeyEvent: _drag.onKeyEvent,
    child: AnimatedBuilder(
      animation: Listenable.merge([w, w.editor]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          Expanded(
            child: ListView(
              controller: _drag.scroll,
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 24),
              children: [
                if (book.volumes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(t(context, 'sidebar.empty')),
                  ),
                if (w.moving) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      w.moveMode == MoveMode.volumes
                          ? t(context, 'sidebar.moveVolumeHint')
                          : t(context, 'sidebar.moveChapterHint'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Button(
                      onPressed: w.editingLocked ? null : w.exitMove,
                      child: Text(t(context, 'sidebar.finishMove')),
                    ),
                  ),
                ],
                if (w.moveMode == MoveMode.volumes) _drag.gap(context, null, 0),
                for (int i = 0; i < book.volumes.length; i++) ...[
                  _volume(context, book.volumes[i]),
                  if (w.moveMode == MoveMode.volumes)
                    _drag.gap(context, null, i + 1),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _header(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: hairlineColor(context))),
    ),
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
    child: ContextMenuTrigger(
      onOpen: (p) => _menus.bookMenu(context, p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  book.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: bodyTextColor(context),
                  ),
                ),
              ),
              Tooltip(
                message: t(context, 'sidebar.newVolume'),
                triggerMode: TooltipTriggerMode.manual,
                child: IconButton(
                  key: const ValueKey('add-volume'),
                  icon: const Icon(FluentIcons.add, size: 13),
                  onPressed:
                      w.editingLocked ||
                          w.moving ||
                          _editingId != null ||
                          w.editor.isComposing
                      ? null
                      : () => _menus.appendVolume(context),
                ),
              ),
              Builder(
                builder: (buttonContext) => Tooltip(
                  message: t(context, 'sidebar.bookMenu'),
                  triggerMode: TooltipTriggerMode.manual,
                  child: IconButton(
                    key: const ValueKey('book-menu-button'),
                    icon: const Icon(FluentIcons.more, size: 14),
                    onPressed: w.editingLocked || w.moving || _savingName
                        ? null
                        : () {
                            final box =
                                buttonContext.findRenderObject()! as RenderBox;
                            _menus.bookMenu(
                              context,
                              box.localToGlobal(Offset(0, box.size.height)),
                            );
                          },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t(context, 'sidebar.stats', {
              'volumes': '${book.volumes.length}',
              'chapters': '${book.allChapters.length}',
              'words': formatWordCount(book.totalWordCount),
            }),
            style: TextStyle(fontSize: 11, color: mutedTextColor(context)),
          ),
        ],
      ),
    ),
  );
  Widget _volume(BuildContext context, Volume volume) {
    final open = widget.expanded.contains(volume.id);
    final title = displayVolumeTitle(
      volume,
      untitledLabel: t(context, 'common.untitledVolume'),
    );
    return Container(
      key: ValueKey('volume-${volume.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ContextMenuTrigger(
            onOpen: (p) => _menus.volumeMenu(context, volume, p),
            child: _drag.target(
              context,
              volume,
              null,
              HoverActionRegion(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: _VolumeHeaderSurface(
                    minHeight: InputModeScope.isTouchOf(context) ? 40 : 32,
                    child: Row(
                      children: [
                        Tooltip(
                          message: open
                              ? t(context, 'sidebar.collapseVolume')
                              : t(context, 'sidebar.expandVolume'),
                          triggerMode: TooltipTriggerMode.manual,
                          child: IconButton(
                            key: ValueKey('toggle-volume-${volume.id}'),
                            icon: Icon(
                              open
                                  ? FluentIcons.chevron_down
                                  : FluentIcons.chevron_right,
                              size: 12,
                            ),
                            onPressed: w.editingLocked || _editingId != null
                                ? null
                                : () => _toggle(volume),
                          ),
                        ),
                        Expanded(
                          child: _editingId == volume.id
                              ? ChapterVolumeNameField(
                                  editor: _nameEditor,
                                  volumeId: volume.id,
                                )
                              : GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: w.editingLocked || _editingId != null
                                      ? null
                                      : () => _toggle(volume),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Tooltip(
                                      message: title,
                                      triggerMode: TooltipTriggerMode.manual,
                                      child: Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: volume.title.trim().isEmpty
                                              ? mutedTextColor(context)
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        HoverAction(
                          child: Tooltip(
                            message: t(context, 'sidebar.newChapter'),
                            triggerMode: TooltipTriggerMode.manual,
                            child: IconButton(
                              key: ValueKey('add-chapter-${volume.id}'),
                              icon: const Icon(FluentIcons.add, size: 12),
                              onPressed:
                                  w.editingLocked ||
                                      w.moving ||
                                      _editingId != null ||
                                      w.editor.isComposing
                                  ? null
                                  : () => _menus.appendChapter(volume),
                            ),
                          ),
                        ),
                        if (w.moveMode == MoveMode.volumes)
                          _drag.grip(context, volume, null)
                        else
                          _menuButton(
                            'volume-menu-${volume.id}',
                            t(context, 'sidebar.volumeMenu'),
                            (p) => _menus.volumeMenu(context, volume, p),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (open) ...[
            if (w.moveMode == MoveMode.chapters) _drag.gap(context, volume, 0),
            for (int i = 0; i < volume.chapters.length; i++) ...[
              _chapter(context, volume, volume.chapters[i]),
              if (w.moveMode == MoveMode.chapters)
                _drag.gap(context, volume, i + 1),
            ],
          ],
        ],
      ),
    );
  }

  Widget _menuButton(String key, String tooltip, ValueChanged<Offset> action) =>
      HoverAction(
        child: SizedBox.square(
          dimension: InputModeScope.isTouchOf(context) ? 34 : 28,
          child: Builder(
            builder: (context) => Tooltip(
              message: tooltip,
              triggerMode: TooltipTriggerMode.manual,
              child: IconButton(
                key: ValueKey(key),
                icon: const Icon(FluentIcons.more, size: 14),
                onPressed:
                    w.editingLocked ||
                        w.moving ||
                        w.editor.isComposing ||
                        _composing
                    ? null
                    : () {
                        final box = context.findRenderObject()! as RenderBox;
                        action(box.localToGlobal(Offset(0, box.size.height)));
                      },
              ),
            ),
          ),
        ),
      );
  Widget _chapter(BuildContext context, Volume volume, ChapterMeta chapter) {
    final active = w.chapter?.id == chapter.id, fg = bodyTextColor(context);
    final title = displayChapterTitle(
      w.book,
      volume,
      chapter,
      rawTitle: active ? w.editor.title.text : null,
      untitledLabel: t(context, 'common.untitledChapter'),
    );
    final wordCountLabel = formatWordCount(
      active ? w.editor.wordCount : chapter.wordCount,
    );
    return HoverActionRegion(
      child: ContextMenuTrigger(
        onOpen: (p) => _showChapterContextMenu(volume, chapter, p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Container(
            key: ValueKey('chapter-row-${chapter.id}'),
            height: InputModeScope.isTouchOf(context) ? 40 : 34,
            decoration: BoxDecoration(
              color: active
                  ? activeSurfaceColor(context)
                  : _contextChapterId == chapter.id
                  ? hoverSurfaceColor(context)
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 2,
                  height: 18,
                  child: ColoredBox(
                    key: ValueKey('chapter-context-marker-${chapter.id}'),
                    color: _contextChapterId == chapter.id
                        ? accentTextColor(context)
                        : Colors.transparent,
                  ),
                ),
                Expanded(
                  child: Button(
                    key: ValueKey('select-chapter-${chapter.id}'),
                    style:
                        borderlessRowStyle(
                          background: Colors.transparent,
                          foreground: active ? accentTextColor(context) : fg,
                        ).copyWith(
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.fromLTRB(22, 0, 8, 0),
                          ),
                        ),
                    onPressed: w.editingLocked || _editingId != null
                        ? null
                        : () async {
                            final bool selected = await w.select(
                              volume,
                              chapter,
                            );
                            if (selected && mounted) {
                              widget.onSelected?.call();
                            }
                          },
                    child: Row(
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: '$title · $wordCountLabel',
                            triggerMode: TooltipTriggerMode.manual,
                            child: Text(
                              title,
                              textAlign: TextAlign.start,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.normal,
                                color:
                                    effectiveChapterNumbering(w.book, volume) ==
                                            null &&
                                        (active
                                                ? w.editor.title.text
                                                : chapter.title)
                                            .trim()
                                            .isEmpty
                                    ? mutedTextColor(context)
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Text(
                            wordCountLabel,
                            style: TextStyle(
                              fontSize: 10,
                              color: mutedTextColor(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (w.moveMode == MoveMode.chapters)
                  _drag.grip(context, volume, chapter)
                else
                  _menuButton(
                    'chapter-menu-${chapter.id}',
                    t(context, 'sidebar.chapterMenu'),
                    (p) => _showChapterContextMenu(volume, chapter, p),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VolumeHeaderSurface extends StatefulWidget {
  const _VolumeHeaderSurface({required this.child, required this.minHeight});

  final Widget child;
  final double minHeight;

  @override
  State<_VolumeHeaderSurface> createState() => _VolumeHeaderSurfaceState();
}

class _VolumeHeaderSurfaceState extends State<_VolumeHeaderSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (e) {
      if (isRealMousePointer(e) && !_hovered) setState(() => _hovered = true);
    },
    onExit: (e) {
      if (isRealMousePointer(e) && _hovered) setState(() => _hovered = false);
    },
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.minHeight),
      child: Container(
        decoration: BoxDecoration(
          color: _hovered ? hoverSurfaceColor(context) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: widget.child,
      ),
    ),
  );
}
