import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/state/library_controller.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

double _menuOpacity(WidgetTester tester, Finder button) {
  final opacity = find.ancestor(
    of: button,
    matching: find.byType(AnimatedOpacity),
  );
  expect(opacity, findsOneWidget, reason: '操作通过稳定挂载的渐显容器呈现');
  return tester.widget<AnimatedOpacity>(opacity).opacity;
}

void main() {
  testWidgets('点击搜索按钮展开搜索框，输入过滤、点击空白及滚动不清空，清除按钮恢复列表', (tester) async {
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

    await tester.tap(searchBtn);
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('shelf-search'));
    expect(search, findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-search-button')), findsNothing);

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

  testWidgets('书架网格搜索过滤后切排序并回车打开可见作品', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.runAsync(() async {
      await h.app.library.createBook('Alpha');
      await h.app.library.createBook('Beta');
    });
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-book-grid')), findsOneWidget);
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

  testWidgets('空书架展示温润书卷风空状态与主创建按钮', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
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

  testWidgets('书架删除菜单采用危险态，提示移入废纸篓并保留二次确认', (tester) async {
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
    expect(find.text('删除《危险态验收》？'), findsOneWidget);
    expect(find.text('当前作品将被移入废纸篓内。'), findsOneWidget);
    expect(find.textContaining('trash'), findsNothing);
    expect(h.app.library.books.any((book) => book.id == summary.id), isTrue);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(h.app.library.books, hasLength(1));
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

  testWidgets('长书名通过 Tooltip 暴露完整书名', (tester) async {
    final h = await widgetHarness(tester);
    final title = '完整书名需要通过悬停提示查看' * 3;
    await tester.runAsync(() => h.app.library.createBook(title));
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
    await finishWidget(tester, h);
  });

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
    await finishWidget(tester, h);
  });

  testWidgets('菜单打开后改变书架排序仍编辑原书 ID', (tester) async {
    final h = await widgetHarness(tester);
    final target = (await tester.runAsync(() async {
      final target = await h.app.library.createBook('Z-原菜单');
      await h.app.library.createBook('A-其他书');
      return target;
    }))!;
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    await tapWithMouse(tester, find.byKey(ValueKey('book-menu-${target.id}')));
    await tester.pumpAndSettle();
    h.app.library.setSort(LibrarySort.title);
    await tester.pump();
    await tester.tap(find.text('编辑信息'));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('book-title-input')).evaluate().isNotEmpty,
    );
    expect(
      tester
          .widget<TextBox>(find.byKey(const ValueKey('book-title-input')))
          .controller!
          .text,
      'Z-原菜单',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  testWidgets('作品菜单悬停淡入，离开后仍可 Tab 进入', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('菜单作品'),
    ))!;
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    final button = find.byKey(ValueKey('book-menu-${summary.id}'));
    expect(tester.getSize(button), const Size(28, 28));
    expect(_menuOpacity(tester, button), 0);
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(1200, 10));
    await pointer.moveTo(tester.getCenter(find.text('菜单作品')));
    await tester.pumpAndSettle();
    expect(_menuOpacity(tester, button), 1);
    await pointer.moveTo(const Offset(1200, 10));
    await tester.pumpAndSettle();
    expect(_menuOpacity(tester, button), 0);
    for (var i = 0; i < 30 && _menuOpacity(tester, button) == 0; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(_menuOpacity(tester, button), 1, reason: '键盘焦点进入后显示菜单');
    await pointer.removePointer();
    await finishWidget(tester, h);
  });

  testWidgets('窄屏书架保留可见作品菜单', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('窄屏菜单'),
    ))!;
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    final button = find.byKey(ValueKey('book-menu-${summary.id}'));
    expect(tester.getSize(button), const Size(28, 28));
    expect(_menuOpacity(tester, button), 1);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });
}
