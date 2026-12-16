import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart'
    show PointerScrollEvent, kMiddleMouseButton;

import '../core/platform/platform_services.dart';
import '../state/workspace_tabs_controller.dart';
import 'input_mode.dart';
import 'motion.dart';
import 'page_frame.dart';
import 'theme/tokens.dart';
import 'window_title_bar.dart';

const double _preferredBookTabWidth = 168;
const double _minBookTabWidth = 112;
const double _minDragAreaWidth = 48;
const double _tabCornerRadius = 6;
const double _tabVerticalInset = 5;
const double _tabHorizontalInset = 2;

/// 浏览器式顶栏标签条：左侧为标题栏样式的固定主页入口（不可关闭，点击返回主页），
/// 右侧为可关闭的书籍标签页与保留可拖动空白区。
///
/// 所有点击交互均不主动抢夺文本焦点，保护输入法组词态；
/// 节点结构在激活态切换间保持不变，避免桌面端语义树重挂异常。
class WindowTabStrip extends StatefulWidget {
  const WindowTabStrip({
    super.key,
    required this.platform,
    required this.tabs,
    required this.activeBookId,
    required this.onSelectHome,
    required this.onSelectBook,
    required this.onCloseBook,
    this.activeChapterTitle,
    this.disabled = false,
  });

  final PlatformServices platform;
  final List<BookTab> tabs;
  final String? activeBookId;
  final VoidCallback onSelectHome;
  final ValueChanged<String> onSelectBook;
  final ValueChanged<String> onCloseBook;
  final String? activeChapterTitle;
  final bool disabled;

  @override
  State<WindowTabStrip> createState() => _WindowTabStripState();
}

class _WindowTabStripState extends State<WindowTabStrip> {
  final ScrollController _scroll = ScrollController();
  double _lastTabWidth = _preferredBookTabWidth;

  @override
  void didUpdateWidget(covariant WindowTabStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String? next = widget.activeBookId;
    if (next != null &&
        (next != oldWidget.activeBookId ||
            widget.tabs.length != oldWidget.tabs.length)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureTabVisible(next);
      });
    }
  }

  void _ensureTabVisible(String bookId) {
    if (!_scroll.hasClients) return;
    final int index = widget.tabs.indexWhere((BookTab t) => t.bookId == bookId);
    if (index < 0) return;
    final double start = index * _lastTabWidth;
    final double end = start + _lastTabWidth;
    final ScrollPosition position = _scroll.position;
    final double viewport = position.viewportDimension;
    if (viewport <= 0) return;
    double target = position.pixels;
    if (start < position.pixels) {
      target = start;
    } else if (end > position.pixels + viewport) {
      target = end - viewport;
    }
    target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() > 0.5) {
      _scroll.jumpTo(target);
    }
  }

  void _onScrollWheel(PointerScrollEvent event) {
    if (!_scroll.hasClients) return;
    final double delta = event.scrollDelta.dx.abs() > 0
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    if (delta == 0) return;
    final ScrollPosition pos = _scroll.position;
    final double next = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    if ((next - pos.pixels).abs() > 0.5) {
      _scroll.jumpTo(next);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool homeActive = widget.activeBookId == null;
    final bool firstBookActive =
        widget.tabs.isNotEmpty &&
        widget.tabs.first.bookId == widget.activeBookId;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(width: kPageFrameInset),
        _PinnedHomeTab(
          active: homeActive,
          showTrailingDivider:
              !homeActive && widget.tabs.isNotEmpty && !firstBookActive,
          disabled: widget.disabled,
          onSelect: widget.onSelectHome,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double maxTabsWidth = math.max(
                0,
                constraints.maxWidth - _minDragAreaWidth,
              );
              final int count = widget.tabs.length;
              if (count == 0 || maxTabsWidth <= 0) {
                return WindowDragArea(
                  key: const ValueKey('window-drag-area'),
                  platform: widget.platform,
                  child: const SizedBox.expand(),
                );
              }
              final double tabWidth = (maxTabsWidth / count).clamp(
                _minBookTabWidth,
                _preferredBookTabWidth,
              );
              _lastTabWidth = tabWidth;
              final double totalWidth = tabWidth * count;
              final bool overflow = totalWidth > maxTabsWidth + 0.5;
              final double stripWidth = overflow ? maxTabsWidth : totalWidth;
              final Widget bookRow = Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < count; i++)
                    _BookTabTile(
                      key: ValueKey('tab-book-${widget.tabs[i].bookId}'),
                      tab: widget.tabs[i],
                      width: tabWidth,
                      active: widget.tabs[i].bookId == widget.activeBookId,
                      showTrailingDivider: _shouldShowDivider(i),
                      tooltip: _tooltipFor(widget.tabs[i]),
                      disabled: widget.disabled,
                      onSelect: () =>
                          widget.onSelectBook(widget.tabs[i].bookId),
                      onClose: () => widget.onCloseBook(widget.tabs[i].bookId),
                    ),
                ],
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: stripWidth,
                    child: overflow
                        ? Listener(
                            onPointerSignal: (event) {
                              if (event is PointerScrollEvent) {
                                _onScrollWheel(event);
                              }
                            },
                            child: SingleChildScrollView(
                              key: const ValueKey('tab-strip-scroll'),
                              controller: _scroll,
                              scrollDirection: Axis.horizontal,
                              physics: const ClampingScrollPhysics(),
                              child: bookRow,
                            ),
                          )
                        : bookRow,
                  ),
                  Expanded(
                    child: WindowDragArea(
                      key: const ValueKey('window-drag-area'),
                      platform: widget.platform,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  bool _shouldShowDivider(int index) {
    final BookTab current = widget.tabs[index];
    if (current.bookId == widget.activeBookId) return false;
    if (index + 1 >= widget.tabs.length) return true;
    return widget.tabs[index + 1].bookId != widget.activeBookId;
  }

  String _tooltipFor(BookTab tab) {
    final String? chapter = widget.activeChapterTitle?.trim();
    if (tab.bookId == widget.activeBookId &&
        chapter != null &&
        chapter.isNotEmpty) {
      return '${tab.title} · $chapter';
    }
    return tab.title;
  }
}

/// 圆角矩形胶囊标签表面：激活态与非激活态均使用 6px 四角圆角胶囊与等大 1px 边框槽位，
/// 切换激活态时文字、图标与关闭按钮零位移；激活态填充主画布色并显示发丝线边框，非激活态透明/悬停高亮。
class _CapsuleTabSurface extends StatelessWidget {
  const _CapsuleTabSurface({
    required this.surfaceKey,
    required this.active,
    required this.hovered,
    required this.child,
    this.inset,
  });

  final Key surfaceKey;
  final bool active;
  final bool hovered;
  final Widget child;
  final EdgeInsetsGeometry? inset;

  @override
  Widget build(BuildContext context) {
    final Color background = active
        ? paperOrInk(context)
        : (hovered ? tabHoverSurfaceColor(context) : Colors.transparent);
    final Color borderColor = active
        ? hairlineColor(context)
        : Colors.transparent;

    return Padding(
      padding:
          inset ??
          const EdgeInsets.symmetric(
            horizontal: _tabHorizontalInset,
            vertical: _tabVerticalInset,
          ),
      child: Container(
        key: surfaceKey,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(_tabCornerRadius),
          border: Border.all(color: borderColor),
        ),
        child: child,
      ),
    );
  }
}

