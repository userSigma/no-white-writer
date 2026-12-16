import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import 'input_mode.dart';
import 'theme/tokens.dart';

/// The resting surface has no stroke. Keyboard focus remains a separate layer.
const borderlessMenuShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(5)),
  side: BorderSide.none,
);

/// 危险删除确认主按钮样式（朱膘红实底 + 白字）。
ButtonStyle dangerFilledButtonStyle() => ButtonStyle(
  backgroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) {
      return AppColors.danger.withValues(alpha: 0.45);
    }
    if (states.contains(WidgetState.pressed)) {
      return AppColors.dangerPressed;
    }
    if (states.contains(WidgetState.hovered)) {
      return const Color(0xFFCE4739);
    }
    return AppColors.danger;
  }),
  foregroundColor: const WidgetStatePropertyAll(Colors.white),
);

/// 紧凑菜单的共享尺寸与字号令牌。
const double kAppMenuFontSize = 12.5;
const double kAppMenuShortcutFontSize = 10.5;
const double kAppMenuSurfacePadding = 4.0;
const double kAppMenuRowHorizontalPadding = 10.0;
const double kAppMenuCheckSlotWidth = 16.0;
const double kAppMenuCheckGap = 2.0;
const double kAppMenuShortcutGap = 8.0;
const double kAppMenuChevronGap = 6.0;
const double kAppMenuChevronSlotWidth = 12.0;
const double kAppMenuMinWidth = 92.0;
const double kAppMenuMaxWidth = 280.0;

typedef AppMenuMeasureItem = ({
  String label,
  String? shortcut,
  bool checked,
  bool hasChildren,
});

/// 按菜单项文字、快捷键与左右槽位自适应计算紧凑面板宽度。
double measureAppMenuWidth(
  BuildContext context,
  Iterable<AppMenuMeasureItem> items, {
  required double maxAvailableWidth,
  double minWidth = kAppMenuMinWidth,
  double maxWidth = kAppMenuMaxWidth,
}) {
  final List<AppMenuMeasureItem> list = items.toList();
  final double upper = math.min(maxWidth, math.max(1.0, maxAvailableWidth));
  final double lower = math.min(minWidth, upper);
  if (list.isEmpty) return lower;

  final TextScaler scaler = MediaQuery.textScalerOf(context);
  final TextDirection direction = Directionality.of(context);
  final TextStyle base = DefaultTextStyle.of(context).style;
  final TextStyle labelStyle = base.copyWith(
    fontSize: kAppMenuFontSize,
    height: 1.25,
  );
  final TextStyle shortcutStyle = base.copyWith(
    fontSize: kAppMenuShortcutFontSize,
    height: 1.2,
  );

  double measureText(String text, TextStyle style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final double w = painter.width;
    painter.dispose();
    return w;
  }

  final bool hasCheck = list.any((AppMenuMeasureItem item) => item.checked);
  final bool hasSubmenu = list.any(
    (AppMenuMeasureItem item) => item.hasChildren,
  );
  double maxContent = 0;
  for (final AppMenuMeasureItem item in list) {
    double rowWidth = measureText(item.label, labelStyle);
    if (item.shortcut != null) {
      rowWidth +=
          kAppMenuShortcutGap + measureText(item.shortcut!, shortcutStyle);
    }
    if (rowWidth > maxContent) maxContent = rowWidth;
  }

  final double chrome =
      (kAppMenuSurfacePadding * 2 + 2.0) +
      (kAppMenuRowHorizontalPadding * 2) +
      (hasCheck ? kAppMenuCheckSlotWidth + kAppMenuCheckGap : 0) +
      (hasSubmenu ? kAppMenuChevronGap + kAppMenuChevronSlotWidth : 0) +
      6.0;
  return (maxContent + chrome).ceilToDouble().clamp(lower, upper).toDouble();
}

ButtonStyle borderlessRowStyle({
  Color? background,
  Color? foreground,
  Color? hoverBackground,
  EdgeInsetsGeometry? padding,
}) => ButtonStyle(
  padding: padding == null ? null : WidgetStatePropertyAll(padding),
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
    padding: const EdgeInsets.all(kAppMenuSurfacePadding),
    decoration: BoxDecoration(
      color: menuSurfaceColor(context),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: hairlineColor(context)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x22000000),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
        BoxShadow(
          color: Color(0x10000000),
          blurRadius: 4,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: child,
  );
}

/// Shared row height for menu surfaces and their popup layout calculations.
double appMenuRowHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return math.max(30.0, 22 + (scale - 1).clamp(0.0, 3.0) * 18).toDouble();
}

/// A single row in the shared menu grammar.
class AppMenuItem extends StatefulWidget {
  const AppMenuItem({
    super.key,
    required this.label,
    this.onPressed,
    this.checked = false,
    this.hasChildren = false,
    this.reserveCheckSlot = false,
    this.reserveChevronSlot = false,
    this.selected = false,
    this.keyboardFocused = false,
    this.destructive = false,
    this.shortcut,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool checked;
  final bool hasChildren;
  final bool reserveCheckSlot;
  final bool reserveChevronSlot;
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
          padding: EdgeInsets.zero,
          background: background,
          hoverBackground: background,
          foreground: enabled ? fg : theme.resources.textFillColorDisabled,
        ),
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: kAppMenuRowHorizontalPadding,
          ),
          child: Row(
            children: [
              if (checked || widget.reserveCheckSlot) ...[
                SizedBox(
                  width: kAppMenuCheckSlotWidth,
                  child: checked
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Icon(
                            FluentIcons.check_mark,
                            size: 11,
                            color: accentTextColor(context),
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: kAppMenuCheckGap),
              ],
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.start,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: kAppMenuFontSize,
                    height: 1.25,
                  ),
                ),
              ),
              if (shortcut != null) ...[
                const SizedBox(width: kAppMenuShortcutGap),
                Text(
                  shortcut,
                  maxLines: 1,
                  style: TextStyle(
                    color: theme.resources.textFillColorSecondary,
                    fontSize: kAppMenuShortcutFontSize,
                    height: 1.2,
                  ),
                ),
              ],
              if (hasChildren || widget.reserveChevronSlot) ...[
                const SizedBox(width: kAppMenuChevronGap),
                SizedBox(
                  width: kAppMenuChevronSlotWidth,
                  child: hasChildren
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: Icon(
                            FluentIcons.chevron_right,
                            size: 10,
                            color: theme.resources.textFillColorSecondary,
                          ),
                        )
                      : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (e) {
        if (isRealMousePointer(e)) _setPointerInside(true);
      },
      onHover: (e) {
        if (isRealMousePointer(e)) _setPointerInside(true);
      },
      onExit: (e) {
        if (isRealMousePointer(e)) _setPointerInside(false);
      },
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
