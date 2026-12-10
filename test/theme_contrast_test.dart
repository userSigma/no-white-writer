import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

double contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
}

void main() {
  test('mid-gray custom background derives readable body and muted text', () {
    const theme = AppThemeData(
      id: 'custom:gray',
      name: '灰',
      background: Color(0xFFAAAAAA),
      accent: AppColors.cinnabar,
    );
    expect(
      contrastRatio(theme.bodyText, theme.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(theme.mutedText, theme.background),
      greaterThanOrEqualTo(4.5),
    );
    expect(theme.brightness, Brightness.light);
  });

  test(
    'readable emphasis keeps brand hue rather than replacing it with white',
    () {
      expect(AppThemeData.light.accentText, AppColors.cinnabar);
      final theme = AppThemeData.dark;
      expect(theme.accent, AppColors.cinnabar);
      expect(theme.accentText, isNot(AppColors.paper));
      expect(
        contrastRatio(theme.accentText, theme.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrastRatio(theme.accentText, theme.activeSurface),
        greaterThanOrEqualTo(4.5),
      );
    },
  );

  test('light body text remains legible on derived selection fill', () {
    final theme = AppThemeData.light;
    expect(
      contrastRatio(theme.bodyText, theme.selectionColor),
      greaterThanOrEqualTo(4.5),
    );
    expect(theme.selectionColor, isNot(theme.background));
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
    expect(theme.menuColor.a, 1);
    expect(theme.menuColor, theme.acrylicBackgroundColor);
    expect(theme.menuColor, theme.acrylicFallbackColor);
  });

  test('custom gray and extreme accents remain legible across UI surfaces', () {
    const accents = <Color>[
      AppColors.cinnabar,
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
