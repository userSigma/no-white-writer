import 'dart:ui' show PathMetric;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/models.dart';
import '../theme/tokens.dart';
import '../text_context_menu.dart';
import 'color_picker_dialog.dart';

/// 「新建自定义主题」对话框的返回值。
class CustomThemeDraft {
  const CustomThemeDraft(this.background, this.accent, this.name);
  final int background;
  final int accent;
  final String name;
}

/// 新建或编辑自定义主题：背景色 + 提示颜色（色板 + 弹窗拾色器）+ 命名 + 实时预览。
class CustomThemeDialog extends StatefulWidget {
  const CustomThemeDialog({super.key, this.initialTheme});

  final CustomTheme? initialTheme;

  @override
  State<CustomThemeDialog> createState() => _CustomThemeDialogState();
}

class _CustomThemeDialogState extends State<CustomThemeDialog> {
  static const List<Color> _backgroundPresets = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFFFAF9F5),
    Color(0xFFF2F0EA),
    Color(0xFFFDF6EC),
    Color(0xFFF5F0E6),
    Color(0xFFEFE6D5),
    Color(0xFFF0F4EF),
    Color(0xFFEAF2F0),
    Color(0xFF292A2F),
    Color(0xFF1E1F22),
    Color(0xFF26272B),
    Color(0xFF181515),
    Color(0xFF000000),
  ];

  static const List<Color> _accentPresets = <Color>[
    AppColors.ruanCui,
    AppColors.faCui,
    Color(0xFFA6402B),
    Color(0xFFC9795F),
    Color(0xFF8E3524),
    Color(0xFF5C8A57),
    Color(0xFF2F6E5A),
    Color(0xFF3A6EA5),
    Color(0xFF6B4FA0),
    Color(0xFFB07D2B),
    Color(0xFF9A3B57),
    Color(0xFF3B7C8F),
  ];

  late final TextEditingController _name;
  late Color _background;
  late Color _accent;

  bool get _isEditing => widget.initialTheme != null;

  @override
  void initState() {
    super.initState();
    final CustomTheme? initial = widget.initialTheme;
    _name = TextEditingController(text: initial?.name ?? '');
    _background = initial != null ? Color(initial.background) : AppColors.paper;
    _accent = initial != null ? Color(initial.accent) : AppColors.ruanCui;
    if (_isEditing) {
      _name.addListener(_onNameChanged);
    }
  }

  void _onNameChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_isEditing) {
      _name.removeListener(_onNameChanged);
    }
    _name.dispose();
    super.dispose();
  }

  void _selectBackground(Color c) {
    if (c == _background) return;
    setState(() => _background = c);
  }

  void _selectAccent(Color c) {
    if (c == _accent) return;
    setState(() => _accent = c);
  }

  @override
  Widget build(BuildContext context) {
    final bool canConfirm = !_isEditing || _name.text.trim().isNotEmpty;
    return ContentDialog(
      title: Text(
        _isEditing
            ? t(context, 'settings.theme.edit.title')
            : t(context, 'settings.theme.create.title'),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextBox(
                controller: _name,
                contextMenuBuilder: buildAppTextContextMenu,
                placeholder: t(context, 'settings.theme.name.hint'),
              ),
              const SizedBox(height: 14),
              _ColorField(
                fieldKey: 'background',
                label: t(context, 'settings.theme.background'),
                pickerTitle: t(
                  context,
                  'settings.theme.picker.backgroundTitle',
                ),
                selected: _background,
                palette: _backgroundPresets,
                onSelected: _selectBackground,
              ),
              const SizedBox(height: 14),
              _ColorField(
                fieldKey: 'accent',
                label: t(context, 'settings.theme.accent'),
                pickerTitle: t(context, 'settings.theme.picker.accentTitle'),
                selected: _accent,
                palette: _accentPresets,
                onSelected: _selectAccent,
              ),
              const SizedBox(height: 14),
              _ThemePreview(background: _background, accent: _accent),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        Button(
          onPressed: Navigator.of(context).pop,
          child: Text(t(context, 'common.cancel')),
        ),
        FilledButton(
          onPressed: canConfirm
              ? () {
                  Navigator.of(context).pop(
                    CustomThemeDraft(
                      _background.toARGB32(),
                      _accent.toARGB32(),
                      _isEditing ? _name.text.trim() : _name.text,
                    ),
                  );
                }
              : null,
          child: Text(
            _isEditing
                ? t(context, 'common.save')
                : t(context, 'settings.theme.create.confirm'),
          ),
        ),
      ],
    );
  }
}

