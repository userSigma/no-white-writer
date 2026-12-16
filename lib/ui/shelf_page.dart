import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart'
    show
        SliverConstraints,
        SliverGridLayout,
        SliverGridRegularTileLayout,
        axisDirectionIsReversed;
import 'package:flutter/services.dart';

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
import 'app_notice.dart';
import 'book_details_dialog.dart';
import 'breakpoints.dart';
import 'context_menu.dart';
import 'context_menu_trigger.dart';
import 'input_mode.dart';
import 'motion.dart';
import 'text_context_menu.dart';
import 'editor_page.dart';
import 'export_actions.dart';
import 'format.dart';
import 'hover_actions.dart';
import 'menu_surface.dart';
import 'page_frame.dart';
import 'settings_menu.dart';
import 'theme/app_font.dart';
import 'theme/tokens.dart';
import 'window_title_bar.dart';

const _bookCardWidth = 176.0;
const _bookCardSpacing = 20.0;
const _toolbarButtonSize = 32.0;

class ShelfPage extends StatefulWidget {
  const ShelfPage({
    super.key,
    required this.library,
    required this.editor,
    required this.exporter,
    required this.settings,
    required this.i18n,
    required this.platform,
    required this.paths,
    required this.uiGuards,
    this.autoOpenSettings = false,
    this.recoveredChapterCount = 0,
    this.showTitleBar = true,
    this.onOpenBook,
  });
  final LibraryController library;
  final EditorController editor;
  final ExportController exporter;
  final SettingsController settings;
  final I18nController i18n;
  final PlatformServices platform;
  final AppPaths paths;
  final UiOperationGuards uiGuards;

  /// Dev entry point: show the real settings menu on first frame.
  final bool autoOpenSettings;
  final int recoveredChapterCount;

  /// 是否在书架页内部绘制顶栏；嵌入 [WorkspaceShell] 时由共享标签顶栏接管。
  final bool showTitleBar;

