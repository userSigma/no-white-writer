import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../core/platform/platform_services.dart';
import 'breakpoints.dart';
import 'theme/tokens.dart';

const double kPageFrameInset = 6.0;
const double kPageFrameRadius = 8.0;

/// 为应用各主页面提供四边闭合的 1px 细圆角发丝线外框。
///
/// 标题栏与展开侧栏共享底槽色且无分隔线，主工作区画布通过四边闭合圆角发丝线与底槽清晰区分；
/// 全屏隐藏标题栏时自动补齐顶部留白。
class AppPageFrame extends StatelessWidget {
  const AppPageFrame({
    super.key,
    required this.platform,
    required this.child,
    this.leftInset = kPageFrameInset,
    this.rightInset = kPageFrameInset,
    this.bottomInset = kPageFrameInset,
  });

  final PlatformServices platform;
  final Widget child;
  final double leftInset;
  final double rightInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    if (Breakpoints.isCompact(context)) {
      return ColoredBox(
        key: const ValueKey('app-page-frame'),
        color: paperOrInk(context),
        child: child,
      );
    }
    return ValueListenableBuilder<DesktopWindowState>(
      valueListenable: platform.windowState,
      builder: (BuildContext context, DesktopWindowState state, _) {
        final bool fullScreen =
            platform.supportsCustomTitleBar && state.fullScreen;
        final EdgeInsets padding = EdgeInsets.fromLTRB(
          leftInset,
          fullScreen ? kPageFrameInset : 0,
          rightInset,
          bottomInset,
        );
        final BorderRadius borderRadius = BorderRadius.circular(
          kPageFrameRadius,
        );

        return Padding(
          padding: padding,
          child: CustomPaint(
            foregroundPainter: _AppPageFrameBorderPainter(
              color: hairlineColor(context),
              radius: kPageFrameRadius,
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: Container(
                key: const ValueKey('app-page-frame'),
                color: paperOrInk(context),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AppPageFrameBorderPainter extends CustomPainter {
  const _AppPageFrameBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2) return;
    const double strokeWidth = 1.0;
    const double half = strokeWidth / 2;
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;

    final double r = math.max(0, radius - half);
    final RRect rrect = RRect.fromLTRBAndCorners(
      half,
      half,
      size.width - half,
      size.height - half,
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomLeft: Radius.circular(r),
      bottomRight: Radius.circular(r),
    );
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_AppPageFrameBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
