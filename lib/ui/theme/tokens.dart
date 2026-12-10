import 'package:fluent_ui/fluent_ui.dart';

import 'app_theme.dart';
import 'live_theme_scope.dart';

export 'app_theme.dart' show AppThemeData, buildFluentTheme;

/// 沿用 0.2 设计 token；内置主题从这里取值，视觉与重构前一致。
class AppColors {
  const AppColors._();

  static const Color paper = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF000000);
  static const Color textOnPaper = Color(0xFF2B2A27);
  static const Color textOnInk = Color(0xFFEDE8DF);
  static const Color cinnabar = Color(0xFF8C3A2B);
  static const Color cinnabarSoft = Color(0xFFB76B5C);
  static const Color hairlineOnPaper = Color(0xFFE3DACB);
  static const Color hairlineOnInk = Color(0xFF2B2D31);
  static const Color mutedOnPaper = Color(0xFF7A7267);
  static const Color mutedOnInk = Color(0xFF9A948A);

  // 语义状态色：跨主题恒定（绿=成功、黄=未保存、红=失败/危险），
  // 是刻意保持的 0.2 视觉契约，不随主题派生/对比度收敛变化。
  // 集中具名后，取代原先散落在 editor_page/window_title_bar 的裸字面量。
  /// 保存完成（绿点）。
  static const Color saveClean = Color(0xFF5C8A57);

  /// 未保存 / 脏状态（黄点）。
  static const Color saveDirty = Color(0xFFC08A2E);

  /// 保存失败（红点）。
  static const Color saveFailed = Color(0xFFC0392B);

  /// 窗口关闭按钮按下态（深危险红）。
  static const Color windowDangerPressed = Color(0xFFC42B1C);

  /// 窗口关闭按钮悬停态（危险红）。
  static const Color windowDangerHover = Color(0xFFE81123);
}

/// 当前生效的主题：优先实时 scope（对 overlay 路由也可见、不被冻结），
/// 未注入时按 FluentTheme 明暗回退到内置主题（静态提示页等场景）。
AppThemeData appThemeOf(BuildContext context) =>
    LiveFluentThemeScope.appThemeOf(context);

/// 内容底色（原 paper/ink 二选一，现为主题背景色）。
Color paperOrInk(BuildContext context) => appThemeOf(context).background;

/// 正文色。
Color bodyTextColor(BuildContext context) => appThemeOf(context).bodyText;

/// 发丝线色。
Color hairlineColor(BuildContext context) => appThemeOf(context).hairline;

/// 弱化文字色。
Color mutedTextColor(BuildContext context) => appThemeOf(context).mutedText;

/// 强调色（品牌填充、光标等）。
Color accentColor(BuildContext context) => appThemeOf(context).accent;

/// 强调色的柔化变体（原 cinnabarSoft 的用法）。
Color accentSoftColor(BuildContext context) => appThemeOf(context).accentSoft;

/// 菜单和亚克力回退表面。
Color menuSurfaceColor(BuildContext context) => appThemeOf(context).menuSurface;

/// 卡片实体表面。
Color cardSurfaceColor(BuildContext context) => appThemeOf(context).cardSurface;

/// 对背景及激活表面可读的强调文字。
Color accentTextColor(BuildContext context) => appThemeOf(context).accentText;

/// 正文色可读的实体选区填充。
Color selectionFillColor(BuildContext context) =>
    appThemeOf(context).selectionColor;

/// 鼠标悬停表面。
Color hoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).hoverSurface;

/// 浏览器式标签顶栏底槽表面。
Color tabBarSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabBarSurface;

/// 非激活标签悬停表面。
Color tabHoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabHoverSurface;

/// 当前激活表面。
Color activeSurfaceColor(BuildContext context) =>
    appThemeOf(context).activeSurface;

/// 书脊渐变：色相由封面种子决定，保证同一本书颜色稳定。
LinearGradient spineGradient(int seed) {
  final double hue = (seed.abs() % 360).toDouble();
  final Color a = HSLColor.fromAHSL(1, hue, 0.34, 0.42).toColor();
  final Color b = HSLColor.fromAHSL(1, (hue + 26) % 360, 0.30, 0.28).toColor();
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[a, b],
  );
}