  /// 嵌入外壳时交由标签管理器打开作品；为空时回退传统路由跳转。
  final Future<void> Function(BookSummary summary)? onOpenBook;
  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage>
    with SingleTickerProviderStateMixin {
  final _focus = FocusNode(debugLabel: 'shelf');
  final _searchFocus = FocusNode(debugLabel: 'shelf-search');
  final _searchController = TextEditingController();
  late final AnimationController _searchAnim;
  bool _searchExpanded = false;
  String _query = '';
  List<BookSummary> get _visibleBooks {
    final query = _query.trim().toLowerCase();
    return widget.library.books
        .where((book) => book.title.toLowerCase().contains(query))
        .toList();
  }

  final Map<String, GlobalKey> _cards = {};
  final _settingsKey = GlobalKey<SettingsMenuButtonState>();
  int _selected = 0;
  int _gridColumns = 2;
  bool _keyboardNavigating = false;
  bool _opening = false, _creating = false, _managing = false;
  AppNoticeController? _fallbackNotices;

  AppNoticeController get _notices =>
      AppNoticeScope.readOf(context) ??
      (_fallbackNotices ??= AppNoticeController());
  @override
  void initState() {
    super.initState();
    _searchAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _searchFocus.addListener(_onSearchFocusChanged);
    widget.library.addListener(_changed);
    widget.exporter.addListener(_changed);
    widget.library.ensureLoaded();
    if (widget.autoOpenSettings) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_settingsKey.currentState?.open());
      });
    }
    if (widget.recoveredChapterCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _notice('上次异常退出', '已恢复 ${widget.recoveredChapterCount} 个章节。');
        }
      });
    }
  }

  @override
  void dispose() {
    widget.library.removeListener(_changed);
    widget.exporter.removeListener(_changed);
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchAnim.dispose();
    _focus.dispose();
    _searchFocus.dispose();
    _searchController.dispose();
    _fallbackNotices?.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (!_searchFocus.hasFocus && _query.isEmpty && _searchExpanded) {
      _collapseSearch();
    }
  }

  void _expandSearch() {
    if (!mounted) return;
    setState(() => _searchExpanded = true);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _searchAnim.value = 1.0;
    } else {
      unawaited(_searchAnim.forward());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searchExpanded) _searchFocus.requestFocus();
    });
  }

  void _collapseSearch() {
    if (!mounted || !_searchExpanded) return;
    setState(() => _searchExpanded = false);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _searchAnim.value = 0.0;
    } else {
      unawaited(_searchAnim.reverse());
    }
  }

  void _changed() {
    if (mounted) {
      setState(() {
        _selected = _selected.clamp(0, math.max(0, _visibleBooks.length - 1));
      });
    }
  }

  void _notice(String title, String message) {
    if (!mounted) return;
    _notices.show(
      title: title,
      content: message,
      severity: InfoBarSeverity.warning,
      autoDismiss: true,
    );
  }

  Future<void> _openBook(BookSummary summary) async {
    if (_opening || _managing || widget.exporter.busy) return;
    _opening = true;
    try {
      if (widget.onOpenBook != null) {
        await widget.onOpenBook!(summary);
        return;
      }
      final book = await widget.library.openBook(summary);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        PageRouteBuilder(
          pageBuilder: (context, _, _) => EditorPage(
            library: widget.library,
            editor: widget.editor,
            exporter: widget.exporter,
            settings: widget.settings,
            i18n: widget.i18n,
            platform: widget.platform,
            paths: widget.paths,
            uiGuards: widget.uiGuards,
            recoveredChapterCount: widget.recoveredChapterCount,
            book: book,
          ),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      );
    } catch (error, stackTrace) {
      AppLogger.instance.recordError(
        'book.open.failed',
        error,
        stackTrace,
        <String, Object?>{'bookId': summary.id},
      );
      if (mounted) _notice('打开作品失败', '$error');
    } finally {
      _opening = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _createBook() async {
    if (_creating || _opening || _managing || widget.exporter.busy) return;
    _creating = true;
    try {
      final created = await showDialog<BookSummary>(
        context: context,
        builder: (context) => BookDetailsDialog<BookSummary>(
          creating: true,
          onSave: (title, notes) =>
              widget.library.createBook(title, notes: notes),
        ),
      );
      if (created != null && mounted) await _openBook(created);
    } finally {
      _creating = false;
    }
  }

  Future<void> _editBook(BookSummary summary) async {
    if (_managing || _opening || _creating || widget.exporter.busy) return;
    _managing = true;
    try {
      // 不触碰 editor 或上一本书的绑定，始终使用稳定 ID 对应的独立索引。
      final book = await widget.library.readBookDetails(summary);
      if (!mounted) return;
      await showDialog<bool>(
        context: context,
        builder: (context) => BookDetailsDialog<bool>(
          initialTitle: book.title,
          initialNotes: book.notes,
          onSave: (title, notes) async {
            await widget.library.updateBookDetails(book, title, notes);
            return true;
          },
        ),
      );
    } catch (error, stackTrace) {
      AppLogger.instance.recordError(
        'book.edit.failed',
        error,
        stackTrace,
        <String, Object?>{'bookId': summary.id},
      );
      if (mounted) _notice('编辑信息失败', '$error');
    } finally {
      _managing = false;
    }
  }

  Future<void> _deleteBook(BookSummary summary) async {
    if (_managing || _opening || _creating || widget.exporter.busy) return;
    _managing = true;
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text('删除《${summary.title}》？'),
          content: const Text('当前作品将被移入废纸篓内。'),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: dangerFilledButtonStyle(),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      if (ok == true) await widget.library.deleteBook(summary);
    } catch (error, stackTrace) {
      AppLogger.instance.recordError(
        'book.delete.failed',
        error,
        stackTrace,
        <String, Object?>{'bookId': summary.id},
      );
      if (mounted) _notice('删除失败，作品已保留', '$error');
    } finally {
      _managing = false;
    }
  }

  Future<void> _exportBook(String bookId, ExportFormat format) =>
      runInteractiveExport(
        context: context,
        exporter: widget.exporter,
        buildTarget: () => ExportTarget.book(bookId, format: format),
        label: t(context, 'book.export'),
        format: format,
        selectDirectory: widget.platform.selectDirectory,
        fallbackDirectory: widget.paths.documentsRoot.path,
        revealPath: widget.platform.revealInFileManager,
      );

  Future<void> _menu(
    BookSummary summary,
    Offset position, {
    bool keyboardInvoked = false,
  }) async {
    if (_opening || _creating || _managing || widget.exporter.busy) return;
    final bookId = summary.id;
    final action = await showContextMenu(context, position, [
      const MenuAction('open', '打开'),
      const MenuAction('edit', '编辑信息'),
      buildExportMenuAction(context, label: t(context, 'book.export')),
      const MenuAction('delete', '删除', destructive: true),
    ], keyboardInvoked: keyboardInvoked);
    if (!mounted) return;
    final exportFormat = parseExportMenuAction(action);
    if (exportFormat != null) {
      await _exportBook(bookId, exportFormat);
      return;
    }
    switch (action) {
      case 'open':
        await _openBook(summary);
      case 'edit':
        await _editBook(summary);
      case 'delete':
        await _deleteBook(summary);
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_searchFocus.hasFocus &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      final composing = _searchController.value.composing;
      if (composing.isValid && !composing.isCollapsed) {
        return KeyEventResult.ignored;
      }
      _clearSearch(collapse: true);
      _focus.requestFocus();
      return KeyEventResult.handled;
    }
    final books = _visibleBooks;
    if (_searchFocus.hasFocus || books.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.arrowUp ||
        event.logicalKey == LogicalKeyboardKey.arrowRight ||
        event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      final int delta;
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        delta = 1;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        delta = -1;
      } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        delta = _gridColumns;
      } else {
        delta = -_gridColumns;
      }
      setState(() {
        _keyboardNavigating = true;
        _selected = (_selected + delta).clamp(0, books.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.contextMenu ||
        (event.logicalKey == LogicalKeyboardKey.f10 &&
            HardwareKeyboard.instance.isShiftPressed)) {
      final summary = books[_selected];
      final box =
          _cards[summary.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) {
        _menu(
          summary,
          box.localToGlobal(const Offset(20, 20)),
          keyboardInvoked: true,
        );
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _openBook(books[_selected]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _clearSearch({bool collapse = false}) {
    setState(() {
      _query = '';
      _selected = 0;
      _keyboardNavigating = false;
    });
    _searchController.clear();
    if (collapse) {
      _collapseSearch();
    } else {
      _searchFocus.requestFocus();
    }
  }

  Widget _searchBox(
    BuildContext context, {
    bool hidePrefixIcon = false,
    bool borderless = false,
  }) => TextBox(
    key: const ValueKey('shelf-search'),
    controller: _searchController,
    focusNode: _searchFocus,
    maxLines: 1,
    expands: false,
    contextMenuBuilder: buildAppTextContextMenu,
    decoration: borderless
        ? const WidgetStatePropertyAll(BoxDecoration())
        : WidgetStateProperty.resolveWith(
            (states) => BoxDecoration(
              color: cardSurfaceColor(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: states.contains(WidgetState.focused)
                    ? accentColor(context)
                    : hairlineColor(context),
              ),
            ),
          ),
    unfocusedColor: Colors.transparent,
    highlightColor: Colors.transparent,
    placeholder: '搜索作品',
    placeholderStyle: TextStyle(fontSize: 12.5, color: hintTextColor(context)),
    style: TextStyle(fontSize: 13, color: bodyTextColor(context)),
    prefix: Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Visibility(
        visible: !hidePrefixIcon,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Icon(
          FluentIcons.search,
          size: 13,
          color: mutedTextColor(context),
        ),
      ),
    ),
    suffix: _query.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              key: const ValueKey('shelf-search-clear'),
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  final Color hover = hoverSurfaceColor(context);
                  return states.contains(WidgetState.hovered)
                      ? hover
                      : hover.withValues(alpha: 0);
                }),
              ),
              icon: Icon(
                FluentIcons.chrome_close,
                size: 10,
                color: mutedTextColor(context),
              ),
              onPressed: _clearSearch,
            ),
          ),
    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
    textAlignVertical: TextAlignVertical.center,
    onChanged: (value) => setState(() {
      _query = value;
      _selected = 0;
      _keyboardNavigating = false;
    }),
  );

  Widget _searchControl(
    BuildContext context, {
    required bool compact,
    required ButtonStyle style,
  }) {
    final double expandedWidth = compact ? 156.0 : 210.0;
    return AnimatedBuilder(
      animation: _searchAnim,
      builder: (BuildContext context, _) {
        final double raw = _searchAnim.value;
        if (raw <= 0.001 && !_searchExpanded) {
          return SizedBox.square(
            dimension: _toolbarButtonSize,
            child: Tooltip(
              message: '搜索作品',
              triggerMode: TooltipTriggerMode.manual,
              child: IconButton(
                key: const ValueKey('shelf-search-button'),
                icon: const Icon(FluentIcons.search),
                style: style,
                onPressed: _expandSearch,
              ),
            ),
          );
        }
        final double t = Curves.easeOutCubic.transform(raw.clamp(0.0, 1.0));
        if (raw >= 0.999) {
          return SizedBox(
            width: expandedWidth,
            height: _toolbarButtonSize,
            child: _searchBox(context),
          );
        }
        final double currentWidth = lerpDouble(
          _toolbarButtonSize,
          expandedWidth,
          t,
        )!;
        final Color borderColor = _searchFocus.hasFocus
            ? accentColor(context)
            : hairlineColor(context);
        return SizedBox(
          width: currentWidth,
          height: _toolbarButtonSize,
          child: DecoratedBox(
            key: const ValueKey('shelf-search-frame'),
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: DecoratedBox(
                decoration: BoxDecoration(color: cardSurfaceColor(context)),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    OverflowBox(
                      minWidth: expandedWidth,
                      maxWidth: expandedWidth,
                      minHeight: _toolbarButtonSize,
                      maxHeight: _toolbarButtonSize,
                      alignment: Alignment.centerLeft,
                      child: Opacity(
                        opacity: ((t - 0.15) / 0.85).clamp(0.0, 1.0),
                        child: _searchBox(
                          context,
                          hidePrefixIcon: true,
                          borderless: true,
                        ),
                      ),
                    ),
                    Positioned(
                      left: lerpDouble(8.0, 10.0, t),
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Icon(
                          FluentIcons.search,
                          key: const ValueKey('shelf-search-anim-icon'),
                          size: lerpDouble(16.0, 13.0, t),
                          color: Color.lerp(
                            bodyTextColor(context),
                            mutedTextColor(context),
                            t,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  TextStyle _shelfTitleStyle(BuildContext context) => TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: bodyTextColor(context),
  );

  String _shelfSummary(LibraryController library) => library.loading
      ? '正在打开书架…'
      : '共 ${library.books.length} 部作品 · 累计 ${library.books.fold<int>(0, (total, book) => total + book.wordCount)} 字';

  ButtonStyle _toolbarButtonStyle(BuildContext context) {
    final Color hover = hoverSurfaceColor(context);
    final Color idle = hover.withValues(alpha: 0);
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed)) {
          return hover;
        }
        return idle;
      }),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
      ),
      iconSize: const WidgetStatePropertyAll(16),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return null;
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed)) {
          return accentTextColor(context);
        }
        return bodyTextColor(context);
      }),
    );
  }

  Future<void> _sortBooks(BuildContext anchor) async {
    final library = widget.library;
    final box = anchor.findRenderObject()! as RenderBox;
    final selected = await showContextMenu(
      anchor,
      box.localToGlobal(Offset(0, box.size.height + 4)),
      [
        MenuAction(
          'recent',
          '最近编辑',
          checked: library.sort == LibrarySort.recent,
        ),
        MenuAction('title', '按书名', checked: library.sort == LibrarySort.title),
      ],
    );
    if (!mounted || selected == null) return;
    library.setSort(LibrarySort.values.byName(selected));
    _focus.requestFocus();
  }

  Widget _primaryCreateButton({
    required Key key,
    required String label,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: 14,
      vertical: 6,
    ),
  }) => FilledButton(
    key: key,
    style: ButtonStyle(
      padding: WidgetStatePropertyAll(padding),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    onPressed: widget.exporter.busy ? null : _createBook,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(FluentIcons.add, size: 13),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );

  Widget _shelfActions(BuildContext context, {required bool compact}) {
    final style = _toolbarButtonStyle(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _searchControl(context, compact: compact, style: style),
        const SizedBox(width: 6),
        SizedBox.square(
          dimension: _toolbarButtonSize,
          child: Builder(
            builder: (anchor) => Tooltip(
              message: '排序',
              triggerMode: TooltipTriggerMode.manual,
              child: IconButton(
                key: const ValueKey('shelf-sort'),
                icon: const Icon(FluentIcons.sort),
                style: style,
                onPressed: () => _sortBooks(anchor),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox.square(
          dimension: _toolbarButtonSize,
          child: Tooltip(
            message: '回收站',
            triggerMode: TooltipTriggerMode.manual,
            child: IconButton(
              key: const ValueKey('shelf-trash'),
              icon: const Icon(FluentIcons.delete),
              style: style,
              onPressed: () {},
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox.square(
          dimension: _toolbarButtonSize,
          child: SettingsMenuButton(
            key: _settingsKey,
            editor: widget.editor,
            exporter: widget.exporter,
            settings: widget.settings,
            i18n: widget.i18n,
            platform: widget.platform,
            paths: widget.paths,
            uiGuards: widget.uiGuards,
            style: style,
            enabled: !widget.exporter.busy,
            beforeOpen: () async {
              _focus.requestFocus();
              return true;
            },
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          height: _toolbarButtonSize,
          child: _primaryCreateButton(
            key: const ValueKey('shelf-create'),
            label: '新建作品',
          ),
        ),
      ],
    );
  }

  Widget _shelfToolbar(BuildContext context, LibraryController library) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '全部作品',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _shelfTitleStyle(context),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _shelfSummary(library),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedTextColor(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _shelfActions(context, compact: compact),
            ],
          );
        },
      );

  Widget _compactShelfToolbar(BuildContext context, LibraryController library) {
    final ButtonStyle style = _toolbarButtonStyle(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    '全部作品',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _shelfTitleStyle(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _shelfSummary(library),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedTextColor(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFieldTapRegion(
                  child: SizedBox.square(
                    dimension: 48,
                    child: Tooltip(
                      message: '搜索作品',
                      triggerMode: TooltipTriggerMode.manual,
                      child: IconButton(
                        key: const ValueKey('shelf-search-button'),
                        icon: const Icon(FluentIcons.search),
                        style: style,
                        onPressed: () {
                          if (_searchExpanded || _query.isNotEmpty) {
                            _clearSearch(collapse: true);
                            _focus.requestFocus();
                          } else {
                            _expandSearch();
                          }
                        },
                      ),
                    ),
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: Builder(
                    builder: (BuildContext anchor) => Tooltip(
                      message: '排序',
                      triggerMode: TooltipTriggerMode.manual,
                      child: IconButton(
                        key: const ValueKey('shelf-sort'),
                        icon: const Icon(FluentIcons.sort),
                        style: style,
                        onPressed: () => _sortBooks(anchor),
                      ),
                    ),
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: SettingsMenuButton(
                    key: _settingsKey,
                    editor: widget.editor,
                    exporter: widget.exporter,
                    settings: widget.settings,
                    i18n: widget.i18n,
                    platform: widget.platform,
                    paths: widget.paths,
                    uiGuards: widget.uiGuards,
                    style: style,
                    enabled: !widget.exporter.busy,
                    beforeOpen: () async {
                      _focus.requestFocus();
                      return true;
                    },
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: SizedBox(
                      width: 40,
                      height: 36,
                      child: Tooltip(
                        message: '新建作品',
                        triggerMode: TooltipTriggerMode.manual,
                        child: Semantics(
                          label: '新建作品',
                          child: FilledButton(
                            key: const ValueKey('shelf-create'),
                            style: ButtonStyle(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.zero,
                              ),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                            onPressed: widget.exporter.busy
                                ? null
                                : _createBook,
                            child: const Icon(FluentIcons.add, size: 15),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (_searchExpanded || _query.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          SizedBox(height: 40, child: _searchBox(context)),
        ],
      ],
    );
  }

  Widget _shelfBody(
    BuildContext context,
    LibraryController library,
    List<BookSummary> books, {
    required bool compact,
  }) {
    if (library.loading) {
      return const Center(child: ProgressRing());
    }
    if (library.books.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              FluentIcons.reading_mode,
              size: 36,
              color: mutedTextColor(context),
            ),
            const SizedBox(height: 16),
            Text(
              '书斋尚空',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: bodyTextColor(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '落笔开启你的第一部作品',
              style: TextStyle(fontSize: 13, color: mutedTextColor(context)),
            ),
            const SizedBox(height: 20),
            _primaryCreateButton(
              key: const ValueKey('shelf-empty-create'),
              label: '创建第一部作品',
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            ),
          ],
        ),
      );
    }
    if (books.isEmpty) {
      return Center(
        child: Text(
          '未找到匹配的作品',
          style: TextStyle(fontSize: 14, color: mutedTextColor(context)),
        ),
      );
    }
    if (compact) {
      _gridColumns = 2;
      return GridView.builder(
        key: const ValueKey('shelf-book-grid'),
        padding: EdgeInsets.fromLTRB(
          0,
          8,
          0,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 16,
          childAspectRatio: 3 / 4,
        ),
        itemCount: books.length,
        itemBuilder: (context, index) {
          final summary = books[index];
          return _BookCard(
            key: _cards.putIfAbsent(summary.id, GlobalKey.new),
            summary: summary,
            stats: library.statsLine(summary),
            keyboardSelected: _keyboardNavigating && index == _selected,
            onHoverEnter: () {
              if (_keyboardNavigating) {
                setState(() => _keyboardNavigating = false);
              }
            },
            onTap: () {
              if (_keyboardNavigating) {
                setState(() => _keyboardNavigating = false);
              }
              _openBook(summary);
            },
            onMenu: (position) {
              setState(() {
                _keyboardNavigating = false;
                _selected = index;
              });
              _menu(summary, position);
            },
          );
        },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(1.0, constraints.maxWidth);
        final columns =
            ((width + _bookCardSpacing) / (_bookCardWidth + _bookCardSpacing))
                .floor()
                .clamp(2, 8);
        _gridColumns = columns;
        return GridView.builder(
          key: const ValueKey('shelf-book-grid'),
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
          gridDelegate: _FixedCardGridDelegate(
            crossAxisCount: columns,
            crossAxisSpacing: _bookCardSpacing,
            mainAxisSpacing: 26,
            mainAxisExtent: math.min(_bookCardWidth, width) * 4 / 3,
          ),
          itemCount: books.length,
          itemBuilder: (context, index) {
            final summary = books[index];
            return _BookCard(
              key: _cards.putIfAbsent(summary.id, GlobalKey.new),
              summary: summary,
              stats: library.statsLine(summary),
              keyboardSelected: _keyboardNavigating && index == _selected,
              onHoverEnter: () {
                if (_keyboardNavigating) {
                  setState(() => _keyboardNavigating = false);
                }
              },
              onTap: () {
                if (_keyboardNavigating) {
                  setState(() => _keyboardNavigating = false);
                }
                _openBook(summary);
              },
              onMenu: (position) {
                setState(() {
                  _keyboardNavigating = false;
                  _selected = index;
                });
                _menu(summary, position);
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool compact = Breakpoints.isCompact(context);
    final library = widget.library;
    final books = _visibleBooks;
    final Widget body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact)
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                    child: _compactShelfToolbar(context, library),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 24, 0, 16),
                  child: _shelfToolbar(context, library),
                ),
              Expanded(
                child: _shelfBody(context, library, books, compact: compact),
              ),
            ],
          ),
        ),
      ),
    );
    final bool showDesktopTitleBar = widget.showTitleBar && !compact;
    final Widget shelf = PopScope(
      canPop: !_searchExpanded && _query.isEmpty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          _clearSearch(collapse: true);
          _focus.requestFocus();
        }
      },
      child: Container(
        color: showDesktopTitleBar
            ? tabBarSurfaceColor(context)
            : paperOrInk(context),
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showDesktopTitleBar)
                WindowTitleBar(
                  platform: widget.platform,
                  leading: const WindowBrand(),
                  draggableLeading: true,
                ),
              Expanded(
                child: showDesktopTitleBar
                    ? AppPageFrame(platform: widget.platform, child: body)
                    : body,
              ),
            ],
          ),
        ),
      ),
    );
    if (AppNoticeScope.maybeOf(context) != null) return shelf;
    return AppNoticeHost(
      controller: _fallbackNotices ??= AppNoticeController(),
      child: shelf,
    );
  }
}

class _FixedCardGridDelegate extends SliverGridDelegate {
  const _FixedCardGridDelegate({
    required this.crossAxisCount,
    required this.crossAxisSpacing,
    required this.mainAxisSpacing,
    required this.mainAxisExtent,
  });
  final int crossAxisCount;
  final double crossAxisSpacing, mainAxisSpacing, mainAxisExtent;
  @override
  SliverGridLayout getLayout(
    SliverConstraints constraints,
  ) => SliverGridRegularTileLayout(
    crossAxisCount: crossAxisCount,
    mainAxisStride: mainAxisExtent + mainAxisSpacing,
    crossAxisStride:
        math.min(_bookCardWidth, constraints.crossAxisExtent) +
        crossAxisSpacing,
    childMainAxisExtent: mainAxisExtent,
    childCrossAxisExtent: math.min(_bookCardWidth, constraints.crossAxisExtent),
    reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
  );
  @override
  bool shouldRelayout(covariant _FixedCardGridDelegate old) =>
      crossAxisCount != old.crossAxisCount ||
      crossAxisSpacing != old.crossAxisSpacing ||
      mainAxisSpacing != old.mainAxisSpacing ||
      mainAxisExtent != old.mainAxisExtent;
}

class _BookCard extends StatefulWidget {
  const _BookCard({
    super.key,
    required this.summary,
    required this.stats,
    required this.keyboardSelected,
    required this.onHoverEnter,
    required this.onTap,
    required this.onMenu,
  });
  final BookSummary summary;
  final String stats;
  final bool keyboardSelected;
  final VoidCallback onHoverEnter;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  @override
  State<_BookCard> createState() => _BookCardState();
}

class _BookCardState extends State<_BookCard> {
  static const BorderRadius _bookRadius = BorderRadius.only(
    topLeft: Radius.circular(3),
    bottomLeft: Radius.circular(3),
    topRight: Radius.circular(9),
    bottomRight: Radius.circular(9),
  );

  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final fg = bodyTextColor(context);
    final muted = mutedTextColor(context);
    final light = FluentTheme.of(context).brightness == Brightness.light;
    final card = cardSurfaceColor(context);
    return HoverActionRegion(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (e) {
          if (!isRealMousePointer(e)) return;
          setState(() => hover = true);
          widget.onHoverEnter();
        },
        onExit: (e) {
          if (isRealMousePointer(e)) setState(() => hover = false);
        },
        child: ContextMenuTrigger(
          onTap: widget.onTap,
          onOpen: widget.onMenu,
          child: AnimatedContainer(
            duration: reducedMotion(context, motionBase),
            transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Container(
                    key: ValueKey('book-cover-${widget.summary.id}'),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: _bookRadius,
                      border: Border.all(
                        color: widget.keyboardSelected
                            ? accentColor(context)
                            : hairlineColor(context),
                        width: widget.keyboardSelected ? 1.5 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: light
                                ? (hover ? 0.10 : 0.04)
                                : (hover ? 0.35 : 0.18),
                          ),
                          blurRadius: hover ? 18 : 8,
                          offset: Offset(0, hover ? 8 : 3),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 9,
                          decoration: BoxDecoration(
                            gradient: spineGradient(widget.summary.coverSeed),
                          ),
                        ),
                        Container(
                          width: 1,
                          color: Colors.black.withValues(
                            alpha: light ? 0.08 : 0.28,
                          ),
                        ),
                        Container(
                          width: 1,
                          color: Colors.white.withValues(
                            alpha: light ? 0.45 : 0.06,
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 18, 13, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: Tooltip(
                                      message: widget.summary.title,
                                      triggerMode: TooltipTriggerMode.manual,
                                      useMousePosition: false,
                                      child: Text(
                                        widget.summary.title,
                                        maxLines: 4,
                                        overflow: TextOverflow.ellipsis,
                                        style: kLiteraryTextStyle.copyWith(
                                          fontSize: 17,
                                          height: 1.45,
                                          color: fg,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.stats,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: muted,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            relativeTime(
                                              widget.summary.updatedAt,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: muted,
                                            ),
                                          ),
                                        ),
                                        HoverAction(
                                          child: SizedBox.square(
                                            dimension: 28,
                                            child: Builder(
                                              builder: (buttonContext) => Tooltip(
                                                message: '作品菜单',
                                                triggerMode:
                                                    TooltipTriggerMode.manual,
                                                child: IconButton(
                                                  key: ValueKey(
                                                    'book-menu-${widget.summary.id}',
                                                  ),
                                                  icon: const Icon(
                                                    FluentIcons.more,
                                                    size: 14,
                                                  ),
                                                  onPressed: () {
                                                    final box =
                                                        buttonContext
                                                                .findRenderObject()!
                                                            as RenderBox;
                                                    widget.onMenu(
                                                      box.localToGlobal(
                                                        Offset(
                                                          0,
                                                          box.size.height,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
