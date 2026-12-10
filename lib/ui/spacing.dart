import 'package:fluent_ui/fluent_ui.dart';

/// 间距刻度（设计 token）：以 4 为基准的留白系统，让版面节奏一致。
///
/// 仅覆盖「布局留白 / 间隔」，不含被测试精确断言的结构尺寸
/// （如设置弹窗 800×430、分类栏 144、卡片圆角 6 等）——那些是契约尺寸，
/// 不应被 scale 吞掉。新代码的常规间距优先取用这里的常量。
class Spacing {
  const Spacing._();

  /// 4 —— 紧凑间隔（图标与文字、行内小间距）。
  static const double xs = 4;

  /// 8 —— 最常用的基础间隔（控件之间、列表项内）。
  static const double sm = 8;

  /// 12 —— 分组内元素间距。
  static const double md = 12;

  /// 16 —— 分组之间、面板内边距。
  static const double lg = 16;

  /// 24 —— 区块之间的大留白。
  static const double xl = 24;

  /// 32 —— 页面级分区留白。
  static const double xxl = 32;
}

/// 竖直间隔快捷构造。
SizedBox gapV(double size) => SizedBox(height: size);

/// 水平间隔快捷构造。
SizedBox gapH(double size) => SizedBox(width: size);
