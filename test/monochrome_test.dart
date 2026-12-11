import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

void main() {
  test('素纸/螺青三层表面底色及既有 Fluent 配置保持，品牌色统一苍翠', () {
    expect(AppColors.paper, const Color(0xFFFAF9F5));
    expect(AppColors.ink, const Color(0xFF292A2F));
    expect(AppColors.textOnPaper, const Color(0xFF262522));
    expect(AppColors.textOnInk, const Color(0xFFECE8E1));
    expect(AppColors.ruanCui, const Color(0xFF006D87));
    expect(AppColors.faCui, const Color(0xFF108B96));
    expect(AppColors.faCuiOnDark, const Color(0xFF3DB0BA));
    expect(AppColors.hairlineOnPaper, const Color(0xFFE4E1DA));
    expect(AppColors.hairlineOnInk, const Color(0xFF3F414A));
    expect(AppColors.mutedOnPaper, const Color(0xFF6E6A63));
    expect(AppColors.mutedOnInk, const Color(0xFF9E9D99));
    for (final b in Brightness.values) {
      final appTheme = AppThemeData.builtinFor(b);
      final t = buildFluentTheme(appTheme);
      final bg = b == Brightness.light ? AppColors.paper : AppColors.ink;
      final original = FluentThemeData(
        brightness: b,
        scaffoldBackgroundColor: bg,
        accentColor: AccentColor.swatch(const {
          'darkest': Color(0xFF003240),
          'darker': Color(0xFF004354),
          'dark': Color(0xFF00576C),
          'normal': Color(0xFF006D87),
          'light': Color(0xFF006D87),
          'lighter': Color(0xFF006D87),
          'lightest': Color(0xFF108B96),
        }),
      );
      expect(t.scaffoldBackgroundColor, bg);
      // 菜单的三种表面保持同色不透明，但与内容背景分层。
      final menuSurface = b == Brightness.light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF33353C);
      expect(t.menuColor, menuSurface);
      expect(t.acrylicBackgroundColor, menuSurface);
      expect(t.acrylicFallbackColor, menuSurface);
      expect(t.menuColor, isNot(bg));
      expect(t.accentColor.normal, original.accentColor.normal);
      expect(t.resources.textFillColorPrimary, appTheme.bodyText);
      expect(t.resources.textFillColorSecondary, appTheme.mutedText);
      expect(
        t.resources.systemFillColorCritical,
        original.resources.systemFillColorCritical,
      );
      expect(t.selectionColor, original.selectionColor);
      expect(t.buttonTheme, original.buttonTheme);
    }
    expect(AppColors.spinePalette, const [
      Color(0xFF003460),
      Color(0xFF006D87),
      Color(0xFF108B96),
      Color(0xFF2A6E3F),
      Color(0xFF698E6A),
      Color(0xFF4EA865),
    ]);
    final expectedBase =
        AppColors.spinePalette[17 % AppColors.spinePalette.length];
    final expectedHsl = HSLColor.fromColor(expectedBase);
    expect(spineGradient(17).colors, [
      expectedHsl
          .withLightness((expectedHsl.lightness + 0.04).clamp(0.0, 1.0))
          .toColor(),
      expectedHsl
          .withLightness((expectedHsl.lightness - 0.05).clamp(0.0, 1.0))
          .toColor(),
    ]);
  });

  for (final b in Brightness.values) {
    testWidgets('设置浮窗使用苍翠强调色与 Fluent 通知，内容底色遵循三层表面：$b', (tester) async {
      final h = await widgetHarness(tester);
      h.app.settings.setThemeMode(b == Brightness.light ? 'light' : 'dark');
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await finishIo(tester);
      await tester.tap(find.byKey(const ValueKey('settings-button')));
      await finishIo(
        tester,
        until: () =>
            find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
      );
      final bg = b == Brightness.light ? AppColors.paper : AppColors.ink;
      final context = tester.element(
        find.byKey(const ValueKey('settings-menu')),
      );
      expect(FluentTheme.of(context).scaffoldBackgroundColor, bg);
      expect(paperOrInk(context), bg);
      // 关于独立分类展示；返回外观后验证主题弹层。
      await tester.tap(find.byKey(const ValueKey('settings-category-about')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-app-version')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('settings-category-appearance')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-card-system')), findsOneWidget);
      expect(find.byKey(const ValueKey('theme-card-light')), findsOneWidget);
      expect(find.byKey(const ValueKey('theme-card-dark')), findsOneWidget);
      expect(find.text('浅色'), findsOneWidget);
      expect(find.text('深色'), findsOneWidget);
      final targetMode = b == Brightness.light ? 'dark' : 'light';
      await tester.tap(find.byKey(ValueKey('theme-card-$targetMode')));
      await finishIo(tester);
      expect(h.app.settings.themeMode, targetMode);
      await tester.tap(
        find.byKey(
          ValueKey('theme-card-${b == Brightness.light ? 'light' : 'dark'}'),
        ),
      );
      await finishIo(tester);
      final headings = tester
          .widgetList<Text>(find.byType(Text))
          .where(
            (t) => t.style?.color == AppThemeData.builtinFor(b).accentText,
          );
      expect(headings, isNotEmpty, reason: '激活分类使用对应明暗主题的可读强调文字色');
      await tester.tap(find.byKey(const ValueKey('settings-category-files')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-open-data-path')));
      await finishIo(
        tester,
        until: () => find.text('目录已打开').evaluate().isNotEmpty,
      );
      expect(find.text('目录已打开'), findsOneWidget);
      expect(
        find.byType(InfoBar),
        findsOneWidget,
        reason: '沿用 0.2 的 Fluent 通知样式，不继续使用强制黑白浮层',
      );
      await finishWidget(tester, h);
    });
  }
  for (final b in Brightness.values) {
    testWidgets('真实书架与编辑器恢复传统色书脊、苍翠光标与保存状态：$b', (tester) async {
      final h = await widgetHarness(tester);
      final summary = (await tester.runAsync(
        () => h.app.library.createBook('样式回归'),
      ))!;
      h.app.settings.setThemeMode(b == Brightness.light ? 'light' : 'dark');
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await finishIo(tester);
      final gradients = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.gradient)
          .whereType<LinearGradient>();
      expect(
        gradients.any(
          (g) =>
              g.colors.first == spineGradient(summary.coverSeed).colors.first &&
              g.colors.last == spineGradient(summary.coverSeed).colors.last,
        ),
        isTrue,
      );
      await tester.tap(find.text('样式回归').first);
      await finishIo(tester, until: () => editorReady(tester));
      expect(find.byType(EditorPage), findsOneWidget);
      final pageContext = tester.element(find.byType(EditorPage));
      expect(
        paperOrInk(pageContext),
        b == Brightness.light ? AppColors.paper : AppColors.ink,
      );
      final body = tester.widget<TextField>(
        find.byKey(const ValueKey('chapter-body')),
      );
      expect(body.cursorColor, AppColors.faCui);
      expect(body.cursorWidth, 1.6);
      expect(
        tester
            .widgetList<Container>(find.byType(Container))
            .any(
              (c) =>
                  c.decoration is BoxDecoration &&
                  (c.decoration as BoxDecoration).color == AppColors.saveClean,
            ),
        isTrue,
        reason: '已保存状态使用法翠绿小圆点',
      );
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('卡片右键在指针旁打开菜单，编辑 stable ID 不进入正文', (tester) async {
    final h = await widgetHarness(tester);
    final first = (await tester.runAsync(
      () => h.app.library.createBook('A作品'),
    ))!;
    await tester.runAsync(() => h.app.library.createBook('Z作品'));
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final position = tester.getCenter(find.text('A作品').first);
    await tester.tapAt(position, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('编辑信息'), findsOneWidget);
    final rect = tester.getRect(find.text('编辑信息'));
    expect((rect.topLeft - position).distance, lessThan(240));
    await tester.tap(find.text('编辑信息'));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('book-title-input')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const ValueKey('book-title-input')), findsOneWidget);
    expect(find.byType(EditorPage), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('book-title-input')),
      'B新名称',
    );
    await tester.enterText(
      find.byKey(const ValueKey('book-notes-input')),
      '只改此书',
    );
    await tester.tap(find.text('保存'));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('book-title-input')).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    final saved = await tester.runAsync(
      () => h.app.library.openBook(
        h.app.library.books.firstWhere((b) => b.id == first.id),
      ),
    );
    expect(saved!.title, 'B新名称');
    expect(saved.notes, '只改此书');
    expect(h.app.library.books.any((b) => b.title == 'Z作品'), isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
