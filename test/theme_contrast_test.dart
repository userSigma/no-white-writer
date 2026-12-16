import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

double contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
}

void main() {
  test(
    '0.3.5 color contract for tokens, builtin themes, and spine palette',
    () {
      expect(AppColors.ruanCui, const Color(0xFF006D87));
      expect(AppColors.faCui, const Color(0xFF108B96));
      expect(AppColors.faCuiOnDark, const Color(0xFF3DB0BA));

      expect(AppColors.saveClean, AppColors.faCui);
      expect(AppColors.saveDirty, const Color(0xFFC6923A));
      expect(AppColors.danger, const Color(0xFFC03F32));
      expect(AppColors.dangerPressed, const Color(0xFFA33226));
      expect(AppColors.saveFailed, AppColors.danger);

      const light = AppThemeData.light;
      expect(light.troughSurface, const Color(0xFFF2F0EA));
      expect(light.tabBarSurface, const Color(0xFFF2F0EA));
      expect(light.background, const Color(0xFFFAF9F5));
      expect(light.cardSurface, const Color(0xFFFFFFFF));
      expect(light.menuSurface, const Color(0xFFFFFFFF));
      expect(light.hairline, const Color(0xFFE4E1DA));
      expect(light.bodyText, const Color(0xFF262522));
      expect(light.mutedText, const Color(0xFF6E6A63));
      expect(light.hintText, const Color(0xFFA39E95));
      expect(light.accentSoft, AppColors.faCui.withValues(alpha: 0.55));
      expect(light.accentSoft, isNot(AppColors.saveClean));
      expect(
        contrastRatio(light.hintText, light.background),
        inInclusiveRange(2.4, 3.6),
      );

      const dark = AppThemeData.dark;
      expect(dark.troughSurface, const Color(0xFF181515));
      expect(dark.tabBarSurface, const Color(0xFF181515));
      expect(dark.background, const Color(0xFF292A2F));
      expect(dark.cardSurface, const Color(0xFF33353C));
      expect(dark.menuSurface, const Color(0xFF33353C));
      expect(dark.hairline, const Color(0xFF3F414A));
      expect(dark.bodyText, const Color(0xFFECE8E1));
      expect(dark.mutedText, const Color(0xFF9E9D99));
      expect(dark.hintText, const Color(0xFF6B6C72));
      expect(dark.accentSoft, AppColors.faCui.withValues(alpha: 0.55));
      expect(
        dark.cardSurface.computeLuminance(),
        greaterThan(dark.background.computeLuminance()),
      );
      expect(
        dark.background.computeLuminance(),
        greaterThan(dark.troughSurface.computeLuminance()),
      );

      expect(AppColors.spinePalette, const <Color>[
        Color(0xFF003460),
        Color(0xFF006D87),
        Color(0xFF108B96),
        Color(0xFF2A6E3F),
        Color(0xFF698E6A),
        Color(0xFF4EA865),
      ]);
    },
  );

  test(
    'readable emphasis keeps brand hue and selection fill remains legible',
    () {
      expect(AppThemeData.light.accentText, AppColors.ruanCui);
      const dark = AppThemeData.dark;
      expect(dark.accent, AppColors.faCui);
      expect(dark.accentText, AppColors.faCuiOnDark);
      expect(dark.accentText, isNot(AppColors.paper));
      expect(
        contrastRatio(dark.accentText, dark.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(dark.accentText, dark.menuSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(dark.accentText, dark.activeSurface),
        greaterThanOrEqualTo(4.5),
      );
      for (final theme in [AppThemeData.light, AppThemeData.dark]) {
        expect(
          contrastRatio(theme.bodyText, theme.selectionColor),
          greaterThanOrEqualTo(4.5),
        );
        expect(theme.selectionColor, isNot(theme.background));
      }
    },
  );

  test('内置强调按钮各可用状态保持可读对比度', () {
    for (final brightness in Brightness.values) {
      final appTheme = AppThemeData.builtinFor(brightness);
      final theme = buildFluentTheme(appTheme);
      for (final states in <Set<WidgetState>>[
        {},
        {WidgetState.hovered},
        {WidgetState.pressed},
        {WidgetState.focused},
      ]) {
        final background = Color.alphaBlend(
          FilledButton.backgroundColor(theme, states),
          appTheme.background,
        );
        final foreground = Color.alphaBlend(
          FilledButton.foregroundColor(theme, states),
          background,
        );
        expect(
          contrastRatio(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness $states',
        );
      }
    }
  });

  test('Fluent control resources inherit readable derived text colors', () {
    for (final background in <Color>[
      const Color(0xFF222222),
      const Color(0xFFAAAAAA),
    ]) {
      final model = AppThemeData(
        id: 'custom:controls',
        name: '控件',
        background: background,
        accent: const Color(0xFFFFFF00),
      );
      final theme = buildFluentTheme(model);
      expect(theme.resources.textFillColorPrimary, model.bodyText);
      expect(theme.resources.textFillColorSecondary, model.mutedText);
      expect(
        theme.resources.textOnAccentFillColorPrimary,
        model.accentForeground,
      );
      expect(
        theme.resources.textOnAccentFillColorSecondary,
        model.accentForeground,
      );
    }
  });

  test('dark menu is opaque and distinct from black content', () {
    final theme = buildFluentTheme(AppThemeData.dark);
    expect(theme.menuColor, isNot(AppColors.ink));
    expect(theme.menuColor, isNot(AppColors.ziInk));
    expect(theme.menuColor.a, 1);
    expect(theme.menuColor, theme.acrylicBackgroundColor);
    expect(theme.menuColor, theme.acrylicFallbackColor);
  });

  test('custom gray and extreme accents remain legible across UI surfaces', () {
    const accents = <Color>[
      AppColors.ruanCui,
      AppColors.faCui,
      Color(0xFF000000),
      Color(0xFFFFFFFF),
      Color(0xFFFFFF00),
      Color(0xFF0000FF),
      Color(0xFF777777),
    ];
    for (var gray = 0; gray <= 255; gray += 17) {
      for (final accent in accents) {
        final theme = AppThemeData(
          id: 'custom:matrix-$gray-${accent.toARGB32()}',
          name: '矩阵',
          background: Color.fromARGB(255, gray, gray, gray),
          accent: accent,
        );
        final reason = 'gray=$gray accent=${accent.toARGB32()}';
        for (final surface in <Color>[
          theme.background,
          theme.menuSurface,
          theme.cardSurface,
          theme.hoverSurface,
          theme.troughSurface,
          theme.tabBarSurface,
          theme.tabHoverSurface,
        ]) {
          expect(
            contrastRatio(theme.bodyText, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$reason body',
          );
          expect(
            contrastRatio(theme.mutedText, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$reason muted',
          );
        }
        for (final surface in <Color>[
          theme.background,
          theme.menuSurface,
          theme.activeSurface,
        ]) {
          expect(
            contrastRatio(theme.accentText, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$reason emphasis',
          );
        }
        for (final surface in <Color>[
          theme.menuSurface,
          theme.hoverSurface,
          theme.activeSurface,
        ]) {
          expect(
            contrastRatio(
              theme.readableMenuText(const Color(0xFFC42B1C)),
              surface,
            ),
            greaterThanOrEqualTo(4.5),
            reason: '$reason destructive',
          );
        }
        expect(
          contrastRatio(theme.bodyText, theme.selectionColor),
          greaterThanOrEqualTo(4.5),
          reason: '$reason selection',
        );
        expect(
          contrastRatio(theme.accentForeground, accent),
          greaterThanOrEqualTo(4.5),
          reason: '$reason button',
        );
      }
    }
  });
}
