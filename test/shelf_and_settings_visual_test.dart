import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/i18n/i18n.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/breakpoints.dart';
import 'package:no_white_writer/ui/format.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/settings/custom_theme_dialog.dart';
import 'package:no_white_writer/ui/settings/custom_theme_section.dart';
import 'package:no_white_writer/ui/shelf_page.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';
import 'package:no_white_writer/ui/window_title_bar.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void _contained(Rect outer, Rect inner) {
  expect(inner.left, greaterThanOrEqualTo(outer.left));
  expect(inner.top, greaterThanOrEqualTo(outer.top));
  expect(inner.right, lessThanOrEqualTo(outer.right));
  expect(inner.bottom, lessThanOrEqualTo(outer.bottom));
}

void main() {
  testWidgets('1180px居中容器无横贯分割线，工具栏按钮与垃圾桶入口尺寸风格一致且缩放不重叠', (tester) async {
    final h = await widgetHarness(tester, width: 1600);
    await tester.runAsync(() async {
      await h.app.library.createBook('排版测试一');
      await h.app.library.createBook('排版测试二');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('shelf-search-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-search')), findsNothing);
    expect(find.byKey(const ValueKey('shelf-trash')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ShelfPage),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );

    final searchBtn = find.byKey(const ValueKey('shelf-search-button'));
    final trashBtn = find.byKey(const ValueKey('shelf-trash'));
    final create = find.byKey(const ValueKey('shelf-create'));
    final title = find.text('全部作品');
    final summary = find.textContaining('共 2 部作品');
    expect(searchBtn, findsOneWidget);
    expect(trashBtn, findsOneWidget);
    expect(tester.widget(create), isA<FilledButton>());
    expect(
      find.descendant(of: create, matching: find.byIcon(FluentIcons.add)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: create, matching: find.text('新建作品')),
      findsOneWidget,
    );

    final titleRect1600 = tester.getRect(title);
    final createRect1600 = tester.getRect(create);
    final gridRect1600 = tester.getRect(
      find.byKey(const ValueKey('shelf-book-grid')),
    );
    expect(createRect1600.right - titleRect1600.left, lessThanOrEqualTo(1180));
    expect(gridRect1600.width, lessThanOrEqualTo(1180));
    expect(titleRect1600.left, closeTo(1600 - createRect1600.right, 1));
    expect(gridRect1600.left, closeTo(1600 - gridRect1600.right, 1));
    expect(gridRect1600.left, closeTo(titleRect1600.left, 1));

    final initialSearchCenterY = tester.getCenter(searchBtn).dy;
    for (final width in [1600.0, 1280.0, 900.0, 800.0]) {
      tester.view.physicalSize = Size(width, 820);
      await tester.pumpAndSettle();
      final searchRect = tester.getRect(searchBtn);
      expect(searchRect.center.dy, closeTo(initialSearchCenterY, 1));
      expect(searchRect.left, greaterThan(width / 2 - 120));
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.renderObject<RenderParagraph>(summary).didExceedMaxLines,
        isFalse,
      );
      var right = tester.getRect(summary).right;
      for (final key in [
        'shelf-search-button',
        'shelf-sort',
        'shelf-trash',
        'settings-button',
        'shelf-create',
      ]) {
        final action = find.byKey(ValueKey(key));
        final rect = tester.getRect(action);
        expect(rect.left, greaterThan(right));
        expect(rect.center.dy, closeTo(searchRect.center.dy, 1));
        expect(rect.right, lessThanOrEqualTo(width - 31));
        right = rect.right;
      }
      for (final key in [
        'shelf-search-button',
        'shelf-sort',
        'shelf-trash',
        'settings-button',
      ]) {
        final action = find.byKey(ValueKey(key));
        expect(tester.getSize(action), const Size(32, 32));
        final style = tester.widget<IconButton>(action).style!;
        final Color hover = hoverSurfaceColor(tester.element(action));
        final Color idle = style.backgroundColor!.resolve({})!;
        expect(idle.a, 0);
        expect(
          Color.lerp(idle, hover, 0.5)!.toARGB32(),
          hover.withValues(alpha: 0.5).toARGB32(),
          reason: '常态透明底色与悬停色同 RGB 通道，移入移出不产生暗色脉冲',
        );
        expect(
          (style.shape!.resolve({})! as OutlinedBorder).side,
          BorderSide.none,
        );
      }
      await tester.tap(trashBtn);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await finishWidget(tester, h);
  });

  testWidgets('点击搜索按钮图标左移渐变展开为固定尺寸单行搜索框且不溢出', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    final searchBtn = find.byKey(const ValueKey('shelf-search-button'));
    expect(searchBtn, findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-search')), findsNothing);
    expect(find.byKey(const ValueKey('shelf-search-clear')), findsNothing);
    final Rect btnRect = tester.getRect(searchBtn);
    final double initialIconLeft = tester
        .getRect(
          find.descendant(
            of: searchBtn,
            matching: find.byIcon(FluentIcons.search),
          ),
        )
        .left;

    await tester.tap(searchBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final frameFinder = find.byKey(const ValueKey('shelf-search-frame'));
    final animIconFinder = find.byKey(const ValueKey('shelf-search-anim-icon'));
    expect(frameFinder, findsOneWidget);
    expect(animIconFinder, findsOneWidget);
    final Rect midFrameRect = tester.getRect(frameFinder);
    final BoxDecoration midDecor =
        tester.widget<DecoratedBox>(frameFinder).decoration as BoxDecoration;
    expect(midFrameRect.right, closeTo(btnRect.right, 0.5));
    expect(midFrameRect.left, lessThan(btnRect.left));
    expect((midDecor.border! as Border).top.color.a, closeTo(1.0, 0.01));
    final Icon midIcon = tester.widget<Icon>(animIconFinder);
    expect(midIcon.size!, lessThan(16.0));
    expect(midIcon.size!, greaterThan(13.0));
    final double midIconLeft = tester.getRect(animIconFinder).left;
    expect(midIconLeft, lessThan(initialIconLeft));

    await tester.pump(const Duration(milliseconds: 60));
    final Rect laterFrameRect = tester.getRect(frameFinder);
    expect(laterFrameRect.right, closeTo(btnRect.right, 0.5));
    expect(laterFrameRect.left, lessThan(midFrameRect.left));
    expect(tester.getRect(animIconFinder).left, lessThan(midIconLeft));

    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    expect(search, findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-search-button')), findsNothing);
    final Rect expandedRect = tester.getRect(search);
    final Size expandedSize = expandedRect.size;
    expect(expandedSize, Size(210, btnRect.height));
    expect(expandedRect.right, closeTo(btnRect.right, 0.5));

    final box = tester.widget<TextBox>(search);
    expect(box.maxLines, 1);
    final unfocused = box.decoration!.resolve({});
    expect(unfocused.borderRadius, BorderRadius.circular(8));
    expect(unfocused.color, cardSurfaceColor(tester.element(search)));
    expect(
      (unfocused.border! as Border).top.color,
      hairlineColor(tester.element(search)),
    );
    final focused = box.decoration!.resolve({WidgetState.focused});
    expect(
      (focused.border! as Border).top.color,
      accentColor(tester.element(search)),
    );

    await tester.enterText(search, '这是一段非常长非常长不会换行的搜索关键字用于校验固定宽高' * 2);
    await tester.pump();
    expect(tester.getSize(search), expandedSize);
    await finishWidget(tester, h);
  });

  testWidgets('装帧细节、流线两行统计与菜单收进176×234.67书框，且无末尾新建虚线框', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('保留书框尺寸'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final cover = find.byKey(ValueKey('book-cover-${summary.id}'));
    final coverRect = tester.getRect(cover);
    expect(coverRect.size.width, 176);
    expect(coverRect.size.height, closeTo(176 * 4 / 3, 0.01));
    final coverContext = tester.element(cover);
    final decoration =
        tester.widget<Container>(cover).decoration! as BoxDecoration;
    expect(decoration.color, cardSurfaceColor(coverContext));
    expect(
      decoration.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(3),
        bottomLeft: Radius.circular(3),
        topRight: Radius.circular(9),
        bottomRight: Radius.circular(9),
      ),
    );
    final border = decoration.border! as Border;
    expect(border.top.width, 1);
    expect(border.top.color, hairlineColor(coverContext));

    final spine = find.descendant(
      of: cover,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).gradient ==
                spineGradient(summary.coverSeed),
      ),
    );
    expect(spine, findsOneWidget);
    final spineRect = tester.getRect(spine);
    expect(spineRect.width, 9);
    final crease = find.descendant(
      of: cover,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.minWidth == 1 &&
            w.constraints?.maxWidth == 1 &&
            w.color != null,
      ),
    );
    expect(crease, findsWidgets);
    expect(tester.getTopLeft(crease.first).dx, closeTo(spineRect.right, 0.01));

    final titleWidget = tester.widget<Text>(find.text('保留书框尺寸'));
    expect(titleWidget.maxLines, 4);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(titleWidget.style?.fontFamily, kLiteraryFontFamily);
    expect(titleWidget.style?.fontSize, 17);
    expect(titleWidget.style?.height, 1.45);

    final fullStats = find.text(h.app.library.statsLine(summary));
    final date = find.text(relativeTime(summary.updatedAt));
    final menu = find.byKey(ValueKey('book-menu-${summary.id}'));
    for (final child in [fullStats, date, menu]) {
      expect(child, findsOneWidget);
      _contained(coverRect, tester.getRect(child));
    }
    final statsWidget = tester.widget<Text>(fullStats);
    expect(statsWidget.maxLines, 1);
    expect(statsWidget.overflow, TextOverflow.ellipsis);
    expect(statsWidget.style?.fontSize, 11.5);
    expect(statsWidget.style?.color, mutedTextColor(coverContext));
    expect(tester.getTopLeft(fullStats).dy, greaterThan(coverRect.center.dy));
    final dateWidget = tester.widget<Text>(date);
    expect(dateWidget.maxLines, 1);
    expect(dateWidget.overflow, TextOverflow.ellipsis);
    expect(dateWidget.style?.fontSize, 11);
    expect(dateWidget.style?.color, mutedTextColor(coverContext));
    expect(
      tester.getTopLeft(date).dy,
      greaterThan(tester.getBottomLeft(fullStats).dy),
    );
    expect(tester.getSize(menu), const Size(28, 28));
    expect(
      find.descendant(of: cover, matching: find.text('不白写作')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('shelf-new-book-tile')), findsNothing);
    final grid = tester.widget<GridView>(
      find.byKey(const ValueKey('shelf-book-grid')),
    );
    expect(grid.semanticChildCount, 1);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  for (final width in [900.0, 1100.0, 1280.0, 1600.0]) {
    testWidgets('缩小书卡后按176宽与20间距计算列数 ($width)', (tester) async {
      final h = await widgetHarness(tester, width: width, height: 1400);
      final books = (await tester.runAsync(() async {
        return [
          for (var i = 0; i < 10; i++)
            await h.app.library.createBook('列数验收 $i'),
        ];
      }))!;
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();
      final covers =
          [
            for (final book in books)
              tester.getRect(find.byKey(ValueKey('book-cover-${book.id}'))),
          ]..sort((a, b) {
            final row = a.top.compareTo(b.top);
            return row == 0 ? a.left.compareTo(b.left) : row;
          });
      final innerWidth = width - kPageFrameInset * 2;
      final available = (innerWidth < 1180 ? innerWidth : 1180.0) - 64;
      final columns = ((available + 20) / 196).floor().clamp(2, 8);
      for (var i = 0; i < columns; i++) {
        expect(covers[i].size.width, 176);
        expect(covers[i].size.height, closeTo(176 * 4 / 3, 0.01));
        expect(covers[i].top, covers.first.top);
        expect(covers[i].left, covers.first.left + i * 196);
      }
      expect(covers[columns].top - covers.first.bottom, closeTo(26, 0.01));
      expect(covers[columns].left, covers.first.left);
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  for (final textScale in [1.0, 1.25]) {
    testWidgets('长书名在紧凑书框中省略且统计菜单可操作 ($textScale)', (tester) async {
      final h = await widgetHarness(tester, width: 900);
      final title = '很长的书名需要在紧凑封面中保持可读而且不溢出' * 2;
      final summary = (await tester.runAsync(
        () => h.app.library.createBook(title),
      ))!;
      await tester.pumpWidget(
        FluentApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: shelfPage(app: h.app),
        ),
      );
      await tester.pumpAndSettle();
      final cover = tester.getRect(
        find.byKey(ValueKey('book-cover-${summary.id}')),
      );
      expect(cover.size.width, 176);
      expect(cover.size.height, closeTo(176 * 4 / 3, 0.01));
      _contained(cover, tester.getRect(find.text(title)));
      final titleWidget = tester.widget<Text>(find.text(title));
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(titleWidget.style!.fontFamily, kLiteraryFontFamily);
      expect(titleWidget.style!.fontSize, 17);
      expect(titleWidget.style!.height, 1.45);
      final fullStats = find.text(h.app.library.statsLine(summary));
      _contained(cover, tester.getRect(fullStats));
      final statsText = tester.widget<Text>(fullStats);
      expect(statsText.style!.fontSize, 11.5);
      expect(statsText.maxLines, 1);
      expect(statsText.overflow, TextOverflow.ellipsis);
      final menu = find.byKey(ValueKey('book-menu-${summary.id}'));
      _contained(cover, tester.getRect(menu));
      expect(tester.getSize(menu), const Size(28, 28));
      expect(tester.takeException(), isNull);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('编辑信息'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });
  }

  for (final mode in ['dark', 'custom']) {
    testWidgets('书框填充与统计时间对比度 ($mode)', (tester) async {
      final h = await widgetHarness(tester);
      if (mode == 'custom') {
        final theme = h.app.settings.addCustomTheme(
          background: 0xFFAAAAAA,
          accent: 0xFF8C3A2B,
          name: '灰纸测试',
        )!;
        h.app.settings.setThemeMode('custom:${theme.id}');
      } else {
        h.app.settings.setThemeMode('dark');
      }
      final summary = (await tester.runAsync(
        () => h.app.library.createBook('可读统计'),
      ))!;
      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();
      final coverFinder = find.byKey(ValueKey('book-cover-${summary.id}'));
      final cover = tester.widget<Container>(coverFinder);
      final background = (cover.decoration! as BoxDecoration).color!;
      expect(background, cardSurfaceColor(tester.element(coverFinder)));
      if (mode == 'dark') {
        final statsTexts = [
          tester.widget<Text>(find.text(h.app.library.statsLine(summary))),
          tester.widget<Text>(find.text(relativeTime(summary.updatedAt))),
        ];
        for (final stats in statsTexts) {
          final foreground = Color.alphaBlend(stats.style!.color!, background);
          final luminance = [
            foreground.computeLuminance(),
            background.computeLuminance(),
          ]..sort();
          expect(
            (luminance.last + .05) / (luminance.first + .05),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
      await finishWidget(tester, h);
    });
  }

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

  testWidgets('窗口品牌使用已打包的新Logo并保持比例', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.pumpWidget(
      FluentApp(
        home: WindowTitleBar(
          platform: h.app.platform,
          leading: const WindowBrand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final logo = find.descendant(
      of: find.byKey(const ValueKey('window-brand')),
      matching: find.byType(Image),
    );
    expect(logo, findsOneWidget);
    final image = tester.widget<Image>(logo);
    expect(
      (image.image as AssetImage).assetName,
      'assets/branding/app_icon.png',
    );
    expect(image.fit, BoxFit.contain);
    expect(tester.getSize(logo), const Size(22, 22));
    final bytes = await tester.runAsync(
      () => rootBundle.load('assets/branding/app_icon.png'),
    );
    expect(bytes!.lengthInBytes, greaterThan(0));
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('设置定宽下拉靠左对齐显示单位、主题色卡与极简关闭', (tester) async {
    final h = await widgetHarness(tester);
    h.app.settings.setFontSize(18);
    h.app.settings.setLineHeight(1.9);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(tester);
    final gear = find.byKey(const ValueKey('settings-button'));
    expect(tester.widget(gear), isA<IconButton>());
    final create = find.byKey(const ValueKey('shelf-create'));
    expect(
      tester.getSize(gear).height,
      closeTo(tester.getSize(create).height, 1),
    );
    await tester.tap(gear);
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-card-system')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-light')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-dark')), findsOneWidget);
    for (final key in [
      'settings-language',
      'settings-font-size',
      'settings-line-height',
    ]) {
      if (key == 'settings-font-size') {
        await tester.tap(
          find.byKey(const ValueKey('settings-category-editor')),
        );
        await tester.pumpAndSettle();
      }
      final combo = find.byKey(ValueKey(key));
      if (key == 'settings-language') {
        expect(tester.widget<ComboBox<String>>(combo).isExpanded, isTrue);
      } else {
        expect(tester.widget<ComboBox<double>>(combo).isExpanded, isTrue);
      }
      final bounds = tester.renderObject<RenderBox>(combo);
      expect(bounds.size.width, closeTo(168, 1));
      final label = find
          .descendant(of: combo, matching: find.byType(Text))
          .first;
      final text = tester.widget<Text>(label).data!;
      final paragraph = tester.renderObject<RenderParagraph>(label);
      final glyphs = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      );
      final glyphLeft = bounds
          .globalToLocal(
            paragraph.localToGlobal(
              Offset(glyphs.first.left, glyphs.first.top),
            ),
          )
          .dx;
      expect(glyphLeft, inInclusiveRange(8, 20), reason: '$key 文字靠左而非居中');
      final chevron = tester.getRect(
        find.descendant(of: combo, matching: find.byType(Icon)).last,
      );
      final chevronRight = bounds.globalToLocal(chevron.bottomRight).dx;
      expect(
        bounds.size.width - chevronRight,
        inInclusiveRange(8, 20),
        reason: '$key 箭头保持靠右',
      );
    }
    expect(find.text('18 px'), findsOneWidget);
    expect(find.text('1.9 倍'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('长字号菜单限高并保持滚动选择', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app, autoOpenSettings: true),
      ),
    );
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-category-editor')));
    await tester.pumpAndSettle();
    final combo = tester.widget<ComboBox<double>>(
      find.byKey(const ValueKey('settings-font-size')),
    );
    expect(combo.popupConstraints, isNotNull);
    expect(combo.popupConstraints!.maxHeight, lessThanOrEqualTo(280));
    expect(
      combo.items!.map((item) => item.value),
      containsAll(<double>[14, 28]),
    );
    await finishWidget(tester, h);
  });

  testWidgets('设置分类移入和移出直接切换底色，不闪现深灰', (tester) async {
    final previousStrategy = FocusManager.instance.highlightStrategy;
    addTearDown(
      () => FocusManager.instance.highlightStrategy = previousStrategy,
    );
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    final h = await widgetHarness(tester, width: 1280, height: 700);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app, autoOpenSettings: true),
      ),
    );
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    final active = find.byKey(const ValueKey('settings-category-appearance'));
    final other = find.byKey(const ValueKey('settings-category-editor'));
    final theme = appThemeOf(tester.element(active));
    Color? fill(Finder row) {
      final box = find.descendant(
        of: find.descendant(of: row, matching: find.byType(PhysicalModel)),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox && widget.decoration is ShapeDecoration,
        ),
      );
      return (tester.widget<DecoratedBox>(box).decoration as ShapeDecoration)
          .color;
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    expect(fill(active), theme.activeSurface);
    expect(fill(other), Colors.transparent);

    final target = tester.getCenter(other);
    await mouse.moveTo(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    expect(fill(other), theme.hoverSurface, reason: '移入途中也使用浅灰底色');
    expect(fill(active), theme.activeSurface);

    await mouse.down(target);
    await tester.pump(const Duration(milliseconds: 120));
    expect(fill(other), theme.hoverSurface, reason: '按住尚未选中时仍是浅灰');
    await mouse.up();
    await tester.pump();
    expect(fill(other), theme.activeSurface);
    expect(fill(active), Colors.transparent);

    await mouse.moveTo(tester.getCenter(active));
    await tester.pump();
    expect(fill(active), theme.hoverSurface);
    expect(fill(other), theme.activeSurface);

    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    expect(fill(active), Colors.transparent, reason: '移出途中不出现深灰');
    expect(fill(other), theme.activeSurface);
    await mouse.removePointer();
    await finishWidget(tester, h);
  });

  testWidgets('设置入口的提示朝下避开顶层窗口控制区', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app),
      ),
    );
    await tester.pumpAndSettle();
    final tooltip = find
        .ancestor(
          of: find.byKey(const ValueKey('settings-button')),
          matching: find.byType(Tooltip),
        )
        .first;
    expect(tester.widget<Tooltip>(tooltip).style?.preferBelow, isTrue);
    await finishWidget(tester, h);
  });

  testWidgets('重命名输入区域在大窗口中保持单行紧凑高度', (tester) async {
    tester.view.physicalSize = const Size(1568, 1007);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) {
            return Button(
              onPressed: () => showDialog<String>(
                context: context,
                builder: (_) => const RenameThemeDialog(initial: '旧主题'),
              ),
              child: const Text('open'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(TextBox)).height, lessThanOrEqualTo(48));
  });

  for (final (size, language, scale) in [
    (const Size(360, 640), 'zh-CN', 2.0),
    (const Size(360, 640), 'en', 2.0),
    (const Size(600, 480), 'zh-CN', 1.5),
    (const Size(600, 480), 'en', 1.5),
  ]) {
    testWidgets(
      '主题管理窄双栏 ${size.width.toInt()}x${size.height.toInt()} $language ${scale}x',
      (tester) async {
        final h = await widgetHarness(
          tester,
          width: size.width,
          height: size.height,
        );
        expect(h.app.i18n.setLanguage(language), isTrue);
        h.app.settings.setLanguage(language);
        final themes = [
          for (var index = 1; index <= 4; index++)
            CustomTheme(
              id: 'existing-theme-$index',
              background: 0xFFF6F1E7,
              accent: 0xFF356858,
              name: language == 'en'
                  ? 'Custom reading theme with paper and pine colors $index'
                  : '纸色与松绿的长名称自定义主题在窄双栏中仍然完整换行并保持清晰可读 $index',
            ),
        ];
        h.app.settings.settings.customThemes.addAll(themes);
        await tester.pumpWidget(
          FluentApp(
            locale: localeOfLanguageCode(language),
            localizationsDelegates: FluentLocalizations.localizationsDelegates,
            supportedLocales: FluentLocalizations.supportedLocales,
            builder: (context, child) => I18nScope(
              controller: h.app.i18n,
              languageCode: language,
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
            ),
            home: ScaffoldPage(
              content: Align(
                alignment: Alignment.topLeft,
                child: settingsMenuButton(app: h.app),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const ValueKey('settings-button')));
        await finishIo(
          tester,
          until: () =>
              find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final content = find.byKey(const ValueKey('settings-category-content'));
        final navigation = find.byKey(const ValueKey('settings-categories'));
        if (size.width < Breakpoints.compact) {
          expect(
            tester.getRect(navigation).bottom,
            lessThanOrEqualTo(tester.getRect(content).top),
          );
        } else {
          expect(
            tester.getRect(navigation).right,
            lessThan(tester.getRect(content).left),
          );
        }

        for (final theme in themes) {
          final label = find.descendant(
            of: find.byType(CustomThemeSection),
            matching: find.text(theme.name),
          );
          expect(label, findsOneWidget);
          await tester.ensureVisible(label);
          await tester.pumpAndSettle();
          expect(label.hitTestable(), findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse);
          final lines = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: theme.name.length),
          );
          expect(lines.length, greaterThan(1), reason: '长主题名称应完整换行');
          for (var offset = 0; offset < theme.name.length; offset++) {
            if (theme.name[offset].trim().isEmpty) continue;
            final glyphs = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: offset, extentOffset: offset + 1),
            );
            expect(glyphs, isNotEmpty);
            for (final glyph in glyphs) {
              expect(glyph.left, greaterThanOrEqualTo(-0.01));
              expect(
                glyph.right,
                lessThanOrEqualTo(paragraph.size.width + 0.01),
              );
            }
          }
          final nameBounds = tester.getRect(label);
          final contentBounds = tester.getRect(content);
          expect(nameBounds.left, greaterThanOrEqualTo(contentBounds.left));
          expect(nameBounds.right, lessThanOrEqualTo(contentBounds.right));
          final menuBounds = tester.getRect(
            find.byKey(ValueKey('custom-theme-menu-${theme.id}')),
          );
          expect(menuBounds.left, greaterThanOrEqualTo(nameBounds.right));
          expect(menuBounds.right, lessThanOrEqualTo(contentBounds.right));
          expect(menuBounds.bottom, lessThanOrEqualTo(nameBounds.bottom + 2));
          expect(tester.takeException(), isNull);
        }
        await finishWidget(tester, h);
      },
    );
  }
}
