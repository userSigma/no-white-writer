import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/i18n/i18n.dart';
import '../text_context_menu.dart';
import '../theme/tokens.dart';

/// 弹窗选色器：Hue-Saturation 色相环 + 色深滑块 + RGB (0–255) 双向实时同步。
class ColorPickerDialog extends StatefulWidget {
  const ColorPickerDialog({
    super.key,
    required this.title,
    required this.initialColor,
  });

  final String title;
  final Color initialColor;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  late HSVColor _hsv;
  late final TextEditingController _r;
  late final TextEditingController _g;
  late final TextEditingController _b;
  bool _syncing = false;
  bool _rgbInvalid = false;

  Color get _currentColor => _hsv.toColor();

  static int _redOf(Color color) => (color.toARGB32() >> 16) & 0xFF;
  static int _greenOf(Color color) => (color.toARGB32() >> 8) & 0xFF;
  static int _blueOf(Color color) => color.toARGB32() & 0xFF;

  static String _hexLabel(Color color) =>
      '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    final Color initial = _hsv.toColor();
    _r = TextEditingController(text: '${_redOf(initial)}');
    _g = TextEditingController(text: '${_greenOf(initial)}');
    _b = TextEditingController(text: '${_blueOf(initial)}');
    _r.addListener(_onRgbChanged);
    _g.addListener(_onRgbChanged);
    _b.addListener(_onRgbChanged);
  }

  @override
  void dispose() {
    _r.removeListener(_onRgbChanged);
    _g.removeListener(_onRgbChanged);
    _b.removeListener(_onRgbChanged);
    _r.dispose();
    _g.dispose();
    _b.dispose();
    super.dispose();
  }

  void _updateFromHsv(HSVColor next) {
    final Color color = next.toColor();
    _syncing = true;
    try {
      _r.text = '${_redOf(color)}';
      _g.text = '${_greenOf(color)}';
      _b.text = '${_blueOf(color)}';
    } finally {
      _syncing = false;
    }
    setState(() {
      _hsv = next;
      _rgbInvalid = false;
    });
  }

  static int? _parseChannel(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final int? parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0 || parsed > 255) return null;
    return parsed;
  }

  void _onRgbChanged() {
    if (_syncing) return;
    final int? r = _parseChannel(_r.text);
    final int? g = _parseChannel(_g.text);
    final int? b = _parseChannel(_b.text);
    if (r == null || g == null || b == null) {
      setState(() => _rgbInvalid = true);
      return;
    }
    HSVColor next = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
    if (r == g && g == b) {
      next = next.withHue(_hsv.hue);
    }
    if (r == 0 && g == 0 && b == 0) {
      next = next.withSaturation(_hsv.saturation);
    }
    setState(() {
      _hsv = next;
      _rgbInvalid = false;
    });
  }

  Widget _channelField(
    String label,
    TextEditingController controller,
    Key key,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(fontSize: 11, color: mutedTextColor(context)),
          ),
          const SizedBox(height: 4),
          TextBox(
            key: key,
            controller: controller,
            keyboardType: TextInputType.number,
            contextMenuBuilder: buildAppTextContextMenu,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color preview = _currentColor;
    final Color border = hairlineColor(context);
    final int depthPercent = ((1.0 - _hsv.value) * 100).round().clamp(0, 100);
    return ContentDialog(
      key: const ValueKey('color-picker-dialog'),
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    key: const ValueKey('color-picker-preview'),
                    width: 44,
                    height: 28,
                    decoration: BoxDecoration(
                      color: preview,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: border),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _hexLabel(preview),
                    key: const ValueKey('color-picker-hex'),
                    style: TextStyle(
                      fontSize: 13,
                      color: bodyTextColor(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: _HueSaturationWheel(
                  key: const ValueKey('color-picker-wheel'),
                  hue: _hsv.hue,
                  saturation: _hsv.saturation,
                  borderColor: border,
                  onChanged: (double hue, double saturation) => _updateFromHsv(
                    _hsv.withHue(hue).withSaturation(saturation),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Text(
                    t(context, 'settings.theme.picker.depth'),
                    style: TextStyle(
                      fontSize: 12,
                      color: bodyTextColor(context),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$depthPercent%',
                    style: TextStyle(
                      fontSize: 11,
                      color: mutedTextColor(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _ShadeSlider(
                key: const ValueKey('color-picker-depth-slider'),
                baseColor: HSVColor.fromAHSV(
                  1.0,
                  _hsv.hue,
                  _hsv.saturation,
                  1.0,
                ).toColor(),
                thumbColor: preview,
                depth: (1.0 - _hsv.value).clamp(0.0, 1.0),
                borderColor: border,
                onChanged: (double depth) => _updateFromHsv(
                  _hsv.withValue((1.0 - depth).clamp(0.0, 1.0)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  _channelField('R', _r, const ValueKey('color-picker-r')),
                  const SizedBox(width: 8),
                  _channelField('G', _g, const ValueKey('color-picker-g')),
                  const SizedBox(width: 8),
                  _channelField('B', _b, const ValueKey('color-picker-b')),
                ],
              ),
              if (_rgbInvalid)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t(context, 'settings.theme.picker.rgbInvalid'),
                    style: TextStyle(fontSize: 11, color: dangerColor(context)),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        Button(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t(context, 'common.cancel')),
        ),
        FilledButton(
          key: const ValueKey('color-picker-confirm'),
          onPressed: _rgbInvalid
              ? null
              : () => Navigator.of(context).pop(_currentColor),
          child: Text(t(context, 'common.confirm')),
        ),
      ],
    );
  }
}

class _HueSaturationWheel extends StatelessWidget {
  const _HueSaturationWheel({
    super.key,
    required this.hue,
    required this.saturation,
    required this.borderColor,
    required this.onChanged,
  });

  static const double _size = 196;
  static const double _thumbRadius = 8;
  static const double _wheelRadius = _size / 2 - _thumbRadius;

  final double hue;
  final double saturation;
  final Color borderColor;
  final void Function(double hue, double saturation) onChanged;

  void _handlePosition(Offset localPosition) {
    const Offset center = Offset(_size / 2, _size / 2);
    final double dx = localPosition.dx - center.dx;
    final double dy = localPosition.dy - center.dy;
    double angle = math.atan2(dy, dx) * 180.0 / math.pi;
    if (angle < 0) angle += 360.0;
    final double nextHue = angle % 360.0;
    final double nextSat = (math.sqrt(dx * dx + dy * dy) / _wheelRadius).clamp(
      0.0,
      1.0,
    );
    onChanged(nextHue, nextSat);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanDown: (DragDownDetails d) => _handlePosition(d.localPosition),
      onPanUpdate: (DragUpdateDetails d) => _handlePosition(d.localPosition),
      child: SizedBox.square(
        dimension: _size,
        child: CustomPaint(
          painter: _WheelPainter(
            hue: hue,
            saturation: saturation,
            wheelRadius: _wheelRadius,
            thumbRadius: _thumbRadius,
            borderColor: borderColor,
          ),
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter({
    required this.hue,
    required this.saturation,
    required this.wheelRadius,
    required this.thumbRadius,
    required this.borderColor,
  });

  final double hue;
  final double saturation;
  final double wheelRadius;
  final double thumbRadius;
  final Color borderColor;

  static const List<Color> _hueColors = <Color>[
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final Rect wheelRect = Rect.fromCircle(center: center, radius: wheelRadius);

    canvas.drawCircle(
      center,
      wheelRadius,
      Paint()
        ..shader = const SweepGradient(colors: _hueColors)
            .createShader(wheelRect),
    );
    canvas.drawCircle(
      center,
      wheelRadius,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[Colors.white, Colors.white.withValues(alpha: 0.0)],
        ).createShader(wheelRect),
    );
    canvas.drawCircle(
      center,
      wheelRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = borderColor,
    );

    final double radians = hue * math.pi / 180.0;
    final Offset thumb =
        center +
        Offset(
          math.cos(radians) * saturation * wheelRadius,
          math.sin(radians) * saturation * wheelRadius,
        );
    final Color thumbFill = HSVColor.fromAHSV(
      1.0,
      hue,
      saturation,
      1.0,
    ).toColor();
    canvas.drawCircle(thumb, thumbRadius, Paint()..color = thumbFill);
    canvas.drawCircle(
      thumb,
      thumbRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.drawCircle(
      thumb,
      thumbRadius + 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x66000000),
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      hue != oldDelegate.hue ||
      saturation != oldDelegate.saturation ||
      borderColor != oldDelegate.borderColor;
}

class _ShadeSlider extends StatelessWidget {
  const _ShadeSlider({
    super.key,
    required this.baseColor,
    required this.thumbColor,
    required this.depth,
    required this.borderColor,
    required this.onChanged,
  });

  static const double _height = 28;
  static const double _thumbRadius = 8;

  final Color baseColor;
  final Color thumbColor;
  final double depth;
  final Color borderColor;
  final ValueChanged<double> onChanged;

  void _handlePosition(Offset localPosition, double totalWidth) {
    final double usable = math.max(1.0, totalWidth - _thumbRadius * 2);
    final double next = ((localPosition.dx - _thumbRadius) / usable).clamp(
      0.0,
      1.0,
    );
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (DragDownDetails d) =>
              _handlePosition(d.localPosition, width),
          onPanUpdate: (DragUpdateDetails d) =>
              _handlePosition(d.localPosition, width),
          child: SizedBox(
            height: _height,
            width: double.infinity,
            child: CustomPaint(
              painter: _ShadeSliderPainter(
                baseColor: baseColor,
                thumbColor: thumbColor,
                depth: depth,
                borderColor: borderColor,
                thumbRadius: _thumbRadius,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShadeSliderPainter extends CustomPainter {
  const _ShadeSliderPainter({
    required this.baseColor,
    required this.thumbColor,
    required this.depth,
    required this.borderColor,
    required this.thumbRadius,
  });

  final Color baseColor;
  final Color thumbColor;
  final double depth;
  final Color borderColor;
  final double thumbRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final double usable = math.max(1.0, size.width - thumbRadius * 2);
    final Rect trackRect = Rect.fromLTWH(
      thumbRadius,
      (size.height - 12) / 2,
      usable,
      12,
    );
    final RRect trackRRect = RRect.fromRectAndRadius(
      trackRect,
      const Radius.circular(6),
    );
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..shader = LinearGradient(colors: <Color>[baseColor, Colors.black])
            .createShader(trackRect),
    );
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = borderColor,
    );

    final Offset thumb = Offset(
      trackRect.left + depth.clamp(0.0, 1.0) * usable,
      size.height / 2,
    );
    canvas.drawCircle(thumb, thumbRadius, Paint()..color = thumbColor);
    canvas.drawCircle(
      thumb,
      thumbRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.drawCircle(
      thumb,
      thumbRadius + 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x66000000),
    );
  }

  @override
  bool shouldRepaint(covariant _ShadeSliderPainter oldDelegate) =>
      baseColor != oldDelegate.baseColor ||
      thumbColor != oldDelegate.thumbColor ||
      depth != oldDelegate.depth ||
      borderColor != oldDelegate.borderColor;
}
