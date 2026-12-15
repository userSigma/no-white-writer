import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../core/platform/platform_services.dart';
import 'theme/tokens.dart';

const double kPageFrameInset = 6.0;
const double kPageFrameRadius = 8.0;

/// 为应用各主页面提供与标题栏底槽连通的 1px 细圆角发丝线外框。
///
/// 非全屏状态下顶部与 `WindowTitleBar`（及激活页签）底边衔接；
/// 全屏隐藏标题栏时自动切换为四边闭合的圆角发丝线外框。
class AppPageFrame extends StatelessWidget {
  const AppPageFrame({
    super.key,
    required this.platform,
    required this.child,
    this.connectTopLeft = false,
    this.leftInset = kPageFrameInset,
    this.rightInset = kPageFrameInset,
    this.bottomInset = kPageFrameInset,
  });

  final PlatformServices platform;
  final Widget child;
  final bool connectTopLeft;
  final double leftInset;
  final double rightInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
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
        final double topLeftRadius = fullScreen
            ? kPageFrameRadius
            : (connectTopLeft ? 0.0 : kPageFrameRadius);
        const double topRightRadius = kPageFrameRadius;
        const double bottomRadius = kPageFrameRadius;
        final BorderRadius borderRadius = BorderRadius.only(
          topLeft: Radius.circular(topLeftRadius),
          topRight: const Radius.circular(topRightRadius),
          bottomLeft: const Radius.circular(bottomRadius),
          bottomRight: const Radius.circular(bottomRadius),
        );

        return Padding(
          padding: padding,
          child: CustomPaint(
            foregroundPainter: _AppPageFrameBorderPainter(
              color: hairlineColor(context),
              topLeftRadius: topLeftRadius,
              topRightRadius: topRightRadius,
              bottomRadius: bottomRadius,
              fullScreen: fullScreen,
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
  const _AppPageFrameBorderPainter({
    required this.color,
    required this.topLeftRadius,
    required this.topRightRadius,
    required this.bottomRadius,
    required this.fullScreen,
  });

  final Color color;
  final double topLeftRadius;
  final double topRightRadius;
  final double bottomRadius;
  final bool fullScreen;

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

    if (fullScreen) {
      final double r = math.max(0, bottomRadius - half);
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
      return;
    }

    final double left = half;
    final double right = size.width - half;
    final double bottom = size.height - half;
    final double br = math.max(0, bottomRadius - half);
    final double tr = math.max(0, topRightRadius - half);
    final double tl = topLeftRadius > 0 ? math.max(0, topLeftRadius - half) : 0;

    final Path path = Path();
    if (topLeftRadius > 0) {
      path
        ..moveTo(topLeftRadius, -half)
        ..arcToPoint(
          Offset(left, tl - half),
          radius: Radius.circular(tl),
          clockwise: false,
        );
    } else {
      path.moveTo(left, 0);
    }

    path
      ..lineTo(left, bottom - br)
      ..arcToPoint(
        Offset(bottomRadius, bottom),
        radius: Radius.circular(br),
        clockwise: false,
      )
      ..lineTo(size.width - bottomRadius, bottom)
      ..arcToPoint(
        Offset(right, bottom - br),
        radius: Radius.circular(br),
        clockwise: false,
      )
      ..lineTo(right, tr - half)
      ..arcToPoint(
        Offset(size.width - topRightRadius, -half),
        radius: Radius.circular(tr),
        clockwise: false,
      );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_AppPageFrameBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.topLeftRadius != topLeftRadius ||
      oldDelegate.topRightRadius != topRightRadius ||
      oldDelegate.bottomRadius != bottomRadius ||
      oldDelegate.fullScreen != fullScreen;
}