/// 激活页签左侧的强调色状态圆点；固定占据 6px 槽位并通过透明度切换显隐，避免标签切换时发生横向位移。
class _ActiveTabDot extends StatelessWidget {
  const _ActiveTabDot({required this.dotKey, required this.active});

  final Key dotKey;
  final bool active;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: active ? 1.0 : 0.0,
    duration: reducedMotion(context, motionFast),
    child: Container(
      key: dotKey,
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: accentColor(context),
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// 固定书架标签：紧凑展示书架图标与「书架」文本，激活时将图标高亮为主题强调色。
class _PinnedHomeTab extends StatefulWidget {
  const _PinnedHomeTab({
    required this.active,
    required this.showTrailingDivider,
    required this.disabled,
    required this.onSelect,
  });

  final bool active;
  final bool showTrailingDivider;
  final bool disabled;
  final VoidCallback onSelect;

  @override
  State<_PinnedHomeTab> createState() => _PinnedHomeTabState();
}

class _PinnedHomeTabState extends State<_PinnedHomeTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color border = hairlineColor(context);
    final bool active = widget.active;
    final bool clickable = !widget.disabled && !active;
    final String label = active ? '书架' : '返回书架';
    final Color foreground = active || _hovered
        ? bodyTextColor(context)
        : mutedTextColor(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          selected: active,
          label: label,
          excludeSemantics: true,
          child: Tooltip(
            message: label,
            triggerMode: TooltipTriggerMode.manual,
            excludeFromSemantics: true,
            style: const TooltipThemeData(preferBelow: true),
            child: MouseRegion(
              cursor: clickable
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (e) {
                if (isRealMousePointer(e)) setState(() => _hovered = true);
              },
              onExit: (e) {
                if (isRealMousePointer(e)) setState(() => _hovered = false);
              },
              child: GestureDetector(
                key: const ValueKey('tab-home'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.disabled ? null : widget.onSelect,
                child: _CapsuleTabSurface(
                  surfaceKey: const ValueKey('tab-home-surface'),
                  active: active,
                  hovered: clickable && _hovered,
                  inset: const EdgeInsets.fromLTRB(
                    0,
                    _tabVerticalInset,
                    _tabHorizontalInset,
                    _tabVerticalInset,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 100),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FluentIcons.library,
                              size: 14,
                              color: active ? accentColor(context) : foreground,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '书架',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                                color: foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // 始终保留固定宽度的分隔槽位，仅切换颜色显示/隐藏，避免激活首张书籍标签时
        // 整排书籍标签向左/向右发生横向位移。
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Center(
            child: SizedBox(
              width: 1,
              height: 14,
              child: ColoredBox(
                color: widget.showTrailingDivider && !_hovered
                    ? border
                    : Colors.transparent,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BookTabTile extends StatefulWidget {
  const _BookTabTile({
    super.key,
    required this.tab,
    required this.width,
    required this.active,
    required this.showTrailingDivider,
    required this.tooltip,
    required this.disabled,
    required this.onSelect,
    required this.onClose,
  });

  final BookTab tab;
  final double width;
  final bool active;
  final bool showTrailingDivider;
  final String tooltip;
  final bool disabled;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  State<_BookTabTile> createState() => _BookTabTileState();
}

class _BookTabTileState extends State<_BookTabTile> {
  bool _hovered = false;
  bool _closeHovered = false;

  @override
  Widget build(BuildContext context) {
    final Color border = hairlineColor(context);
    final bool active = widget.active;
    final bool isTouch = InputModeScope.isTouchOf(context);
    final bool showClose = active || _hovered || _closeHovered || isTouch;

    final Widget closeButton = Semantics(
      button: true,
      label: '关闭 ${widget.tab.title}',
      excludeSemantics: true,
      child: Tooltip(
        message: '关闭标签页',
        triggerMode: TooltipTriggerMode.manual,
        excludeFromSemantics: true,
        style: const TooltipThemeData(preferBelow: true),
        child: MouseRegion(
          cursor: widget.disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (e) {
            if (isRealMousePointer(e)) setState(() => _closeHovered = true);
          },
          onExit: (e) {
            if (isRealMousePointer(e)) setState(() => _closeHovered = false);
          },
          child: GestureDetector(
            key: ValueKey('tab-close-${widget.tab.bookId}'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.disabled ? null : widget.onClose,
            child: Container(
              width: isTouch ? 28 : 20,
              height: isTouch ? 28 : 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _closeHovered
                    ? bodyTextColor(context).withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(
                FluentIcons.chrome_close,
                size: 8.5,
                color: _closeHovered || active || _hovered
                    ? bodyTextColor(context)
                    : mutedTextColor(context),
              ),
            ),
          ),
        ),
      ),
    );

    final Widget closeSlot = IgnorePointer(
      ignoring: !showClose,
      child: AnimatedOpacity(
        opacity: showClose ? 1.0 : 0.0,
        duration: reducedMotion(context, motionFast),
        child: closeButton,
      ),
    );

    final Widget selectArea = Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: widget.tab.title,
        excludeSemantics: true,
        child: Tooltip(
          message: widget.tooltip,
          triggerMode: TooltipTriggerMode.manual,
          excludeFromSemantics: true,
          style: const TooltipThemeData(preferBelow: true),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.disabled ? null : widget.onSelect,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 4),
              child: Row(
                children: [
                  _ActiveTabDot(
                    dotKey: ValueKey(
                      'tab-book-active-dot-${widget.tab.bookId}',
                    ),
                    active: active,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.tab.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        strutStyle: const StrutStyle(
                          fontSize: 12,
                          height: 1.2,
                          leadingDistribution: TextLeadingDistribution.even,
                          forceStrutHeight: true,
                        ),
                        textHeightBehavior: const TextHeightBehavior(
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          leadingDistribution: TextLeadingDistribution.even,
                          fontWeight: FontWeight.w400,
                          color: active || _hovered
                              ? bodyTextColor(context)
                              : mutedTextColor(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      width: widget.width,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (event) {
              if (!widget.disabled && event.buttons == kMiddleMouseButton) {
                widget.onClose();
              }
            },
            child: MouseRegion(
              cursor: widget.disabled
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              onEnter: (e) {
                if (isRealMousePointer(e)) setState(() => _hovered = true);
              },
              onExit: (e) {
                if (isRealMousePointer(e)) setState(() => _hovered = false);
              },
              child: _CapsuleTabSurface(
                surfaceKey: ValueKey('tab-book-surface-${widget.tab.bookId}'),
                active: active,
                hovered: !widget.disabled && _hovered,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Row(children: [selectArea, closeSlot]),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 11,
            bottom: 11,
            width: 1,
            child: IgnorePointer(
              child: ColoredBox(
                color: widget.showTrailingDivider && !_hovered
                    ? border
                    : Colors.transparent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
