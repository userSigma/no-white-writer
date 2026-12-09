import 'package:fluent_ui/fluent_ui.dart';

/// 动画时长刻度（设计 token）：短过渡的节奏集中在这里，避免散落魔数。
/// - [motionFast] 轻量反馈：悬浮高亮、透明度淡入淡出。
/// - [motionBase] 常规过渡：卡片位移、容器换色。
/// - [motionSlow] 结构过渡：侧栏折叠/浮层等较大位移。
const Duration motionFast = Duration(milliseconds: 100);
const Duration motionBase = Duration(milliseconds: 140);
const Duration motionSlow = Duration(milliseconds: 200);

/// 尊重系统“减少动画”：开启时动画立即到位，否则用给定时长。
/// 所有短过渡（悬浮高亮、卡片位移等）共用这一个判定，避免各处重复三元。
Duration reducedMotion(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
