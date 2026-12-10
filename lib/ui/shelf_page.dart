import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/rendering.dart'
    show
        MatrixUtils,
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
import 'book_details_dialog.dart';
import 'context_menu.dart';
import 'motion.dart';
import 'text_context_menu.dart';
import 'editor_page.dart';
import 'export_notice.dart';
import 'format.dart';
import 'hover_actions.dart';
import 'menu_surface.dart';
import 'settings_menu.dart';
import 'theme/tokens.dart';
import 'window_title_bar.dart';

const _bookCardWidth = 165.0;
const _bookCardSpacing = 20.0;
const _toolbarButtonSize = 32.0;
const _searchMaxWidth = 320.0;
const _searchReveal = Interval(0, .9, curve: Curves.easeOutCubic);
const _searchSlide = Interval(.12, 1, curve: Curves.easeOutCubic);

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
    this.initiallyOnstage = true,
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

  /// 首帧是否处于前台可见状态；后台预挂载时不先显示搜索浮层。
  final bool initiallyOnstage;

  /// 嵌入外壳时交由标签管理器打开作品；为空时回退传统路由跳转。
  final Future<void> Function(BookSummary summary)? onOpenBook;
  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  final _focus = FocusNode(debugLabel: 'shelf');
  final _searchButtonFocus = FocusNode(debugLabel: 'shelf-search-button');
  final _searchFocus = FocusNode(debugLabel: 'shelf-search');
  final _searchController = TextEditingController();
  late final _searchOverlay = widget.initiallyOnstage
      ? (OverlayPortalController()..show())
      : OverlayPortalController();
  final _searchTapGroup = Object();
  bool _searchOpen = false;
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
  bool _opening = false, _creating = false, _managing = false;
  @override
  void initState() {
    super.initState();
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
    _focus.dispose();
    _searchButtonFocus.dispose();
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool? _searchOverlayOnstage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 被不透明路由盖住时，宿主 OverlayEntry 会整体退出布局（Overlay 以
    // TickerMode(enabled:false) 包裹并跳过该条目）。此时保留浮层，缩放窗口
    // 会让它在旧尺寸上重排并触发 overlay.dart 的 size == theater.size 断言，
    // 因此离场即撤下浮层，回到台前再挂回。控制器的 show/hide 不得在 build
    // 阶段调用，统一延迟到本帧结束。
    final onstage = TickerMode.valuesOf(context).enabled;
    if (onstage == _searchOverlayOnstage) return;
    final wasOffstage = _searchOverlayOnstage == false;
    _searchOverlayOnstage = onstage;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _searchOverlayOnstage != onstage) return;
      if (onstage) {
        _searchOverlay.show();
        if (wasOffstage && !_searchOpen) _focus.requestFocus();
      } else {
        _searchOverlay.hide();
      }
    });
  }

  void _changed() {
    if (mounted) {
      setState(() {
        _selected = _selected.clamp(0, math.max(0, _visibleBooks.length - 1));
      });
    }
  }

  void _notice(String title, String message) => displayInfoBar(
    context,
    builder: (context, close) => InfoBar(
      title: Text(title),
      content: Text(message),
      severity: InfoBarSeverity.warning,
      onClose: close,
    ),
  );
  Future<void> _openBook(BookSummary summary) async {
    if (_opening || _managing || widget.exporter.busy) return;
    _opening = true;
    try {
      if (widget.onOpenBook != null) {
        _closeSearch();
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
          content: const Text('作品会移到数据目录的 trash 里，不会立刻从磁盘上消失。'),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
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

  Future<void> _exportBook(String bookId) async {
    final exporter = widget.exporter;
    if (exporter.busy) {
      _notice('正在导出', '请等当前导出完成后再试。');
      return;
    }
    try {
      final file = await exporter.export(ExportTarget.book(bookId));
      if (!mounted) return;
      if (file == null) {
        await showExportNotice(
          context,
          title: '导出本书',
          message: exporter.message ?? '暂无章节可导出',
        );
        return;
      }
      final dir = file.parent.path;
      await showExportNotice(
        context,
        title: '导出本书完成',
        message: '已导出为纯文本文件。',
        filePath: file.path,
        openDirectory: (_) async {
          if (!await widget.platform.revealInFileManager(dir)) {
            throw StateError('系统没有打开该文件夹');
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      await showExportNotice(
        context,
        title: '导出本书失败',
        message: '$error',
        onRetry: () {
          if (mounted) _exportBook(bookId);
        },
      );
    }
  }

  Future<void> _menu(
    BookSummary summary,
    Offset position, {
    bool keyboardInvoked = false,
  }) async {
    if (_opening || _creating || _managing || widget.exporter.busy) return;
    final bookId = summary.id;
    final action = await showContextMenu(context, position, const [
      MenuAction('open', '打开'),
      MenuAction('edit', '编辑信息'),
      MenuAction('export', '导出本书'),
      MenuAction('delete', '删除', destructive: true),
    ], keyboardInvoked: keyboardInvoked);
    if (!mounted) return;
    switch (action) {
      case 'open':
        await _openBook(summary);
      case 'edit':
        await _editBook(summary);
      case 'export':
        await _exportBook(bookId);
      case 'delete':
        await _deleteBook(summary);
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_searchOpen && event.logicalKey == LogicalKeyboardKey.escape) {
      _toggleSearch();
      return KeyEventResult.handled;
    }
    final books = _visibleBooks;
    if (_searchFocus.hasFocus || _searchButtonFocus.hasFocus || books.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected =
            (_selected +
                    (event.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1))
                .clamp(0, books.length - 1),
      );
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

  Widget _newBookTile(BuildContext context) =>
      _NewBookTile(onPressed: widget.exporter.busy ? null : _createBook);

  void _closeSearch({bool restoreButtonFocus = false}) {
    if (!_searchOpen) return;
    setState(() {
      _searchOpen = false;
      _query = '';
      _selected = 0;
    });
    _searchController.clear();
    if (restoreButtonFocus) {
      _searchButtonFocus.requestFocus();
    } else {
      _searchFocus.unfocus();
    }
  }

  void _toggleSearch() {
    if (_searchOpen) {
      _closeSearch(restoreButtonFocus: true);
      return;
    }
    _searchOverlay.show();
    setState(() => _searchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searchOpen) _searchFocus.requestFocus();
    });
  }

  Widget _searchBox(BuildContext context, double leftPadding) => TextBox(
    key: const ValueKey('shelf-search'),
    controller: _searchController,
    focusNode: _searchFocus,
    // Keep the filtered cards under the pointer until the outside click lands.
    onTapOutside: (_) {},
    contextMenuBuilder: (context, editable) => TapRegion(
      groupId: _searchTapGroup,
      child: buildAppTextContextMenu(context, editable),
    ),
    decoration: WidgetStatePropertyAll(
      BoxDecoration(color: menuSurfaceColor(context)),
    ),
    placeholder: '搜索作品',
    padding: EdgeInsets.fromLTRB(leftPadding, 6, 10, 6),
    textAlignVertical: TextAlignVertical.center,
    onChanged: (value) => setState(() {
      _query = value;
      _selected = 0;
    }),
  );

  TextStyle _shelfTitleStyle(BuildContext context) => TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: 2,
    color: bodyTextColor(context),
  );

  String _shelfSummary(LibraryController library) => library.loading
      ? '正在打开书架…'
      : '共 ${library.books.length} 部作品 · 累计 ${library.books.fold<int>(0, (total, book) => total + book.wordCount)} 字';

  ButtonStyle _toolbarButtonStyle(BuildContext context) => ButtonStyle(
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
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

  Widget _searchAnchor() => Focus(
    canRequestFocus: false,
    onFocusChange: (focused) {
      if (!focused) _closeSearch();
    },
    // Leave one instance of the button in the overlay in both states so that
    // its focus and hit target follow the animation without a widget swap.
    child: OverlayPortal.overlayChildLayoutBuilder(
      controller: _searchOverlay,
      child: const SizedBox.expand(),
      overlayChildBuilder: (context, info) => Stack(
        children: [
          Positioned.fromRect(
            rect: MatrixUtils.transformRect(
              info.childPaintTransform,
              Offset.zero & info.childSize,
            ),
            child: _floatingSearch(),
          ),
        ],
      ),
    ),
  );

  Widget _floatingSearch() => LayoutBuilder(
    builder: (context, constraints) {
      final expandedWidth = math.min(_searchMaxWidth, constraints.maxWidth);
      final buttonWidth = math.min(_toolbarButtonSize, expandedWidth);
      final expandableWidth = expandedWidth - buttonWidth;
      final duration = reducedMotion(context, motionSlow);
      final target = _searchOpen ? 1.0 : 0.0;
      return TweenAnimationBuilder<double>(
        tween: Tween(end: target),
        duration: duration,
        child: Tooltip(
          message: _searchOpen ? '关闭搜索' : '搜索作品',
          child: IconButton(
            key: const ValueKey('shelf-search-button'),
            focusNode: _searchButtonFocus,
            icon: const Icon(FluentIcons.search),
            style: _toolbarButtonStyle(context),
            onPressed: _toggleSearch,
          ),
        ),
        builder: (context, value, button) {
          final progress = duration == Duration.zero ? target : value;
          // 输入框先露出来，图标稍后跟上。两者以原按钮右缘为锚点。
          final width =
              buttonWidth + expandableWidth * _searchReveal.transform(progress);
          final travel = expandableWidth * _searchSlide.transform(progress);
          return Align(
            alignment: Alignment.centerRight,
            child: TapRegion(
              groupId: _searchTapGroup,
              enabled: _searchOpen,
              onTapUpOutside: (_) => _closeSearch(),
              child: Stack(
                alignment: Alignment.centerRight,
                children: [
                  if (_searchOpen || progress > 0)
                    SizedBox(
                      width: width,
                      child: ExcludeFocus(
                        excluding: !_searchOpen,
                        child: ExcludeSemantics(
                          excluding: !_searchOpen,
                          child: IgnorePointer(
                            ignoring: !_searchOpen,
                            child: _searchBox(
                              context,
                              math.min(width, width - travel + 4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(right: travel),
                    child: SizedBox(
                      width: buttonWidth,
                      height: _toolbarButtonSize,
                      child: button,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  Widget _shelfActions(BuildContext context) {
    final style = _toolbarButtonStyle(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Builder(
          builder: (anchor) => Tooltip(
            message: '排序',
            child: IconButton(
              key: const ValueKey('shelf-sort'),
              icon: const Icon(FluentIcons.sort),
              style: style,
              onPressed: () => _sortBooks(anchor),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SettingsMenuButton(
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
        const SizedBox(width: 8),
        Tooltip(
          message: '新建作品',
          child: IconButton(
            key: const ValueKey('shelf-create'),
            icon: const Icon(FluentIcons.add),
            style: style,
            onPressed: widget.exporter.busy ? null : _createBook,
          ),
        ),
      ],
    );
  }

  Widget _shelfToolbar(BuildContext context, LibraryController library) => Row(
    children: [
      Expanded(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: _toolbarButtonSize + 16),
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
                      color: bodyTextColor(context),
                    ),
                  ),
                ],
              ),
            ),
            Positioned.fill(child: _searchAnchor()),
          ],
        ),
      ),
      const SizedBox(width: 8),
      _shelfActions(context),
    ],
  );

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      if (event is PointerScrollEvent) _closeSearch();
    },
    onPointerPanZoomStart: (_) => _closeSearch(),
    child: _shelfContent(context),
  );

  Widget _shelfContent(BuildContext context) {
    final library = widget.library;
    final books = _visibleBooks;
    return Container(
      color: paperOrInk(context),
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showTitleBar)
              WindowTitleBar(
                platform: widget.platform,
                leading: const WindowBrand(),
                draggableLeading: true,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
              child: _shelfToolbar(context, library),
            ),
            Divider(
              style: DividerThemeData(
                horizontalMargin: const EdgeInsetsDirectional.symmetric(
                  horizontal: 28,
                ),
                thickness: 1,
                decoration: BoxDecoration(color: hairlineColor(context)),
              ),
            ),
            Expanded(
              child: library.loading
                  ? const Center(child: ProgressRing())
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final width = math.max(
                          1,
                          math.min(1600, constraints.maxWidth) - 56,
                        );
                        final columns =
                            ((width + _bookCardSpacing) /
                                    (_bookCardWidth + _bookCardSpacing))
                                .floor()
                                .clamp(2, 8);
                        return GridView.builder(
                          key: const ValueKey('shelf-book-grid'),
                          padding: const EdgeInsets.fromLTRB(28, 20, 28, 32),
                          gridDelegate: _FixedCardGridDelegate(
                            crossAxisCount: columns,
                            crossAxisSpacing: _bookCardSpacing,
                            mainAxisSpacing: 26,
                            mainAxisExtent:
                                math.min(_bookCardWidth, width) * 4 / 3,
                          ),
                          itemCount: books.length + 1,
                          itemBuilder: (context, index) {
                            if (index == books.length) {
                              return _newBookTile(context);
                            }
                            final summary = books[index];
                            return _BookCard(
                              key: _cards.putIfAbsent(
                                summary.id,
                                GlobalKey.new,
                              ),
                              summary: summary,
                              stats: library.statsLine(summary),
                              selected: index == _selected,
                              onTap: () => _openBook(summary),
                              onMenu: (position) {
                                setState(() => _selected = index);
                                _menu(summary, position);
                              },
                            );
                          },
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

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (double offset = 0; offset < metric.length; offset += 10) {
        canvas.drawPath(
          metric.extractPath(offset, math.min(offset + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color;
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

class _NewBookTile extends StatefulWidget {
  const _NewBookTile({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  State<_NewBookTile> createState() => _NewBookTileState();
}

class _NewBookTileState extends State<_NewBookTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final active = enabled && (_hovered || _focused);
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final accent = dark ? accentSoftColor(context) : accentColor(context);
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Tooltip(
          message: '创建新作品',
          child: AnimatedContainer(
            duration: reducedMotion(context, motionBase),
            decoration: BoxDecoration(
              color: active
                  ? Color.lerp(
                      cardSurfaceColor(context),
                      accent,
                      dark ? .12 : .05,
                    )
                  : cardSurfaceColor(context),
              borderRadius: BorderRadius.circular(6),
            ),
            child: CustomPaint(
              foregroundPainter: _DashedBorderPainter(
                active ? accent : hairlineColor(context),
              ),
              // Activate the focused tile before the shelf's ancestor Enter
              // shortcut can open the currently selected existing book.
              child: Shortcuts(
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                  SingleActivator(LogicalKeyboardKey.numpadEnter):
                      ActivateIntent(),
                },
                child: Button(
                  key: const ValueKey('shelf-new-book-tile'),
                  style: borderlessRowStyle(
                    background: Colors.transparent,
                    foreground: active ? accent : mutedTextColor(context),
                  ),
                  onPressed: widget.onPressed,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(FluentIcons.add, size: 28),
                      SizedBox(height: 12),
                      Text('新建作品'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookCard extends StatefulWidget {
  const _BookCard({
    super.key,
    required this.summary,
    required this.stats,
    required this.selected,
    required this.onTap,
    required this.onMenu,
  });
  final BookSummary summary;
  final String stats;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  @override
  State<_BookCard> createState() => _BookCardState();
}

class _BookCardState extends State<_BookCard> {
  bool hover = false;
  @override
  Widget build(BuildContext context) {
    final fg = bodyTextColor(context);
    final light = FluentTheme.of(context).brightness == Brightness.light;
    final card = cardSurfaceColor(context);
    final statsParts = widget.stats.split(' · ');
    final countStats = statsParts.length >= 2
        ? '${statsParts[0]} · ${statsParts[1]}'
        : widget.stats;
    final wordStats = statsParts.length > 2
        ? statsParts.skip(2).join(' · ')
        : '';
    final statsTextColor = widget.selected
        ? accentTextColor(context)
        : mutedTextColor(context);
    return HoverActionRegion(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => hover = true),
        onExit: (_) => setState(() => hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapDown: (d) => widget.onMenu(d.globalPosition),
          onLongPressStart: (d) => widget.onMenu(d.globalPosition),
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
                      color: widget.selected
                          ? Color.lerp(card, accentColor(context), 0.06)
                          : card,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: hairlineColor(context)),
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
                          width: 15,
                          decoration: BoxDecoration(
                            gradient: spineGradient(widget.summary.coverSeed),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 16, 12, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Tooltip(
                                    message: widget.summary.title,
                                    useMousePosition: false,
                                    child: Text(
                                      widget.summary.title,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 1.5,
                                        fontWeight: FontWeight.w600,
                                        color: fg,
                                      ),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      countStats,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: statsTextColor,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      wordStats,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: statsTextColor,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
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
                                              color: mutedTextColor(context),
                                            ),
                                          ),
                                        ),
                                        HoverAction(
                                          child: SizedBox.square(
                                            dimension: 28,
                                            child: Builder(
                                              builder: (buttonContext) => Tooltip(
                                                message: '作品菜单',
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
