import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/format.dart';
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

      final searchButton = tester.getRect(
        find.byKey(const ValueKey('shelf-search-button')),
      );
      final recent = tester.getRect(find.byKey(const ValueKey('shelf-sort')));
      final trash = tester.getRect(find.byKey(const ValueKey('shelf-trash')));
      final settings = tester.getRect(find.byType(SettingsMenuButton));
      final createFinder = find.byKey(const ValueKey('shelf-create'));
      final create = tester.getRect(createFinder);
      expect(tester.widget(createFinder), isA<FilledButton>());
      expect(
        find.descendant(of: createFinder, matching: find.text('新建作品')),
        findsOneWidget,
      );
      expect(searchButton.size, recent.size);
      expect(trash.size, recent.size);
      expect(searchButton.right, lessThanOrEqualTo(recent.left));
      expect(recent.right, lessThanOrEqualTo(trash.left));
      expect(trash.right, lessThanOrEqualTo(settings.left));
      expect(settings.right, lessThanOrEqualTo(create.left));
      expect(create.right, lessThanOrEqualTo(900));
      await finishWidget(tester, h);
    },
  );

  testWidgets(
    'book card renders full stats and relative time in a 2-line footer without clipping',
    (tester) async {
      final h = await widgetHarness(tester);
      final summary = (await tester.runAsync(
        () => h.app.library.createBook('短统计作品'),
      ))!;
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      final statsLine = find.text(h.app.library.statsLine(summary));
      final dateLine = find.text(relativeTime(summary.updatedAt));
      expect(statsLine, findsOneWidget);
      expect(dateLine, findsOneWidget);
      for (final line in [statsLine, dateLine]) {
        final text = tester.widget<Text>(line);
        expect(text.maxLines, 1);
        expect(text.overflow, TextOverflow.ellipsis);
      }
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    },
  );

  testWidgets(
    'custom-theme book cover uses pure derived card surface without pre-selection tint',
    (tester) async {
      final h = await widgetHarness(tester);
      final theme = h.app.settings.addCustomTheme(
        background: 0xFFAAAAAA,
        accent: 0xFF8C3A2B,
        name: '灰纸测试',
      )!;
      h.app.settings.setThemeMode('custom:${theme.id}');
      final first = (await tester.runAsync(
        () => h.app.library.createBook('第一本作品'),
      ))!;
      final second = (await tester.runAsync(
        () => h.app.library.createBook('第二本作品'),
      ))!;
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      for (final book in [first, second]) {
        final cover = find.byKey(ValueKey('book-cover-${book.id}'));
        final fill =
            (tester.widget<Container>(cover).decoration! as BoxDecoration)
                .color;
        expect(fill, cardSurfaceColor(tester.element(cover)));
      }
      await finishWidget(tester, h);
    },
  );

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
    final coverSize = tester.getSize(
      find.byKey(ValueKey('book-cover-${summary.id}')),
    );
    expect(coverSize.width, 176);
    expect(coverSize.height, closeTo(176 * 4 / 3, 0.01));
    await finishWidget(tester, h);
  });
}
