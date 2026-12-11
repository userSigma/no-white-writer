import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/settings_menu.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('书架删除菜单采用危险态，并保留二次确认', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('危险态验收'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('book-cover-${summary.id}')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    final item = find.byWidgetPredicate(
      (widget) => widget is AppMenuItem && widget.label == '删除',
    );
    expect(tester.widget<AppMenuItem>(item).destructive, isTrue);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsOneWidget);
    expect(h.app.library.books.any((book) => book.id == summary.id), isTrue);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets('书架键盘菜单入口立即显示键盘焦点', (tester) async {
    final h = await widgetHarness(tester);
    await tester.runAsync(() => h.app.library.createBook('键盘入口验收'));
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    final item = find.byWidgetPredicate(
      (widget) => widget is AppMenuItem && widget.label == '打开',
    );
    expect(tester.widget<AppMenuItem>(item).keyboardFocused, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets(
    '900px shelf keeps its summary and search beside reachable actions',
    (tester) async {
      final h = await widgetHarness(tester, width: 900, height: 600);
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => h.app.library.createBook('作品 $i'));
      }
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      final summary = find.textContaining('共 12 部作品');
      expect(summary, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(summary).didExceedMaxLines,
        isFalse,
        reason: '窄窗书架统计完整显示',
      );
      final title = find.text('全部作品');
      expect(title, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );

      final search = tester.getRect(find.byKey(const ValueKey('shelf-search')));
      final recent = tester.getRect(find.byKey(const ValueKey('shelf-sort')));
      final settings = tester.getRect(find.byType(SettingsMenuButton));
      final createFinder = find.byKey(const ValueKey('shelf-create'));
      final create = tester.getRect(createFinder);
      expect(tester.widget(createFinder), isA<FilledButton>());
      expect(
        find.descendant(of: createFinder, matching: find.text('新建作品')),
        findsOneWidget,
      );
      expect(search.height, closeTo(recent.height, 1));
      expect(search.right, lessThanOrEqualTo(recent.left));
      expect(recent.right, lessThanOrEqualTo(settings.left));
      expect(settings.right, lessThanOrEqualTo(create.left));
      expect(create.right, lessThanOrEqualTo(900));
      await finishWidget(tester, h);
    },
  );

  testWidgets(
    'book card separates count and word statistics without clipping',
    (tester) async {
      final h = await widgetHarness(tester);
      final summary = (await tester.runAsync(
        () => h.app.library.createBook('短统计作品'),
      ))!;
      final stats = h.app.library.statsLine(summary).split(' · ');
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      final countLine = find.text('${stats[0]} · ${stats[1]}');
      final wordLine = find.text(stats[2]);
      expect(countLine, findsOneWidget);
      expect(wordLine, findsOneWidget);
      for (final line in [countLine, wordLine]) {
        final text = tester.widget<Text>(line);
        expect(text.maxLines, 1);
        expect(text.overflow, isNot(TextOverflow.ellipsis));
        expect(
          tester.renderObject<RenderParagraph>(line).didExceedMaxLines,
          isFalse,
        );
      }
      await finishWidget(tester, h);
    },
  );

  testWidgets('custom-theme book cover uses the derived card surface', (
    tester,
  ) async {
    final h = await widgetHarness(tester);
    final theme = h.app.settings.addCustomTheme(
      background: 0xFFAAAAAA,
      accent: 0xFF8C3A2B,
      name: '灰纸测试',
    )!;
    h.app.settings.setThemeMode('custom:${theme.id}');
    await tester.runAsync(() => h.app.library.createBook('第一本作品'));
    final second = (await tester.runAsync(
      () => h.app.library.createBook('第二本作品'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    final cover = find.byKey(ValueKey('book-cover-${second.id}'));
    final fill =
        (tester.widget<Container>(cover).decoration! as BoxDecoration).color;
    final context = tester.element(cover);
    final baseSurface = cardSurfaceColor(context);
    final selectedSurface = Color.lerp(baseSurface, accentColor(context), 0.06);
    expect(fill, anyOf(baseSurface, selectedSurface));
    await finishWidget(tester, h);
  });

  testWidgets('disableAnimations removes shelf tile and menu motion', (
    tester,
  ) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('动态测试作品'),
    ))!;
    await tester.pumpWidget(
      FluentApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: shelfPage(app: h.app),
      ),
    );
    await tester.pumpAndSettle();

    final cover = find.byKey(ValueKey('book-cover-${summary.id}'));
    final animatedContainer = find
        .ancestor(of: cover, matching: find.byType(AnimatedContainer))
        .first;
    expect(
      tester.widget<AnimatedContainer>(animatedContainer).duration,
      Duration.zero,
    );
    final menu = find.byKey(ValueKey('book-menu-${summary.id}'));
    final menuMotion = find
        .ancestor(of: menu, matching: find.byType(AnimatedOpacity))
        .first;
    expect(
      tester.widget<AnimatedOpacity>(menuMotion).duration,
      Duration.zero,
      reason: '禁用动画时菜单淡入淡出时长为零',
    );
    await finishWidget(tester, h);
  });

  testWidgets('long book title exposes its full title in a tooltip', (
    tester,
  ) async {
    final h = await widgetHarness(tester);
    final title = '完整书名需要通过悬停提示查看' * 3;
    final summary = (await tester.runAsync(
      () => h.app.library.createBook(title),
    ))!;
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();

    final titleFinder = find.text(title);
    expect(titleFinder, findsOneWidget);
    final tooltipFinder = find.ancestor(
      of: titleFinder,
      matching: find.byType(Tooltip),
    );
    expect(tooltipFinder, findsOneWidget);
    expect(tester.widget<Tooltip>(tooltipFinder).message, title);
    expect(
      tester.getSize(find.byKey(ValueKey('book-cover-${summary.id}'))),
      const Size(165, 220),
    );
    await finishWidget(tester, h);
  });
}
