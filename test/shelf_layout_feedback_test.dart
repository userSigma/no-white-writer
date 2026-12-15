import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/format.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/shelf_page.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

Future<List<Color>> pixels(
  WidgetTester tester,
  GlobalKey boundaryKey,
  List<Offset> points, {
  double scale = 1,
}) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return points.map((point) {
        final local = boundary.globalToLocal(point);
        final x = (local.dx * scale).floor();
        final y = (local.dy * scale).floor();
        final index = (y * image.width + x) * 4;
        return Color.fromARGB(
          bytes.getUint8(index + 3),
          bytes.getUint8(index),
          bytes.getUint8(index + 1),
          bytes.getUint8(index + 2),
        );
      }).toList();
    } finally {
      image.dispose();
    }
  }))!;
}

void contained(Rect outer, Rect inner) {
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

    // 1600px 下页头与网格均受 1180px 居中约束，左右留白对称（误差 <= 1px）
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
      // 回收站占位入口点击无副作用、不抛异常。
      await tester.tap(trashBtn);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await finishWidget(tester, h);
  });

  testWidgets('点击搜索按钮图标左移渐变展开为固定尺寸单行搜索框，支持输入过滤且不清空', (tester) async {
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

    // 点击按钮触发拉开式展开动画：右边框固定在终态右边缘，左边框持续左推并带领完整上下边框延伸，同时图标左移缩小。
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

    // 超长文本也不会撑大或换行搜索框。
    await tester.enterText(search, '这是一段非常长非常长不会换行的搜索关键字用于校验固定宽高' * 2);
    await tester.pump();
    expect(tester.getSize(search), expandedSize);

    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);
    expect(find.byKey(const ValueKey('shelf-search-clear')), findsOneWidget);

    final whitespace =
        tester.getBottomRight(find.byKey(const ValueKey('shelf-book-grid'))) -
        const Offset(20, 20);
    await tester.tapAt(whitespace, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    expect(tester.widget<TextBox>(search).controller!.text, 'alp');
    expect(find.text('Beta'), findsNothing);

    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: whitespace,
        scrollDelta: const Offset(0, 48),
      ),
    );
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    expect(tester.widget<TextBox>(search).controller!.text, 'alp');
    expect(find.text('Beta'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('shelf-search-clear')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextBox>(search).controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('shelf-search-clear')), findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('搜索框支持文本菜单，Escape 清空收起搜索并归还书架焦点', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    final menu = find.byKey(const ValueKey('text-context-menu'));
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Beta'), findsNothing);

    final editable = tester.state<EditableTextState>(
      find.descendant(of: search, matching: find.byType(EditableText)),
    );
    expect(editable.showToolbar(), isTrue);
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('text-action-selectAll')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(editable.widget.focusNode.hasPrimaryFocus, isTrue);
    expect(
      editable.textEditingValue.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );

    // 组词中按 Escape 不清空搜索词
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'alp',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<TextBox>(search).controller!.text, 'alp');

    // 结束组词后按 Escape 清空过滤、收起回按钮并将焦点交回书架
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'alp',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-search')), findsNothing);
    expect(find.byKey(const ValueKey('shelf-search-button')), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.editor.book, isNotNull);
    await finishWidget(tester, h);
  });

  testWidgets('搜索过滤后点击作品仍能打开该作品', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Beta'), findsNothing);
    await tester.tap(find.text('Alpha'));
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.editor.book?.title, 'Alpha');

    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.text('Beta').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-search-button')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('书架只保留一种样式，搜索过滤后回车打开可见作品', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-book-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-book-list')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('shelf-search')), 'alp');
    await tester.pump();
    expect(find.text('Beta'), findsNothing);
    expect(find.text('Alpha'), findsWidgets);
    // 排序下拉的 onChanged 会把焦点交回书架，随后回车打开当前选中作品。
    await tester.tap(find.byKey(const ValueKey('shelf-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按书名'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.editor.book?.title, 'Alpha');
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
      contained(coverRect, tester.getRect(child));
    }
    final statsWidget = tester.widget<Text>(fullStats);
    expect(statsWidget.maxLines, 1);
    expect(statsWidget.overflow, TextOverflow.ellipsis);
    expect(statsWidget.style?.fontSize, 11.5);
    expect(statsWidget.style?.color, mutedTextColor(coverContext));
    expect(tester.getTopLeft(fullStats).dy, greaterThan(coverRect.center.dy));
    final dateWidget = tester.widget<Text>(date);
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

  for (final width in [
    900.0,
    940.0,
    941.0,
    1023.0,
    1024.0,
    1149.0,
    1150.0,
    1280.0,
    1600.0,
  ]) {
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
      contained(cover, tester.getRect(find.text(title)));
      final titleWidget = tester.widget<Text>(find.text(title));
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(titleWidget.style!.fontFamily, kLiteraryFontFamily);
      expect(titleWidget.style!.fontSize, 17);
      expect(titleWidget.style!.height, 1.45);
      final fullStats = find.text(h.app.library.statsLine(summary));
      contained(cover, tester.getRect(fullStats));
      final statsText = tester.widget<Text>(fullStats);
      expect(statsText.style!.fontSize, 11.5);
      expect(statsText.maxLines, 1);
      expect(statsText.overflow, TextOverflow.ellipsis);
      final menu = find.byKey(ValueKey('book-menu-${summary.id}'));
      contained(cover, tester.getRect(menu));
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

  testWidgets('空书架展示温润书卷风空状态与主创建按钮', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-new-book-tile')), findsNothing);
    expect(find.byKey(const ValueKey('shelf-book-grid')), findsNothing);
    expect(find.text('书斋尚空'), findsOneWidget);
    expect(find.text('落笔开启你的第一部作品'), findsOneWidget);
    final emptyCreate = find.byKey(const ValueKey('shelf-empty-create'));
    expect(emptyCreate, findsOneWidget);
    expect(tester.widget(emptyCreate), isA<FilledButton>());
    expect(tester.getCenter(emptyCreate).dx, closeTo(640, 1));
    await tester.tap(emptyCreate);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('book-title-input')), findsOneWidget);
    expect(h.app.editor.book, isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets('搜索无匹配作品时展示温润空结果提示', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.runAsync(() => h.app.library.createBook('已有作品'));
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('shelf-search')),
      '不存在的书名',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-book-grid')), findsNothing);
    expect(find.byKey(const ValueKey('shelf-empty-create')), findsNothing);
    final message = find.text('未找到匹配的作品');
    expect(message, findsOneWidget);
    expect(tester.getCenter(message).dx, closeTo(640, 1));
    await finishWidget(tester, h);
  });

  testWidgets('深色书框内的统计与时间满足正文对比度，且首帧无预选染色', (tester) async {
    final h = await widgetHarness(tester);
    h.app.settings.setThemeMode('dark');
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('可读统计'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final coverFinder = find.byKey(ValueKey('book-cover-${summary.id}'));
    final cover = tester.widget<Container>(coverFinder);
    final background = (cover.decoration! as BoxDecoration).color!;
    expect(background, cardSurfaceColor(tester.element(coverFinder)));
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
    await finishWidget(tester, h);
  });

  testWidgets('书架卡片首帧无预选染色，仅键盘方向键显示1.5px苍翠聚焦环，指针交互后清除', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    final books = (await tester.runAsync(() async {
      final a = await h.app.library.createBook('键盘书一');
      final b = await h.app.library.createBook('键盘书二');
      final c = await h.app.library.createBook('键盘书三');
      return [c, b, a];
    }))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    BoxDecoration decorationOf(String id) =>
        tester
                .widget<Container>(find.byKey(ValueKey('book-cover-$id')))
                .decoration!
            as BoxDecoration;

    BuildContext contextOf(String id) =>
        tester.element(find.byKey(ValueKey('book-cover-$id')));

    void expectUnfocused(String id) {
      final dec = decorationOf(id);
      final ctx = contextOf(id);
      expect(dec.color, cardSurfaceColor(ctx));
      final border = dec.border! as Border;
      expect(border.top.width, 1);
      expect(border.top.color, hairlineColor(ctx));
    }

    void expectFocused(String id) {
      final dec = decorationOf(id);
      final ctx = contextOf(id);
      expect(dec.color, cardSurfaceColor(ctx));
      final border = dec.border! as Border;
      expect(border.top.width, 1.5);
      expect(border.top.color, accentColor(ctx));
    }

    for (final book in books) {
      expectUnfocused(book.id);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expectUnfocused(books[0].id);
    expectFocused(books[1].id);
    expectUnfocused(books[2].id);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expectFocused(books[2].id);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expectFocused(books[1].id);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expectFocused(books[0].id);

    // 鼠标移入卡片清除键盘聚焦环
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(10, 10));
    await pointer.moveTo(
      tester.getCenter(find.byKey(ValueKey('book-cover-${books[1].id}'))),
    );
    await tester.pumpAndSettle();
    for (final book in books) {
      expectUnfocused(book.id);
    }
    await pointer.removePointer();

    // 再次使用键盘方向键恢复聚焦环，右键打开作品菜单（onMenu）后清除
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expectFocused(books[1].id);
    await tester.tap(
      find.byKey(ValueKey('book-cover-${books[1].id}')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    for (final book in books) {
      expectUnfocused(book.id);
    }

    // 再次使用键盘方向键恢复聚焦环，点击作品卡片（onTap）后清除
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expectFocused(books[2].id);
    await tester.tap(find.byKey(ValueKey('book-cover-${books[0].id}')));
    await finishIo(tester, until: () => editorReady(tester));
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find
          .byKey(ValueKey('book-cover-${books[0].id}'))
          .evaluate()
          .isNotEmpty,
    );
    await tester.pumpAndSettle();
    for (final book in books) {
      expectUnfocused(book.id);
    }
    await finishWidget(tester, h);
  });

  for (final mode in ['light', 'dark', 'custom']) {
    for (final scale in [1.0, 1.25, 1.5]) {
      testWidgets('标题栏无底部分隔线且窗口按钮悬停按下不遮盖页面顶框线 ($mode/$scale)', (tester) async {
        final h = await widgetHarness(tester, width: 900, height: 600);
        if (mode == 'custom') {
          final theme = h.app.settings.addCustomTheme(
            background: 0xFFF6F1E7,
            accent: 0xFF356858,
            name: '纸与松',
          )!;
          h.app.settings.setThemeMode('custom:${theme.id}');
        } else {
          h.app.settings.setThemeMode(mode);
        }
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: NoWhiteWriterApp(app: h.app),
          ),
        );
        await tester.pumpAndSettle();
        final bar = find.byKey(const ValueKey('window-title-bar'));
        final frame = find.byKey(const ValueKey('app-page-frame'));
        final barRect = tester.getRect(bar);
        final frameRect = tester.getRect(frame);
        final line = hairlineColor(tester.element(frame));
        final trough = tabBarSurfaceColor(tester.element(bar));
        final yBarBottom = ((barRect.bottom * scale).floor() - .5) / scale;
        final yFrameTop = ((frameRect.top * scale).floor() + .5) / scale;
        final dragPoint = Offset(
          tester.getCenter(find.byKey(const ValueKey('window-drag-area'))).dx,
          yBarBottom,
        );
        final points = [
          Offset(
            tester.getCenter(find.byKey(const ValueKey('window-drag-area'))).dx,
            yFrameTop,
          ),
          for (final id in ['minimize', 'maximize', 'close'])
            Offset(
              tester.getCenter(find.byKey(ValueKey('window-$id'))).dx,
              yFrameTop,
            ),
        ];
        Future<void> expectFrameTop(String state) async {
          final actual = await pixels(tester, boundary, [
            dragPoint,
            ...points,
          ], scale: scale);
          expect(
            actual.first.toARGB32(),
            trough.toARGB32(),
            reason: '$state titlebar bottom has no divider',
          );
          for (var i = 1; i < actual.length; i++) {
            expect(
              actual[i].toARGB32(),
              line.toARGB32(),
              reason: '$state frame top pixel ${i - 1}',
            );
          }
        }

        await expectFrameTop('normal');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(5, 100));
        final close = tester.getCenter(
          find.byKey(const ValueKey('window-close')),
        );
        await mouse.moveTo(close);
        await tester.pumpAndSettle();
        await expectFrameTop('hover');
        await mouse.down(close);
        await tester.pump(const Duration(milliseconds: 200));
        await expectFrameTop('pressed');
        await mouse.moveTo(const Offset(5, 100));
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      });
    }
  }
}
