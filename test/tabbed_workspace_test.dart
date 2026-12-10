import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/fake_platform.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

class _FailBookSaveWriter extends AtomicFileWriter {
  bool fail = false;

  @override
  Future<void> writeAtomically(File target, String content) async {
    if (fail && target.path.endsWith('book.json')) {
      throw const FileSystemException('模拟写盘失败');
    }
    await super.writeAtomically(target, content);
  }
}

void main() {
  testWidgets('冷启动仅固定主页标签（Logo+不白写作且不可关闭），开多本书各开新标签且同书切章不新建', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    final bookASummary = (await tester.runAsync(() async {
      final a = await h.app.library.createBook('长夜将明');
      final loaded = await h.app.library.openBook(a);
      await h.app.library.structure.appendChapter(loaded, loaded.volumes.first);
      return a;
    }))!;
    final bookBSummary = (await tester.runAsync(
      () => h.app.library.createBook('雪线之上'),
    ))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    // 固定主页标签存在，包含品牌与 Logo，且不可关闭。
    final homeTab = find.byKey(const ValueKey('tab-home'));
    expect(homeTab, findsOneWidget);
    expect(
      find.descendant(
        of: homeTab,
        matching: find.byKey(const ValueKey('window-brand')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('tab-close-${bookASummary.id}')), findsNothing);
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsNothing);

    // 打开第一本书 -> 生成一个新标签页，且整窗只有一条合并顶栏。
    await tester.tap(find.text('长夜将明').first);
    await finishIo(tester, until: () => editorReady(tester));
    expect(find.byKey(const ValueKey('window-title-bar')), findsOneWidget);
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('tab-book-${bookBSummary.id}')), findsNothing);
    expect(h.app.editor.book?.id, bookASummary.id);

    // 同一本书内展开卷并切换章节、再新建一章 -> 均在当前标签内完成，不新增标签。
    final volume = h.app.editor.book!.volumes.first;
    final secondChapter = volume.chapters[1];
    await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('select-chapter-${secondChapter.id}')),
    );
    await finishIo(
      tester,
      until: () =>
          h.app.editor.chapter?.id == secondChapter.id && editorReady(tester),
    );
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('add-chapter-${volume.id}')),
    );
    await finishIo(
      tester,
      until: () => volume.chapters.length == 3 && editorReady(tester),
    );
    final thirdChapterId = h.app.editor.chapter!.id;
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('tab-book-${bookBSummary.id}')), findsNothing);

    // 点击固定主页标签返回书架，原书籍标签保持打开。
    await tester.tap(homeTab);
    await finishIo(
      tester,
      until: () => find.text('雪线之上').evaluate().isNotEmpty,
    );
    expect(find.byType(EditorPage), findsNothing);
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsOneWidget);

    // 再打开第二本书 -> 追加第二个标签页。
    await tester.tap(find.text('雪线之上').first);
    await finishIo(
      tester,
      until: () =>
          h.app.editor.book?.id == bookBSummary.id && editorReady(tester),
    );
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('tab-book-${bookBSummary.id}')), findsOneWidget);

    // 回主页后再次点击已打开的《长夜将明》-> 切回已有标签而非新建重复标签，并停留在上次章节。
    await tester.tap(homeTab);
    await finishIo(
      tester,
      until: () => find.text('全部作品').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('长夜将明').last);
    await finishIo(
      tester,
      until: () =>
          h.app.editor.book?.id == bookASummary.id && editorReady(tester),
    );
    expect(find.byKey(ValueKey('tab-book-${bookASummary.id}')), findsOneWidget);
    expect(h.app.editor.chapter?.id, thirdChapterId);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('切标签自动落盘，组词与写盘失败时阻止切换或关闭且不丢字', (tester) async {
    final writer = _FailBookSaveWriter();
    final h = await widgetHarness(tester, width: 1280, writer: writer);
    final a = (await tester.runAsync(() => h.app.library.createBook('甲书')))!;
    final b = (await tester.runAsync(() => h.app.library.createBook('乙书')))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    await tester.tap(find.text('甲书').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.enterText(
      find.byKey(const ValueKey('chapter-body')),
      '切标签必须保存的正文',
    );
    await tester.pump();

    // 点主页标签 -> 自动保存后回书架，再开乙书。
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(tester, until: () => find.text('乙书').evaluate().isNotEmpty);
    await tester.tap(find.text('乙书').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );

    // 点甲书标签切回 -> 刚才写的正文完整保留。
    await tester.tap(find.byKey(ValueKey('tab-book-${a.id}')));
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    expect(h.app.editor.text.text, '切标签必须保存的正文');

    // 标题输入法组词中点击主页、乙书标签与关闭按钮：不切走、不抢焦点、不写盘。
    final indexFile = h.app.paths.bookFile(a.id);
    final beforeBytes = indexFile.readAsBytesSync();
    await tester.tap(find.byKey(const ValueKey('chapter-title')));
    const composing = TextEditingValue(
      text: '组词中标题',
      composing: TextRange(start: 0, end: 5),
      selection: TextSelection.collapsed(offset: 5),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pump();
    for (final key in [
      const ValueKey('tab-home'),
      ValueKey('tab-book-${b.id}'),
      ValueKey('tab-close-${a.id}'),
    ]) {
      await tester.tap(find.byKey(key));
      await tester.pump();
      expect(h.app.editor.title.value, composing);
      expect(h.app.editor.book?.id, a.id);
      expect(indexFile.readAsBytesSync(), beforeBytes);
      expect(tester.testTextInput.hasAnyClients, isTrue);
    }

    // 结束组词后模拟写盘失败：切主页和关闭标签都必须被阻止并留住草稿。
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '待保存新标题',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    writer.fail = true;
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(tester);
    expect(h.app.editor.book?.id, a.id);
    expect(h.app.editor.title.text, '待保存新标题');

    await tester.tap(find.byKey(ValueKey('tab-close-${a.id}')));
    await finishIo(tester);
    expect(find.byKey(ValueKey('tab-book-${a.id}')), findsOneWidget);
    expect(h.app.editor.title.text, '待保存新标题');

    // 写盘恢复后可关闭甲书标签并切至右邻乙书。
    writer.fail = false;
    await tester.tap(find.byKey(ValueKey('tab-close-${a.id}')));
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );
    expect(find.byKey(ValueKey('tab-book-${a.id}')), findsNothing);
    expect(find.byKey(ValueKey('tab-book-${b.id}')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('支持关闭非激活标签、中键关闭与 Ctrl+W，以及书架改名删书同步', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    final a = (await tester.runAsync(() => h.app.library.createBook('书一')))!;
    final b = (await tester.runAsync(() => h.app.library.createBook('书二')))!;
    final c = (await tester.runAsync(() => h.app.library.createBook('书三')))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    for (final book in [a, b, c]) {
      await tester.tap(find.byKey(const ValueKey('tab-home')));
      await finishIo(
        tester,
        until: () => find.text(book.title).evaluate().isNotEmpty,
      );
      await tester.tap(find.text(book.title).first);
      await finishIo(
        tester,
        until: () => h.app.editor.book?.id == book.id && editorReady(tester),
      );
    }

    // 激活中间标签 书二，再关闭非激活标签 书一 -> 仍停留在 书二。
    await tester.tap(find.byKey(ValueKey('tab-book-${b.id}')));
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );
    await tester.tap(find.byKey(ValueKey('tab-close-${a.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('tab-book-${a.id}')), findsNothing);
    expect(h.app.editor.book?.id, b.id);

    // 中键关闭非激活标签 书三。
    await tester.tapAt(
      tester.getCenter(find.byKey(ValueKey('tab-book-${c.id}'))),
      buttons: kMiddleMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('tab-book-${c.id}')), findsNothing);

    // Ctrl+W 关闭当前激活的 书二 -> 回退到固定主页。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );
    expect(find.byKey(ValueKey('tab-book-${b.id}')), findsNothing);
    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);

    // 主页上按 Ctrl+W 不关闭主页标签。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);

    // 打开 书一 与 书二，回主页重命名 书一、删除 书二 -> 标签标题与存在性自动同步。
    await tester.tap(find.text('书一').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(tester, until: () => find.text('书二').evaluate().isNotEmpty);
    await tester.tap(find.text('书二').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );

    await tester.runAsync(() async {
      final loadedA = await h.app.library.readBookDetails(a);
      await h.app.library.updateBookDetails(loadedA, '书一改名', loadedA.notes);
      await h.app.library.deleteBook(b);
    });
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(ValueKey('tab-book-${a.id}')),
        matching: find.text('书一改名'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('tab-book-${b.id}')), findsNothing);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('多标签溢出可横向滚动，始终保留可拖动空白区且浅/深/自定义主题无异常', (tester) async {
    final h = await widgetHarness(tester, width: 900, height: 600);
    final platform = h.app.platform as FakePlatformServices;
    final books = (await tester.runAsync(() async {
      final list = [];
      for (int i = 1; i <= 8; i++) {
        list.add(await h.app.library.createBook('长篇连载作品第$i卷'));
      }
      return list;
    }))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    for (final summary in books) {
      await tester.tap(find.byKey(const ValueKey('tab-home')));
      await finishIo(
        tester,
        until: () => find.byType(EditorPage).evaluate().isEmpty,
      );
      final gridScroll = find.descendant(
        of: find.byKey(const ValueKey('shelf-book-grid')),
        matching: find.byType(Scrollable),
      );
      tester.state<ScrollableState>(gridScroll).position.jumpTo(0);
      await tester.pump();
      final card = find.byKey(ValueKey('book-cover-${summary.id}'));
      await tester.scrollUntilVisible(card, 180, scrollable: gridScroll);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await finishIo(
        tester,
        until: () => h.app.editor.book?.id == summary.id && editorReady(tester),
      );
    }

    expect(find.byKey(const ValueKey('tab-strip-scroll')), findsOneWidget);
    final dragArea = find.byKey(const ValueKey('window-drag-area'));
    expect(dragArea, findsOneWidget);
    expect(tester.getSize(dragArea).width, greaterThanOrEqualTo(48));
    await tester.drag(dragArea, const Offset(20, 4));
    await tester.pumpAndSettle();
    expect(platform.dragCalls, 1);
    expect(
      find.byKey(const ValueKey('window-close')).hitTestable(),
      findsOneWidget,
    );

    // 切换深色与自定义中灰主题均正常渲染。
    h.app.settings.setThemeMode('dark');
    await tester.pumpAndSettle();
    final custom = h.app.settings.addCustomTheme(
      background: 0xFFAAAAAA,
      accent: 0xFF8C3A2B,
      name: '中灰标签',
    )!;
    h.app.settings.setThemeMode('custom:${custom.id}');
    await tester.pumpAndSettle();
    final bar = find.byKey(const ValueKey('window-title-bar'));
    expect(
      tabBarSurfaceColor(tester.element(bar)),
      isNot(paperOrInk(tester.element(bar))),
    );
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('主页入口保持标题栏样式（无标签卡片边框），开启语义树往返重开同一书本标签不崩溃', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final h = await widgetHarness(tester, width: 1280);
      final book = (await tester.runAsync(
        () => h.app.library.createBook('往返回归书'),
      ))!;

      await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
      await tester.pumpAndSettle();

      // 主页入口承担主页标签功能，但呈现为透明无边框的标题栏品牌样式。
      final homeSurface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('tab-home-surface')),
      );
      final homeDecoration = homeSurface.decoration as BoxDecoration;
      expect(homeDecoration.color, Colors.transparent);
      expect(homeDecoration.border, isNull);

      // 首次从书架打开书本。
      await tester.tap(find.text('往返回归书').first);
      await finishIo(
        tester,
        until: () => h.app.editor.book?.id == book.id && editorReady(tester),
      );
      expect(find.byKey(ValueKey('tab-book-${book.id}')), findsOneWidget);

      // 连续多轮：切回主页 -> 再次点击书本标签页，验证语义树与状态均稳定。
      for (int i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const ValueKey('tab-home')));
        await finishIo(
          tester,
          until: () => find.byType(EditorPage).evaluate().isEmpty,
        );
        expect(find.byKey(ValueKey('tab-book-${book.id}')), findsOneWidget);

        await tester.tap(find.byKey(ValueKey('tab-book-${book.id}')));
        await finishIo(
          tester,
          until: () => h.app.editor.book?.id == book.id && editorReady(tester),
        );
        expect(find.byType(EditorPage), findsOneWidget);
      }

      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('点击切换激活页签位置零偏移，激活/未激活态同尺寸同圆角且左提示条留有合理内边距', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    final a = (await tester.runAsync(() => h.app.library.createBook('甲书')))!;
    final b = (await tester.runAsync(() => h.app.library.createBook('乙书')))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    await tester.tap(find.text('甲书').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(tester, until: () => find.text('乙书').evaluate().isNotEmpty);
    await tester.tap(find.text('乙书').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );

    final tabAFinder = find.byKey(ValueKey('tab-book-${a.id}'));
    final tabBFinder = find.byKey(ValueKey('tab-book-${b.id}'));
    final surfaceAFinder = find.byKey(ValueKey('tab-book-surface-${a.id}'));
    final surfaceBFinder = find.byKey(ValueKey('tab-book-surface-${b.id}'));
    final titleAFinder = find.descendant(
      of: surfaceAFinder,
      matching: find.text('甲书'),
    );
    final titleBFinder = find.descendant(
      of: surfaceBFinder,
      matching: find.text('乙书'),
    );

    // 记录「乙书激活」时两张页签、底面及书名文字的精确位置。
    final Rect tabAWhenBActive = tester.getRect(tabAFinder);
    final Rect tabBWhenBActive = tester.getRect(tabBFinder);
    final Rect surfaceAWhenBActive = tester.getRect(surfaceAFinder);
    final Rect surfaceBWhenBActive = tester.getRect(surfaceBFinder);
    final double titleALeftWhenBActive = tester.getTopLeft(titleAFinder).dx;
    final double titleBLeftWhenBActive = tester.getTopLeft(titleBFinder).dx;

    // 悬停未激活的甲书，验证未激活高亮形态与激活态白底形态尺寸、圆角与裁切方式完全一致。
    final hoverPointer = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await hoverPointer.addPointer(location: Offset.zero);
    addTearDown(hoverPointer.removePointer);
    await hoverPointer.moveTo(tester.getCenter(surfaceAFinder));
    await tester.pump();

    final Container activeContainer = tester.widget<Container>(surfaceBFinder);
    final Container hoveredInactiveContainer = tester.widget<Container>(
      surfaceAFinder,
    );
    final BoxDecoration activeDec =
        activeContainer.decoration! as BoxDecoration;
    final BoxDecoration inactiveDec =
        hoveredInactiveContainer.decoration! as BoxDecoration;

    expect(surfaceBWhenBActive.size, surfaceAWhenBActive.size);
    expect(surfaceBWhenBActive.top, surfaceAWhenBActive.top);
    expect(surfaceBWhenBActive.bottom, surfaceAWhenBActive.bottom);
    expect(activeContainer.clipBehavior, Clip.antiAlias);
    expect(hoveredInactiveContainer.clipBehavior, Clip.antiAlias);
    expect(activeDec.borderRadius, BorderRadius.circular(5));
    expect(activeDec.borderRadius, inactiveDec.borderRadius);
    expect(activeDec.border, isNull);
    expect(inactiveDec.border, isNull);
    expect(activeDec.color, paperOrInk(tester.element(surfaceBFinder)));
    expect(
      inactiveDec.color,
      tabHoverSurfaceColor(tester.element(surfaceAFinder)),
    );

    // 强调提示条位于激活页签左侧且距左边界留有 6px 间距（大于 5px 圆角，不侵占圆角），
    // 竖向居中且位于书名文字左侧；未激活页签提示条宽为 0。
    final Rect activeIndicator = tester.getRect(
      find.byKey(ValueKey('tab-book-indicator-${b.id}')),
    );
    final Rect inactiveIndicator = tester.getRect(
      find.byKey(ValueKey('tab-book-indicator-${a.id}')),
    );
    expect(activeIndicator.left - surfaceBWhenBActive.left, closeTo(6, 0.01));
    expect(activeIndicator.width, 3);
    expect(activeIndicator.height, greaterThan(activeIndicator.width));
    expect(
      activeIndicator.center.dy,
      closeTo(surfaceBWhenBActive.center.dy, 0.5),
    );
    expect(titleBLeftWhenBActive, greaterThan(activeIndicator.right + 4));
    expect(inactiveIndicator.width, 0);

    // 点击激活首张书籍页签（甲书）：所有页签、底面及书名横坐标均不得发生任何位移。
    await hoverPointer.moveTo(Offset.zero);
    await tester.pump();
    await tester.tap(tabAFinder);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    expect(tester.getRect(tabAFinder), tabAWhenBActive);
    expect(tester.getRect(tabBFinder), tabBWhenBActive);
    expect(tester.getRect(surfaceAFinder), surfaceAWhenBActive);
    expect(tester.getRect(surfaceBFinder), surfaceBWhenBActive);
    expect(tester.getTopLeft(titleAFinder).dx, titleALeftWhenBActive);
    expect(tester.getTopLeft(titleBFinder).dx, titleBLeftWhenBActive);

    // 点击返回主页：所有书籍页签位置依然完全不动。
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );
    expect(tester.getRect(tabAFinder), tabAWhenBActive);
    expect(tester.getRect(tabBFinder), tabBWhenBActive);
    expect(tester.getRect(surfaceAFinder), surfaceAWhenBActive);
    expect(tester.getRect(surfaceBFinder), surfaceBWhenBActive);
    expect(tester.getTopLeft(titleAFinder).dx, titleALeftWhenBActive);
    expect(tester.getTopLeft(titleBFinder).dx, titleBLeftWhenBActive);

    await finishWidget(tester, h);
  });
}