/// 一行颜色选择：预设色板 + 自定义颜色方格（最多 1 个，已有则替换）+ 虚线框 `+` 按钮。
class _ColorField extends StatefulWidget {
  const _ColorField({
    required this.fieldKey,
    required this.label,
    required this.pickerTitle,
    required this.selected,
    required this.palette,
    required this.onSelected,
  });

  final String fieldKey;
  final String label;
  final String pickerTitle;
  final Color selected;
  final List<Color> palette;
  final ValueChanged<Color> onSelected;
  @override
  State<_ColorField> createState() => _ColorFieldState();
}

class _ColorFieldState extends State<_ColorField> {
  Color? _customColor;
  bool _customSelected = false;

  @override
  void initState() {
    super.initState();
    if (!widget.palette.contains(widget.selected)) {
      _customColor = widget.selected;
      _customSelected = true;
    }
  }

  Future<void> _pickCustomColor() async {
    final Color? picked = await showDialog<Color>(
      context: context,
      builder: (_) => ColorPickerDialog(
        title: widget.pickerTitle,
        initialColor: widget.selected,
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _customColor = picked;
      _customSelected = true;
    });
    widget.onSelected(picked);
  }

  Widget _swatch({
    Key? key,
    required Color color,
    required Color stroke,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: stroke, width: selected ? 2 : 1),
        ),
        child: selected
            ? Center(
                child: Text(
                  '✓',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color.computeLuminance() >= 0.5
                        ? Colors.black
                        : Colors.white,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color stroke = hairlineColor(context);
    final Color labelColor = bodyTextColor(context);
    final Color addColor = mutedTextColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(widget.label, style: TextStyle(fontSize: 12, color: labelColor)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final Color c in widget.palette)
              _swatch(
                color: c,
                stroke: stroke,
                selected: !_customSelected && c == widget.selected,
                onTap: () {
                  if (_customSelected) setState(() => _customSelected = false);
                  widget.onSelected(c);
                },
              ),
            if (_customColor != null)
              _swatch(
                key: ValueKey('custom-color-swatch-${widget.fieldKey}'),
                color: _customColor!,
                stroke: stroke,
                selected: _customSelected && _customColor == widget.selected,
                onTap: () {
                  setState(() => _customSelected = true);
                  widget.onSelected(_customColor!);
                },
              ),
            Tooltip(
              message: t(context, 'settings.theme.picker.addTooltip'),
              triggerMode: TooltipTriggerMode.manual,
              child: Semantics(
                button: true,
                label: widget.pickerTitle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: ValueKey('custom-color-add-${widget.fieldKey}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _pickCustomColor,
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CustomPaint(
                        painter: _DashedRRectBorderPainter(color: addColor),
                        child: Center(
                          child: Icon(
                            FluentIcons.add,
                            size: 12,
                            color: addColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DashedRRectBorderPainter extends CustomPainter {
  const _DashedRRectBorderPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect rrect = RRect.fromRectAndRadius(
      const Offset(0.6, 0.6) & Size(size.width - 1.2, size.height - 1.2),
      const Radius.circular(6),
    );
    final Path path = Path()..addRRect(rrect);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    const double dash = 3.0;
    const double gap = 2.5;
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = (distance + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectBorderPainter oldDelegate) =>
      color != oldDelegate.color;
}

/// 用草稿主题模型推导派生色，预览正文/弱化文字/强调在背景上的观感。
class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.background, required this.accent});

  final Color background;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final AppThemeData preview = AppThemeData(
      id: '_preview',
      name: '',
      background: background,
      accent: accent,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: preview.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: hairlineColor(context)),
      ),
      child: Row(
        children: <Widget>[
          Container(width: 12, height: 12, color: preview.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  t(context, 'settings.theme.preview.body'),
                  style: TextStyle(color: preview.bodyText, fontSize: 13),
                ),
                Text(
                  t(context, 'settings.theme.preview.muted'),
                  style: TextStyle(color: preview.mutedText, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: preview.accentSoft,
            ),
          ),
        ],
      ),
    );
  }
}

/// 重命名自定义主题。
class RenameThemeDialog extends StatefulWidget {
  const RenameThemeDialog({super.key, required this.initial});

  final String initial;

  @override
  State<RenameThemeDialog> createState() => _RenameThemeDialogState();
}

class _RenameThemeDialogState extends State<RenameThemeDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: Text(t(context, 'settings.theme.rename.title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextBox(
              controller: _controller,
              autofocus: true,
              contextMenuBuilder: buildAppTextContextMenu,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        Button(
          onPressed: Navigator.of(context).pop,
          child: Text(t(context, 'common.cancel')),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(t(context, 'common.confirm')),
        ),
      ],
    );
  }
}
