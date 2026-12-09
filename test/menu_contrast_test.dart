import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return (math.max(first, second) + .05) / (math.min(first, second) + .05);
}

void main() {
  testWidgets('自定义中灰主题的删除菜单在所有交互底色上保持可读', (tester) async {
    final h = await widgetHarness(tester);
    final theme = h.app.settings.addCustomTheme(
      background: 0xFFAAAAAA,
      accent: 0xFF8C3A2B,
      name: '菜单对比度',
    )!;
    h.app.settings.setThemeMode('custom:${theme.id}');
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: Center(
          child: SizedBox(
            width: 240,
            child: AppMenuSurface(
              child: AppMenuItem(
                label: '删除',
                destructive: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final buttonFinder = find.ancestor(
      of: find.text('删除'),
      matching: find.byType(Button),
    );
    final button = tester.widget<Button>(buttonFinder);
    final fg = button.style!.foregroundColor!.resolve({});
    final derived = appThemeOf(tester.element(buttonFinder));
    for (final background in [
      derived.menuSurface,
      derived.hoverSurface,
      derived.activeSurface,
    ]) {
      expect(contrast(fg!, background), greaterThanOrEqualTo(4.5));
    }
    await finishWidget(tester, h);
  });
}
