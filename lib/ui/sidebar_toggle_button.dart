import 'package:fluent_ui/fluent_ui.dart';

import 'motion.dart';
import 'theme/tokens.dart';

/// 正文画布左上角 30×30 静谧目录侧栏切换按钮。
///
/// 常态无背景、无边框，悬停或键盘聚焦时显现轻柔底色与焦点环；
/// 指针点击不主动抢占文本焦点，保护输入法组词态。
class SidebarToggleButton extends StatefulWidget {
  const SidebarToggleButton({
    super.key,
    required this.expanded,
    required this.disabled,
    required this.onToggle,
  });

  final bool expanded;
  final bool disabled;
  final VoidCallback onToggle;

  static const double hitSize = 30;

  @override
  State<SidebarToggleButton> createState() => _SidebarToggleButtonState();
}

class _SidebarToggleButtonState extends State<SidebarToggleButton> {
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
    final Color hover = hoverSurfaceColor(context);
    final Color backgroundColor = widget.disabled
        ? hover.withValues(alpha: 0)
        : _pressed
        ? activeSurfaceColor(context)
        : (_hovered || _focused)
        ? hover
        : hover.withValues(alpha: 0);
    final Color iconColor = widget.disabled
        ? mutedTextColor(context).withValues(alpha: 0.45)
        : active
        ? bodyTextColor(context)
        : mutedTextColor(context);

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
                width: SidebarToggleButton.hitSize,
                height: SidebarToggleButton.hitSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(6),
                  border: _focused && !widget.disabled
                      ? Border.all(color: accentColor(context), width: 1.5)
                      : null,
                ),
                child: Icon(FluentIcons.side_panel, size: 15, color: iconColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
