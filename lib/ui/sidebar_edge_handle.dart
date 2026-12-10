import 'package:fluent_ui/fluent_ui.dart';

import 'motion.dart';
import 'theme/tokens.dart';

/// 侧栏右边缘垂直居中的窄短竖条触发器。
///
/// 常态低存在感常驻，悬停或键盘聚焦时轻度加宽提亮并展示提示；
/// 指针点击不主动抢占文本焦点，保护输入法组词态。
class SidebarEdgeHandle extends StatefulWidget {
  const SidebarEdgeHandle({
    super.key,
    required this.expanded,
    required this.disabled,
    required this.onToggle,
  });

  final bool expanded;
  final bool disabled;
  final VoidCallback onToggle;

  static const double hitWidth = 14;
  static const double hitHeight = 56;

  @override
  State<SidebarEdgeHandle> createState() => _SidebarEdgeHandleState();
}

class _SidebarEdgeHandleState extends State<SidebarEdgeHandle> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  void _trigger() {
    if (!widget.disabled) widget.onToggle();
  }

  @override
  Widget build(BuildContext context) {
    final bool active = !widget.disabled && (_hovered || _focused || _pressed);
    final String label = widget.expanded ? '收起目录侧栏' : '展开目录侧栏';
    final Duration duration = reducedMotion(context, motionFast);
    final Color restColor = Color.lerp(
      paperOrInk(context),
      mutedTextColor(context),
      0.38,
    )!;
    final Color barColor = widget.disabled
        ? restColor.withValues(alpha: 0.45)
        : _pressed
        ? accentColor(context)
        : active
        ? accentTextColor(context)
        : restColor;

    return Semantics(
      button: true,
      enabled: !widget.disabled,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: widget.disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (_) {
            if (!_hovered) setState(() => _hovered = true);
          },
          onExit: (_) {
            if (_hovered) setState(() => _hovered = false);
          },
          child: FocusableActionDetector(
            enabled: !widget.disabled,
            onFocusChange: (bool value) {
              if (_focused != value) setState(() => _focused = value);
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _trigger();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: widget.disabled
                  ? null
                  : (_) => setState(() => _pressed = true),
              onTapUp: widget.disabled
                  ? null
                  : (_) => setState(() => _pressed = false),
              onTapCancel: () {
                if (_pressed) setState(() => _pressed = false);
              },
              onTap: widget.disabled ? null : _trigger,
              child: AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                width: SidebarEdgeHandle.hitWidth,
                height: SidebarEdgeHandle.hitHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active
                      ? hoverSurfaceColor(context).withValues(alpha: 0.9)
                      : Colors.transparent,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(6),
                  ),
                  border: _focused && !widget.disabled
                      ? Border.all(color: accentTextColor(context), width: 1.5)
                      : null,
                ),
                child: AnimatedContainer(
                  key: const ValueKey('sidebar-edge-handle-bar'),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: active ? 5 : 4,
                  height: active ? 44 : 36,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(3),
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
