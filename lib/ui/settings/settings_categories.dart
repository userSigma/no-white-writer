import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../input_mode.dart';
import '../theme/tokens.dart';

enum SettingsCategory {
  appearance('settings.category.appearance'),
  editor('settings.category.editor'),
  files('settings.category.files'),
  about('settings.about');

  const SettingsCategory(this.labelKey);
  final String labelKey;
}

/// 分类导航：桌面端左侧纵向列表，紧凑视口顶部横向胶囊条。
class SettingsCategories extends StatefulWidget {
  const SettingsCategories({
    super.key,
    required this.selected,
    required this.onChanged,
    this.axis = Axis.vertical,
  });

  final SettingsCategory selected;
  final ValueChanged<SettingsCategory>? onChanged;
  final Axis axis;

  @override
  State<SettingsCategories> createState() => _SettingsCategoriesState();
}

class _SettingsCategoriesState extends State<SettingsCategories> {
  SettingsCategory? _hovered;

  void _setHovered(SettingsCategory? category) {
    if (_hovered != category) setState(() => _hovered = category);
  }

  @override
  Widget build(BuildContext context) => FluentTheme(
    // 避免透明底色与状态色之间的插值在移入、移出时产生深色。
    data: FluentTheme.of(context)
        .copyWith(fasterAnimationDuration: Duration.zero),
    child: widget.axis == Axis.horizontal
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: <Widget>[
                for (int i = 0; i < SettingsCategory.values.length; i++)
                  _pill(
                    context,
                    SettingsCategory.values[i],
                    isLast: i == SettingsCategory.values.length - 1,
                  ),
              ],
            ),
          )
        : SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final category in SettingsCategory.values)
                  _row(context, category),
              ],
            ),
          ),
  );

  Widget _pill(
    BuildContext context,
    SettingsCategory category, {
    required bool isLast,
  }) {
    final bool active = widget.selected == category;
    final ValueChanged<SettingsCategory>? onChanged = widget.onChanged;
    final Color activeBg = activeSurfaceColor(context);
    final Color hoverBg = hoverSurfaceColor(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(end: isLast ? 0 : 8),
      child: MouseRegion(
        onEnter: (e) {
          if (isRealMousePointer(e)) _setHovered(category);
        },
        onHover: (e) {
          if (isRealMousePointer(e)) _setHovered(category);
        },
        onExit: (e) {
          if (isRealMousePointer(e) && _hovered == category) _setHovered(null);
        },
        child: Semantics(
          selected: active,
          child: Button(
            key: ValueKey('settings-category-${category.name}'),
            onPressed: onChanged == null ? null : () => onChanged(category),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  side: BorderSide(
                    color: active
                        ? accentColor(context)
                        : hairlineColor(context),
                  ),
                ),
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (active) return activeBg;
                if (states.contains(WidgetState.disabled)) {
                  return Colors.transparent;
                }
                if (states.contains(WidgetState.pressed)) return activeBg;
                if (onChanged != null && _hovered == category) return hoverBg;
                return Colors.transparent;
              }),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    t(context, category.labelKey),
                    maxLines: 1,
                    style: TextStyle(
                      color: active
                          ? accentTextColor(context)
                          : bodyTextColor(context),
                      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, SettingsCategory category) {
    final active = widget.selected == category;
    final onChanged = widget.onChanged;
    final background = active
        ? activeSurfaceColor(context)
        : onChanged != null && _hovered == category
        ? hoverSurfaceColor(context)
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      // 悬停直接跟踪鼠标，不依赖 Fluent 的焦点高亮模式。
      child: MouseRegion(
        onEnter: (e) {
          if (isRealMousePointer(e)) _setHovered(category);
        },
        onHover: (e) {
          if (isRealMousePointer(e)) _setHovered(category);
        },
        onExit: (e) {
          if (isRealMousePointer(e) && _hovered == category) _setHovered(null);
        },
        child: Semantics(
          selected: active,
          child: Button(
            key: ValueKey('settings-category-${category.name}'),
            onPressed: onChanged == null ? null : () => onChanged(category),
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
              shape: const WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              backgroundColor: WidgetStatePropertyAll(background),
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                t(context, category.labelKey),
                style: TextStyle(
                  color: active
                      ? accentTextColor(context)
                      : bodyTextColor(context),
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
