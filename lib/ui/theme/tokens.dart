import 'package:fluent_ui/fluent_ui.dart';

import 'app_theme.dart';
import 'live_theme_scope.dart';

export 'app_theme.dart' show AppThemeData, buildFluentTheme;

/// 0.3.5 视觉刷新色彩令牌（苍翠品牌色 + 三层素纸/螺青表面 + 6 色中国传统色书脊）。
class AppColors {
  const AppColors._();

  // 对比度计算极端锚点
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pureBlack = Color(0xFF000000);

  // 品牌主色：软翠 / 法翠
  static const Color ruanCui = Color(0xFF006D87);
  static const Color faCui = Color(0xFF108B96);
  static const Color faCuiOnDark = Color(0xFF3DB0BA);

  // 浅色三层表面（底槽 < 素纸 < 浮起）
  static const Color lightTrough = Color(0xFFF2F0EA);
  static const Color paper = Color(0xFFFAF9F5);
  static const Color lightElevated = Color(0xFFFFFFFF);
  static const Color hairlineOnPaper = Color(0xFFE4E1DA);
  static const Color textOnPaper = Color(0xFF262522);
  static const Color mutedOnPaper = Color(0xFF6E6A63);
  static const Color hintOnPaper = Color(0xFFA39E95);

  // 深色三层表面（缁色底槽 < 螺青主画布 < 浮起）
  static const Color ziInk = Color(0xFF181515);
  static const Color ink = Color(0xFF292A2F);
  static const Color darkElevated = Color(0xFF33353C);
  static const Color hairlineOnInk = Color(0xFF3F414A);
  static const Color textOnInk = Color(0xFFECE8E1);
  static const Color mutedOnInk = Color(0xFF9E9D99);
  static const Color hintOnInk = Color(0xFF6B6C72);

  // 语义状态色
  /// 保存完成（法翠绿点）。
  static const Color saveClean = faCui;

  /// 未保存 / 脏状态（琥珀黄点）。
  static const Color saveDirty = Color(0xFFC6923A);

  /// 危险 / 破坏性操作前景色。
  static const Color danger = Color(0xFFC03F32);

  /// 危险按钮按下态。
  static const Color dangerPressed = Color(0xFFA33226);

  /// 保存失败（红点）。
  static const Color saveFailed = danger;

  /// 窗口关闭按钮悬停态（危险红）。
  static const Color windowDangerHover = danger;

  /// 窗口关闭按钮按下态（深危险红）。
  static const Color windowDangerPressed = dangerPressed;

  /// 6 色中国传统色书脊色板：墨青、软翠、法翠、松绿、竹青、豆绿。
  static const List<Color> spinePalette = <Color>[
    Color(0xFF003460),
    Color(0xFF006D87),
    Color(0xFF108B96),
    Color(0xFF2A6E3F),
    Color(0xFF698E6A),
    Color(0xFF4EA865),
  ];
}

/// 当前生效的主题：优先实时 scope（对 overlay 路由也可见、不被冻结），
/// 未注入时按 FluentTheme 明暗回退到内置主题（静态提示页等场景）。
AppThemeData appThemeOf(BuildContext context) =>
    LiveFluentThemeScope.appThemeOf(context);

/// 最底层底槽表面（侧栏底槽、标签顶栏底槽、书架控件槽）。
Color troughSurfaceColor(BuildContext context) =>
    appThemeOf(context).troughSurface;

/// 浏览器式标签顶栏底槽表面（别名，等价于 [troughSurfaceColor]）。
Color tabBarSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabBarSurface;

/// 内容主画布底色（素纸 / 螺青，或自定义背景色）。
Color paperOrInk(BuildContext context) => appThemeOf(context).background;

/// 浮起卡片实体表面。
Color cardSurfaceColor(BuildContext context) => appThemeOf(context).cardSurface;

/// 不透明菜单和亚克力回退表面。
Color menuSurfaceColor(BuildContext context) => appThemeOf(context).menuSurface;

/// 正文色。
Color bodyTextColor(BuildContext context) => appThemeOf(context).bodyText;

/// 弱化文字色。
Color mutedTextColor(BuildContext context) => appThemeOf(context).mutedText;

/// 占位提示文字色。
Color hintTextColor(BuildContext context) => appThemeOf(context).hintText;

/// 发丝线色。
Color hairlineColor(BuildContext context) => appThemeOf(context).hairline;

/// 强调色（品牌填充、光标等）。
Color accentColor(BuildContext context) => appThemeOf(context).accent;

/// 强调色的柔化变体（保存中状态点等）。
Color accentSoftColor(BuildContext context) => appThemeOf(context).accentSoft;

/// 对背景及激活表面可读的强调文字。
Color accentTextColor(BuildContext context) => appThemeOf(context).accentText;

/// 对菜单和交互底色可读的危险文字色。
Color dangerColor(BuildContext context) =>
    appThemeOf(context).readableMenuText(AppColors.danger);

/// 正文色可读的实体选区填充。
Color selectionFillColor(BuildContext context) =>
    appThemeOf(context).selectionColor;

/// 鼠标悬停表面。
Color hoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).hoverSurface;

/// 非激活标签悬停表面。
Color tabHoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabHoverSurface;

/// 当前激活表面。
Color activeSurfaceColor(BuildContext context) =>
    appThemeOf(context).activeSurface;

/// 书脊渐变：从 6 色传统色板按封面种子取色，派生同色相微弱垂直渐变。
LinearGradient spineGradient(int seed) {
  final Color base =
      AppColors.spinePalette[seed.abs() % AppColors.spinePalette.length];
  final HSLColor hsl = HSLColor.fromColor(base);
  final Color top = hsl
      .withLightness((hsl.lightness + 0.04).clamp(0.0, 1.0))
      .toColor();
  final Color bottom = hsl
      .withLightness((hsl.lightness - 0.05).clamp(0.0, 1.0))
      .toColor();
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[top, bottom],
  );
}
