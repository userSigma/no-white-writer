import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/models.dart';
import 'app_font.dart';
import 'tokens.dart';

/// 可参数化主题模型：全应用取色的唯一来源。
///
/// 内置两套（[light] / [dark]，0.3.5 苍翠/素纸/螺青三层表面设计），
/// 其余来自用户在 settings.json 里持久化的 [CustomTheme]。
///
/// 文字与表面派生色按实际对比度和背景推导，品牌强调填充与强调文字分离。
class AppThemeData {
  const AppThemeData({
    required this.id,
    required this.name,
    required this.background,
    required this.accent,
    this.builtin = false,
  });

  /// 稳定 id：内置为 `light` / `dark`，自定义为 `custom:<CustomTheme.id>`。
  final String id;
  final String name;
  final Color background;
  final Color accent;
  final bool builtin;

  /// 内置浅色：素纸背景 + 软翠强调。
  static const AppThemeData light = AppThemeData(
    id: 'light',
    name: '浅色',
    background: AppColors.paper,
    accent: AppColors.ruanCui,
    builtin: true,
  );

  /// 内置深色：螺青背景 + 法翠强调。
  static const AppThemeData dark = AppThemeData(
    id: 'dark',
    name: '深色',
    background: AppColors.ink,
    accent: AppColors.faCui,
    builtin: true,
  );

