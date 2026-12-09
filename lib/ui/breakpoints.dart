import 'package:fluent_ui/fluent_ui.dart';

/// 响应式断点（设计 token）：统一的窗口宽度分档，消除散落硬编码。
///
/// 四档断点参考 Material Design 窗口尺寸类，单位为逻辑像素（dp）：
/// - [compact] < 600：单列布局、浮层导航、触屏优先（手机竖屏）
/// - [medium] 600–839：双列、侧栏可折叠（手机横屏、小平板）
/// - [expanded] 840–1199：侧栏常驻、多列内容（平板横屏、小窗桌面）
/// - [large] ≥ 1200：宽屏布局、多区块并列（桌面主力屏幕）
///
/// 使用时优先调用 `isCompact(context)` 等语义化判断函数，而非直接比较数值。
class Breakpoints {
  const Breakpoints._();

  /// 紧凑断点：< 600，单列布局、触屏优先。
  static const double compact = 600;

  /// 中等断点：600–839，双列、侧栏可折叠。
  static const double medium = 840;

  /// 宽屏断点：≥ 1200，多区块并列。
  static const double large = 1200;

  /// 当前窗口是否处于紧凑档（< 600）。
  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;

  /// 当前窗口是否处于中等档（600–839）。
  static bool isMedium(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= compact && w < medium;
  }

  /// 当前窗口是否处于扩展档（840–1199）。
  static bool isExpanded(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= medium && w < large;
  }

  /// 当前窗口是否处于宽屏档（≥ 1200）。
  static bool isLarge(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= large;

  /// 当前窗口宽度（逻辑像素），供需要精确数值的场景使用。
  static double widthOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width;
}
