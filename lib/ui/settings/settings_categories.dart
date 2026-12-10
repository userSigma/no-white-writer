import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../theme/tokens.dart';

enum SettingsCategory {
  appearance('settings.category.appearance'),
  editor('settings.category.editor'),
  files('settings.category.files'),
  about('settings.about');

  const SettingsCategory(this.labelKey);
  final String labelKey;
}

/// 分类与设置内容分别滚动，小窗口下仍保持左右两栏。
class SettingsCategories extends StatefulWidget {
  const SettingsCategories({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final SettingsCategory selected;
  final ValueChanged<SettingsCategory>? onChanged;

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
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final category in SettingsCategory.values)
            _row(context, category),
        ],
      ),
    ),
  );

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
        onEnter: (_) => _setHovered(category),
        onHover: (_) => _setHovered(category),
        onExit: (_) {
          if (_hovered == category) _setHovered(null);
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
            child: Row(
              children: <Widget>[
                Container(
                  key: active
                      ? ValueKey('settings-category-marker-${category.name}')
                      : null,
                  width: 2,
                  height: 16,
                  decoration: BoxDecoration(
                    color: active
                        ? accentTextColor(context)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t(context, category.labelKey),
                    style: TextStyle(
                      color: bodyTextColor(context),
                      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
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