  /// 按明暗取内置主题（无 scope 时的回退路径）。
  static AppThemeData builtinFor(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  /// 从持久化模型构造自定义主题。
  factory AppThemeData.fromCustom(CustomTheme theme) => AppThemeData(
    id: 'custom:${theme.id}',
    name: theme.name,
    background: Color(theme.background),
    accent: Color(theme.accent),
  );

  @override
  bool operator ==(Object other) =>
      other is AppThemeData &&
      other.id == id &&
      other.name == name &&
      other.background == background &&
      other.accent == accent &&
      other.builtin == builtin;

  @override
  int get hashCode => Object.hash(id, name, background, accent, builtin);

  /// 以纯黑/纯白文字中对比更高的一侧决定控件的明暗基底。
  Brightness get brightness =>
      _contrastRatio(AppColors.pureBlack, background) >=
          _contrastRatio(AppColors.pureWhite, background)
      ? Brightness.light
      : Brightness.dark;

  Color _pick(Color onLight, Color onDark) =>
      brightness == Brightness.light ? onLight : onDark;

  Color _surfaceFromBackground(double amount) => _legibleFill(
    background,
    brightness == Brightness.light ? AppColors.pureBlack : AppColors.pureWhite,
    amount,
    _bestForegroundForSurfaces(<Color>[background]),
  );

  /// 最底层底槽表面（侧栏底槽、标签顶栏底槽、书架控件槽）。
  Color get troughSurface => builtin
      ? _pick(AppColors.lightTrough, AppColors.ziInk)
      : _surfaceFromBackground(0.055);

  /// 浏览器式标签顶栏底槽表面；与 [troughSurface] 保持同色。
  Color get tabBarSurface => troughSurface;

  /// 浮起卡片实体表面；内置延续纯白与深青灰，自定义色跟随背景。
  Color get cardSurface => builtin
      ? _pick(AppColors.lightElevated, AppColors.darkElevated)
      : _surfaceFromBackground(0.04);

  /// 不透明菜单 / 亚克力回退表面。
  Color get menuSurface => builtin
      ? _pick(AppColors.lightElevated, AppColors.darkElevated)
      : _surfaceFromBackground(0.04);

  /// 正文色：先保留主题传统色，低对比时改取黑白中对比更高者。
  Color get bodyText => _readableForegroundOnSurfaces(
    _pick(AppColors.textOnPaper, AppColors.textOnInk),
    <Color>[troughSurface, background, menuSurface, cardSurface],
  );

  /// 发丝线：浅基底暖米灰，深基底深青灰。
  Color get hairline =>
      _pick(AppColors.hairlineOnPaper, AppColors.hairlineOnInk);

  /// 弱化文字：内置精确保留设计令牌，自定义主题在全表面以 4.5:1 为底线推导。
  Color get mutedText => builtin
      ? _pick(AppColors.mutedOnPaper, AppColors.mutedOnInk)
      : _readableForegroundOnSurfaces(
          _pick(AppColors.mutedOnPaper, AppColors.mutedOnInk),
          <Color>[
            troughSurface,
            background,
            menuSurface,
            cardSurface,
            hoverSurface,
            tabHoverSurface,
          ],
        );

  /// 占位提示文字色（非正文阅读级别，保持柔和可辨）。
  Color get hintText => builtin
      ? _pick(AppColors.hintOnPaper, AppColors.hintOnInk)
      : Color.lerp(background, bodyText, 0.46)!;

  /// 对背景与交互激活表面均可读的强调文字。
  Color get accentText => builtin
      ? _pick(AppColors.ruanCui, AppColors.faCuiOnDark)
      : _readableForegroundOnSurfaces(accent, <Color>[
          background,
          menuSurface,
          activeSurface,
        ]);

  /// 语义文字（如删除）在菜单的普通、悬停和激活底色上保持可读。
  Color readableMenuText(Color preferred) => _readableForegroundOnSurfaces(
    preferred,
    <Color>[menuSurface, hoverSurface, activeSurface],
  );

  /// 品牌强调填充上的文字色。
  Color get accentForeground => _bestForegroundForSurfaces(<Color>[accent]);

  /// 实体选区底色，与正文色维持普通文字对比。
  Color get selectionColor => builtin
      ? Color.alphaBlend(
          _pick(
            AppColors.faCui.withValues(alpha: 0.18),
            AppColors.ruanCui.withValues(alpha: 0.45),
          ),
          background,
        )
      : _legibleFill(
          background,
          accent,
          brightness == Brightness.light ? 0.18 : 0.62,
          bodyText,
        );

  /// 鼠标悬停表面。
  Color get hoverSurface =>
      _legibleFill(menuSurface, bodyText, 0.055, bodyText);

  /// 非激活标签悬停表面。
  Color get tabHoverSurface =>
      _legibleFill(tabBarSurface, bodyText, 0.06, bodyText);

  /// 当前激活表面；强调文字专门同时对它和内容底色保持可读。
  Color get activeSurface => builtin
      ? Color.alphaBlend(
          _pick(
            AppColors.ruanCui.withValues(alpha: 0.10),
            AppColors.faCui.withValues(alpha: 0.16),
          ),
          troughSurface,
        )
      : _legibleFill(menuSurface, accent, 0.14, bodyText);

  /// 强调色的柔化变体（保存中状态点等）。
  Color get accentSoft => builtin
      ? AppColors.faCui.withValues(alpha: 0.55)
      : Color.lerp(accent, background, 0.22)!;
}

Color _readableForegroundOnSurfaces(Color preferred, List<Color> surfaces) {
  bool readable(Color foreground) =>
      surfaces.every((surface) => _contrastRatio(foreground, surface) >= 4.5);
  if (readable(preferred)) return preferred;
  final target = _bestForegroundForSurfaces(surfaces);
  // Preserve the accent / muted hue, adjusting only as far as readability needs.
  for (var step = 1; step <= 100; step++) {
    final candidate = Color.lerp(preferred, target, step / 100)!;
    if (readable(candidate)) return candidate;
  }
  return target;
}

Color _legibleFill(Color base, Color tint, double opacity, Color foreground) {
  // Near middle-gray, a full-strength tint can cross the light/dark contrast
  // boundary. Reduce only the tint, keeping all visible text at least 4.5:1.
  for (var step = 16; step >= 0; step--) {
    final candidate = Color.alphaBlend(
      tint.withValues(alpha: opacity * step / 16),
      base,
    );
    if (_contrastRatio(foreground, candidate) >= 4.5) return candidate;
  }
  return base;
}

Color _bestForegroundForSurfaces(List<Color> surfaces) {
  // 纯黑纯白中用最差表面上对比度更高的一侧。
  double score(Color foreground) => surfaces
      .map((surface) => _contrastRatio(foreground, surface))
      .reduce(math.min);
  return score(AppColors.pureBlack) >= score(AppColors.pureWhite)
      ? AppColors.pureBlack
      : AppColors.pureWhite;
}

double _contrastRatio(Color first, Color second) {
  final double a = first.computeLuminance();
  final double b = second.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// 由主题模型构建 FluentThemeData：明暗、强调色板、脚手架底色。
///
/// 菜单表面三字段始终同色，避免 acrylic 合成透底以及子菜单捕获主题值。
FluentThemeData buildFluentTheme(AppThemeData theme) {
  return FluentThemeData(
    brightness: theme.brightness,
    fontFamily: kSystemUiFontFamily,
    typography: _buildSystemTypography(
      brightness: theme.brightness,
      color: theme.bodyText,
    ),
    accentColor: _accentSwatch(theme.accent, builtin: theme.builtin),
    // 主按钮状态使用与当前强调色对比最高的黑/白文字。
    resources: theme.builtin
        ? (theme.brightness == Brightness.dark
              ? ResourceDictionary.dark(
                  textFillColorPrimary: theme.bodyText,
                  textFillColorSecondary: theme.mutedText,
                  textOnAccentFillColorPrimary: Colors.white,
                  textOnAccentFillColorSecondary: Colors.white,
                )
              : ResourceDictionary.light(
                  textFillColorPrimary: theme.bodyText,
                  textFillColorSecondary: theme.mutedText,
                  textOnAccentFillColorPrimary: Colors.white,
                  textOnAccentFillColorSecondary: Colors.white,
                ))
        : theme.brightness == Brightness.dark
        ? ResourceDictionary.dark(
            textFillColorPrimary: theme.bodyText,
            textFillColorSecondary: theme.mutedText,
            textOnAccentFillColorPrimary: theme.accentForeground,
            textOnAccentFillColorSecondary: theme.accentForeground,
          )
        : ResourceDictionary.light(
            textFillColorPrimary: theme.bodyText,
            textFillColorSecondary: theme.mutedText,
            textOnAccentFillColorPrimary: theme.accentForeground,
            textOnAccentFillColorSecondary: theme.accentForeground,
          ),
    scaffoldBackgroundColor: theme.background,
    menuColor: theme.menuSurface,
    acrylicBackgroundColor: theme.menuSurface,
    acrylicFallbackColor: theme.menuSurface,
  );
}

/// 内置苍翠品牌色板（确保浅色/深色下 FilledButton 各状态与白色文字均 ≥4.5:1 对比度）。
AccentColor _jadeSwatch() => AccentColor.swatch(const <String, Color>{
  'darkest': Color(0xFF003240),
  'darker': Color(0xFF004354),
  'dark': Color(0xFF00576C),
  'normal': AppColors.ruanCui,
  'light': AppColors.ruanCui,
  'lighter': AppColors.ruanCui,
  'lightest': AppColors.faCui,
});

/// 强调色板：内置苍翠用精确常量；自定义色按 HSL 明度推导五档。
AccentColor _accentSwatch(Color accent, {required bool builtin}) {
  if (builtin) return _jadeSwatch();
  final HSLColor hsl = HSLColor.fromColor(accent);
  Color shift(double delta) =>
      hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
  return AccentColor.swatch(<String, Color>{
    'normal': accent,
    'light1': shift(0.12),
    'light2': shift(0.24),
    'dark1': shift(-0.10),
    'dark2': shift(-0.20),
  });
}

Typography _buildSystemTypography({
  required Brightness brightness,
  required Color color,
}) {
  final base = Typography.fromBrightness(brightness: brightness, color: color);
  TextStyle? withSystemFont(TextStyle? style, {FontWeight? fontWeight}) =>
      style?.copyWith(
        fontFamily: kSystemUiFontFamily,
        fontFamilyFallback: kSystemUiFontFallback,
        fontWeight: fontWeight,
      );
  return Typography.raw(
    display: withSystemFont(base.display),
    titleLarge: withSystemFont(base.titleLarge),
    title: withSystemFont(base.title),
    subtitle: withSystemFont(base.subtitle),
    bodyLarge: withSystemFont(base.bodyLarge),
    bodyStrong: withSystemFont(base.bodyStrong),
    body: withSystemFont(base.body),
    caption: withSystemFont(base.caption, fontWeight: FontWeight.normal),
  );
}
