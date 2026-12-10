import 'package:fluent_ui/fluent_ui.dart';

import 'motion.dart';

/// 浮动侧栏过渡的统一时长和曲线。
const Duration sidebarTransitionLength = motionSlow;
const Curve sidebarTransitionCurve = Curves.easeInOutCubic;

/// 系统开启“减少动画”时立即到位，不播放中间帧。
Duration sidebarTransitionDuration(BuildContext context) =>
    reducedMotion(context, sidebarTransitionLength);

/// 用同一个动画值驱动侧栏位移与遮罩透明度，
/// 避免两个独立时钟造成的错位。每次 build 都给出新的 tween，
/// TweenAnimationBuilder 会从当前值 retarget，因此可以随时反向。
class SidebarValueBuilder extends StatelessWidget {
  const SidebarValueBuilder({
    super.key,
    required this.expanded,
    required this.builder,
  });

  final bool expanded;
  final Widget Function(BuildContext context, double value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: expanded ? 1 : 0, end: expanded ? 1 : 0),
    duration: sidebarTransitionDuration(context),
    curve: sidebarTransitionCurve,
    builder: (BuildContext context, double value, Widget? _) =>
        builder(context, value),
  );
}
