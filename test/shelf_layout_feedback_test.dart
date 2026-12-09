import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/format.dart';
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
  testWidgets('窗口缩放时搜索与其他三个工具按钮在顶栏右侧单排', (tester) async {
    final h = await widgetHarness(tester, width: 1600);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final searchButton = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    final summary = find.textContaining('共 0 部作品');
    expect(search, findsNothing);
    expect(searchButton, findsOneWidget);
    final initialTop = tester.getTopLeft(searchButton).dy;
    for (final width in [1600.0, 1280.0, 900.0, 800.0]) {
      tester.view.physicalSize = Size(width, 820);
      await tester.pumpAndSettle();
      final searchRect = tester.getRect(searchButton);
      expect(searchRect.top, initialTop);
      expect(searchRect.left, greaterThan(width / 2));
      var right = tester.getRect(summary).right;
      for (final key in [
        'shelf-search-button',
        'shelf-sort',
        'settings-button',
        'shelf-create',
      ]) {
        final action = find.byKey(ValueKey(key));
        final rect = tester.getRect(action);
        expect(rect.left, greaterThan(right));
        expect(rect.center.dy, closeTo(searchRect.center.dy, 1));
        expect(rect.right, lessThanOrEqualTo(width - 28));
        expect(
          find.descendant(of: action, matching: find.byType(Icon)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: action, matching: find.byType(Text)),
          findsNothing,
        );
        final style = tester.widget<IconButton>(action).style!;
        expect(style.backgroundColor!.resolve({}), Colors.transparent);
        expect(
          (style.shape!.resolve({})! as OutlinedBorder).side,
          BorderSide.none,
        );
        right = rect.right;
      }
      expect(right, closeTo(width - 28, 1));
      expect(tester.takeException(), isNull);
    }
    await finishWidget(tester, h);
  });

  testWidgets('书架搜索框在原按钮处先向左展开，再带动图标左移', (tester) async {
    final h = await widgetHarness(tester, width: 800);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final icon = find.descendant(of: button, matching: find.byType(Icon));
    final search = find.byKey(const ValueKey('shelf-search'));
    final anchors = [
      find.text('全部作品'),
      find.byKey(const ValueKey('shelf-sort')),
      find.byKey(const ValueKey('settings-button')),
      find.byKey(const ValueKey('shelf-create')),
      find.byKey(const ValueKey('shelf-book-grid')),
    ];
    final originalRects = anchors.map(tester.getRect).toList();
    final origin = tester.getRect(button);
    final originalIcon = tester.getCenter(icon);

    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final initialField = tester.getRect(search);
    expect(initialField.left, lessThan(origin.left));
    expect(initialField.right, closeTo(origin.right, 1));
    expect(initialField.center.dy, closeTo(origin.center.dy, 1));
    expect(tester.getCenter(icon).dx, closeTo(originalIcon.dx, 1));
    expect(anchors.map(tester.getRect), orderedEquals(originalRects));

    await tester.pump(const Duration(milliseconds: 64));
    final midIcon = tester.getCenter(icon);
    expect(midIcon.dx, lessThan(originalIcon.dx));
    expect(midIcon.dy, originalIcon.dy);
    expect(tester.getRect(search).left, lessThan(initialField.left));

    await tester.pumpAndSettle();
    final openField = tester.getRect(search);
    expect(openField.right, closeTo(origin.right, 1));
    expect(tester.getRect(button).left, closeTo(openField.left, 1));
    expect(tester.getCenter(icon).dx, lessThan(midIcon.dx));
    expect(anchors.map(tester.getRect), orderedEquals(originalRects));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(tester.getRect(button), origin);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('减少动画时搜索框与图标在首帧到位', (tester) async {
    final h = await widgetHarness(tester, width: 800);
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
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    final origin = tester.getRect(button);
    await tester.tap(button);
    await tester.pump();
    final field = tester.getRect(search);
    expect(field.right, closeTo(origin.right, 1));
    expect(field.center.dy, closeTo(origin.center.dy, 1));
    expect(tester.getRect(button).left, closeTo(field.left, 1));
    expect(field.left, lessThan(origin.left));
    await tester.tap(button);
    await tester.pump();
    expect(search, findsNothing);
    expect(tester.getRect(button), origin);
    await finishWidget(tester, h);
  });

  testWidgets('搜索按钮可从键盘打开，关闭时清除过滤并回到按钮', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    expect(button, findsOneWidget);
    final buttonFocus = tester.widget<IconButton>(button).focusNode!;
    buttonFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    expect(tester.widget<TextBox>(search).focusNode!.hasFocus, isTrue);
    expect(
      tester.getCenter(search).dy,
      closeTo(tester.getCenter(button).dy, 1),
    );
    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsNothing);

    tester.view.physicalSize = const Size(800, 820);
    await tester.pumpAndSettle();
    expect(tester.widget<TextBox>(search).focusNode!.hasFocus, isTrue);
    expect(find.text('alp'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(find.text('Beta'), findsOneWidget);
    expect(buttonFocus.hasPrimaryFocus, isTrue);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    expect(find.text('alp'), findsNothing);
    await tester.enterText(search, 'bet');
    await tester.pump();
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.widget<TextBox>(search).focusNode!.hasFocus, isTrue);
    expect(find.text('bet'), findsNothing);
    expect(find.text('Alpha'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(h.app.editor.book, isNull);
    await finishWidget(tester, h);
  });

  testWidgets('搜索浮层在页面内容之上绘制并接收点击', (tester) async {
    final h = await widgetHarness(tester, width: 800);
    var backgroundClicks = 0;
    await tester.pumpWidget(
      FluentApp(
        home: Stack(
          fit: StackFit.expand,
          children: [
            shelfPage(app: h.app),
            Positioned(
              left: 400,
              width: 100,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => backgroundClicks++,
                child: const ColoredBox(color: Color(0xFFFF0000)),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    final point = tester.getCenter(search);
    expect(point.dx, inExclusiveRange(400, 500));
    expect(search.hitTestable(), findsOneWidget);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(backgroundClicks, 0);
    expect(search, findsOneWidget);
    expect(tester.widget<TextBox>(search).focusNode!.hasPrimaryFocus, isTrue);
    await finishWidget(tester, h);
  });

  testWidgets('点击搜索区域以外的留白或滚动书架会收起搜索并清除过滤', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    final whitespace =
        tester.getBottomRight(find.byKey(const ValueKey('shelf-book-grid'))) -
        const Offset(20, 20);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Beta'), findsNothing);
    await tester.tapAt(whitespace, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(find.text('Beta'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: whitespace,
        scrollDelta: const Offset(0, 48),
      ),
    );
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('搜索框的文本菜单属于搜索区域，点击页面留白才收起', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    final menu = find.byKey(const ValueKey('text-context-menu'));
    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'alp');
    await tester.pump();
    final editable = tester.state<EditableTextState>(
      find.descendant(of: search, matching: find.byType(EditableText)),
    );
    expect(editable.showToolbar(), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('text-action-selectAll')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    expect(editable.widget.focusNode.hasPrimaryFocus, isTrue);
    expect(
      editable.textEditingValue.selection,
      const TextSelection(baseOffset: 0, extentOffset: 3),
    );

    editable.showToolbar();
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.tapAt(const Offset(60, 700), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    expect(menu, findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('Tab 移出搜索区域后自动收起并保留排序按钮焦点', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('shelf-search-button'));
    final search = find.byKey(const ValueKey('shelf-search'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(search, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('按书名'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets('点击过滤后的作品仍能打开该作品并收起搜索', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'alp');
    await tester.pump();
    expect(find.text('Beta'), findsNothing);
    final click = await tester.startGesture(
      tester.getCenter(find.text('Alpha')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await click.up();
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.editor.book?.title, 'Alpha');
    await tester.tap(find.byKey(const ValueKey('back-to-shelf')));
    await finishIo(
      tester,
      until: () => find.text('Beta').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(search, findsNothing);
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

  testWidgets('统计时间与菜单收进165×220书框，新建外框完全等大', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('保留书框尺寸'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final cover = find.byKey(ValueKey('book-cover-${summary.id}'));
    final coverRect = tester.getRect(cover);
    expect(coverRect.size.width, 165);
    expect(coverRect.size.height, 220);
    final statsParts = h.app.library.statsLine(summary).split(' · ');
    final countStats = find.text('${statsParts[0]} · ${statsParts[1]}');
    final wordStats = find.text(statsParts[2]);
    final date = find.text(relativeTime(summary.updatedAt));
    final menu = find.byKey(ValueKey('book-menu-${summary.id}'));
    for (final child in [countStats, wordStats, date, menu]) {
      contained(coverRect, tester.getRect(child));
    }
    for (final line in [countStats, wordStats]) {
      final text = tester.widget<Text>(line);
      expect(text.maxLines, 1);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(
        tester.renderObject<RenderParagraph>(line).didExceedMaxLines,
        isFalse,
      );
      expect(tester.getTopLeft(line).dy, greaterThan(coverRect.center.dy));
    }
    expect(
      tester.getTopLeft(wordStats).dy,
      greaterThan(tester.getBottomLeft(countStats).dy),
    );
    expect(tester.getSize(menu), const Size(28, 28));
    expect(
      find.descendant(of: cover, matching: find.text('不白写作')),
      findsNothing,
    );
    final creation = tester.getRect(
      find.byKey(const ValueKey('shelf-new-book-tile')),
    );
    expect(creation.width, closeTo(coverRect.width, .001));
    expect(creation.height, closeTo(coverRect.height, .001));
    expect(creation.top, closeTo(coverRect.top, .001));
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  for (final width in [
    900.0,
    940.0,
    941.0,
    1100.0,
    1149.0,
    1150.0,
    1280.0,
    1600.0,
  ]) {
    testWidgets('缩小书卡后按165宽与20间距计算列数 ($width)', (tester) async {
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
      final columns = ((width - 56 + 20) / 185).floor().clamp(1, 8);
      for (var i = 0; i < columns; i++) {
        expect(covers[i].size, const Size(165, 220));
        expect(covers[i].top, covers.first.top);
        expect(covers[i].left, covers.first.left + i * 185);
      }
      expect(covers[columns].top - covers.first.bottom, 26);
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
      expect(cover.size, const Size(165, 220));
      contained(cover, tester.getRect(find.text(title)));
      final titleWidget = tester.widget<Text>(find.text(title));
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(titleWidget.style!.fontSize, greaterThanOrEqualTo(15));
      final statsParts = h.app.library.statsLine(summary).split(' · ');
      final countStats = find.text('${statsParts[0]} · ${statsParts[1]}');
      final wordStats = find.text(statsParts[2]);
      for (final line in [countStats, wordStats]) {
        contained(cover, tester.getRect(line));
        final text = tester.widget<Text>(line);
        expect(text.style!.fontSize, greaterThanOrEqualTo(12));
        expect(text.maxLines, 1);
        expect(text.overflow, isNot(TextOverflow.ellipsis));
        expect(
          tester.renderObject<RenderParagraph>(line).didExceedMaxLines,
          isFalse,
        );
      }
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

  testWidgets('新建外框在空书架保持3:4，悬停有真实底色和提示且尺寸不变', (tester) async {
    final h = await widgetHarness(tester);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: NoWhiteWriterApp(app: h.app),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('shelf-new-book-tile'));
    final initialRect = tester.getRect(tile);
    expect(initialRect.width, 165);
    expect(initialRect.height, 220);
    final probe = initialRect.topLeft + const Offset(10, 10);
    final before = (await pixels(tester, boundary, [probe])).single;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 100));
    await mouse.moveTo(initialRect.center);
    await tester.pumpAndSettle();
    final hovered = (await pixels(tester, boundary, [probe])).single;
    expect(hovered, isNot(before), reason: '不能只有透明背景而无悬停提示');
    expect(tester.getRect(tile), initialRect);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('创建新作品'), findsOneWidget);
    await mouse.moveTo(const Offset(5, 100));
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect((await pixels(tester, boundary, [probe])).single, before);
    await finishWidget(tester, h);
  });

  testWidgets('新建卡片可Tab聚焦，呈现提示底色并用Enter打开创建表单', (tester) async {
    final h = await widgetHarness(tester);
    await tester.runAsync(() => h.app.library.createBook('已有作品'));
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: NoWhiteWriterApp(app: h.app),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('shelf-new-book-tile'));
    final probe = tester.getTopLeft(tile) + const Offset(10, 10);
    final before = (await pixels(tester, boundary, [probe])).single;
    for (var i = 0; i < 30 && !Focus.of(tester.element(tile)).hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(Focus.of(tester.element(tile)).hasFocus, isTrue);
    // The focus frame starts AnimatedContainer; settle its ensuing paint frames.
    await tester.pumpAndSettle();
    expect((await pixels(tester, boundary, [probe])).single, isNot(before));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('book-title-input')), findsOneWidget);
    expect(h.app.editor.book, isNull, reason: '不能误打开已有作品');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets('深色书框内的选中统计仍满足正文对比度', (tester) async {
    final h = await widgetHarness(tester);
    h.app.settings.setThemeMode('dark');
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('可读统计'),
    ))!;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final cover = tester.widget<Container>(
      find.byKey(ValueKey('book-cover-${summary.id}')),
    );
    final background = (cover.decoration! as BoxDecoration).color!;
    final statsParts = h.app.library.statsLine(summary).split(' · ');
    final statsTexts = [
      for (final value in [
        '${statsParts[0]} · ${statsParts[1]}',
        statsParts[2],
      ])
        tester.widget<Text>(find.text(value)),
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

  for (final mode in ['light', 'dark', 'custom']) {
    for (final scale in [1.0, 1.25, 1.5]) {
      testWidgets('标题栏底线穿过所有窗口按钮及悬停按下 ($mode/$scale)', (tester) async {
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
        final barRect = tester.getRect(bar);
        final line = hairlineColor(tester.element(bar));
        final y = ((barRect.bottom * scale).floor() - .5) / scale;
        final points = [
          Offset(
            tester.getCenter(find.byKey(const ValueKey('window-drag-area'))).dx,
            y,
          ),
          for (final id in ['minimize', 'maximize', 'close'])
            Offset(tester.getCenter(find.byKey(ValueKey('window-$id'))).dx, y),
        ];
        Future<void> expectLine(String state) async {
          final actual = await pixels(tester, boundary, points, scale: scale);
          for (var i = 0; i < actual.length; i++) {
            expect(actual[i], line, reason: '$state pixel $i');
          }
        }

        await expectLine('normal');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(5, 100));
        final close = tester.getCenter(
          find.byKey(const ValueKey('window-close')),
        );
        await mouse.moveTo(close);
        await tester.pumpAndSettle();
        await expectLine('hover');
        await mouse.down(close);
        await tester.pump(const Duration(milliseconds: 200));
        await expectLine('pressed');
        await mouse.moveTo(const Offset(5, 100));
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      });
    }
  }
}
