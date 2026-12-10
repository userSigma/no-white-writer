import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import 'theme/tokens.dart';

/// The resting surface has no stroke. Keyboard focus remains a separate layer.
const borderlessMenuShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(4)),
  side: BorderSide.none,
);

ButtonStyle borderlessRowStyle({
  Color? background,
  Color? foreground,
  Color? hoverBackground,
}) => ButtonStyle(
  shape: const WidgetStatePropertyAll(borderlessMenuShape),
  backgroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) return Colors.transparent;
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.hovered)) {
      return hoverBackground ?? background;
    }
    return background;
  }),
  foregroundColor: foreground == null
      ? null
      : WidgetStatePropertyAll(foreground),
);

/// Shared opaque menu surface for app menus and editable-text toolbars.
class AppMenuSurface extends StatelessWidget {
  const AppMenuSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: menuSurfaceColor(context),
      borderRadius: BorderRadius.circular(4),
      boxShadow: const [
        BoxShadow(
          color: Color(0x26000000),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: child,
  );
}

/// Shared row height for menu surfaces and their popup layout calculations.
double appMenuRowHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return math.max(38.0, 24 + (scale - 1).clamp(0.0, 3.0) * 22).toDouble();
}

/// A single row in the shared menu grammar.
class AppMenuItem extends StatefulWidget {
  const AppMenuItem({
    super.key,
    required this.label,
    this.onPressed,
    this.checked = false,
    this.hasChildren = false,
    this.selected = false,
    this.keyboardFocused = false,
    this.destructive = false,
    this.shortcut,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool checked;
  final bool hasChildren;
  final bool selected;
  final bool keyboardFocused;
  final bool destructive;
  final String? shortcut;

  @override
  State<AppMenuItem> createState() => _AppMenuItemState();
}

class _AppMenuItemState extends State<AppMenuItem> {
  bool _pointerInside = false;

  void _setPointerInside(bool value) {
    if (_pointerInside == value) return;
    setState(() => _pointerInside = value);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final onPressed = widget.onPressed;
    final checked = widget.checked;
    final selected = widget.selected;
    final shortcut = widget.shortcut;
    final hasChildren = widget.hasChildren;
    final keyboardFocused = widget.keyboardFocused;
    final destructive = widget.destructive;
    final rowHeight = appMenuRowHeight(context);
    final enabled = onPressed != null;
    final theme = FluentTheme.of(context);
    final fg = destructive
        ? appThemeOf(context)
              .readableMenuText(theme.resources.systemFillColorCritical)
        : (checked || selected
              ? accentTextColor(context)
              : bodyTextColor(context));
    // Pointer feedback must not depend on Fluent's focus-highlight mode. The
    // same explicit fill is used for every Button state, including after an
    // application switch or the system screenshot overlay dismisses.
    final background = selected
        ? activeSurfaceColor(context)
        : (enabled && _pointerInside
              ? hoverSurfaceColor(context)
              : menuSurfaceColor(context));
    // Interpolate between opaque menu colors. Transparent black causes a dark
    // pulse when Button's implicit color animation blends in or out.
    final row = SizedBox(
      height: rowHeight,
      child: Button(
        style: borderlessRowStyle(
          background: background,
          hoverBackground: background,
          foreground: enabled ? fg : theme.resources.textFillColorDisabled,
        ),
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: checked
                    ? Icon(
                        FluentIcons.check_mark,
                        size: 13,
                        color: accentTextColor(context),
                      )
                    : null,
              ),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.start,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (shortcut != null) ...[
                const SizedBox(width: 12),
                Text(
                  shortcut,
                  maxLines: 1,
                  style: TextStyle(
                    color: theme.resources.textFillColorSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
              SizedBox(
                width: 18,
                child: hasChildren
                    ? Icon(
                        FluentIcons.chevron_right,
                        size: 11,
                        color: theme.resources.textFillColorSecondary,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => _setPointerInside(true),
      onHover: (_) => _setPointerInside(true),
      onExit: (_) => _setPointerInside(false),
      child: MergeSemantics(
        child: Semantics(
          checked: checked,
          selected: selected,
          enabled: enabled,
          // Keep the Button subtree mounted when switching input modes so the
          // hover target is not detached and re-entered during a repaint.
          child: FocusBorder(focused: keyboardFocused, child: row),
        ),
      ),
    );
  }
}
