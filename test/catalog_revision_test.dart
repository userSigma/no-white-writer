import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';
import 'support/pointer.dart';

void main() {
  testWidgets('+ 直接创建一次，空原标题保持可编辑，折叠偏好不被新建改变', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('目录');
      return h.app.library.openBook(s);
    }))!;
    final volume = book.volumes.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    expect(
      find.byKey(ValueKey('chapter-row-${volume.chapters.first.id}')),
      findsNothing,
    );
    await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
    await tester.pumpAndSettle();
    final plus = find.byKey(ValueKey('add-chapter-${volume.id}'));
    expect(plus, findsOneWidget);
    await tapWithMouse(tester, plus);
    await tapWithMouse(tester, plus);
    await finishIo(
      tester,
      until: () => book.allChapters.length == 2 && editorReady(tester),
    );
    expect(book.allChapters.length, 2);
    expect(h.app.editor.title.text, '');
    expect(
      h.app.editor.title.selection,
      const TextSelection.collapsed(offset: 0),
    );
    expect(find.byKey(const ValueKey('name-input')), findsNothing);
    expect(h.app.library.expandedVolumesOf(book), {volume.id});
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('卷名内联改名，IME 回车不提前提交，Esc 取消', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('改名');
      return h.app.library.openBook(s);
    }))!;
    final v = book.volumes.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tapWithMouse(tester, find.byKey(ValueKey('volume-menu-${v.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final input = find.byKey(ValueKey('volume-name-${v.id}'));
    expect(input, findsOneWidget);
    await tester.enterText(input, '新卷名');
    final controller = tester.widget<TextBox>(input).controller!;
    controller.value = const TextEditingValue(
      text: '新卷名中',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 3, end: 4),
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(v.title, isNot('新卷名中'));
    controller.value = controller.value.copyWith(composing: TextRange.empty);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await finishIo(
      tester,
      until: () => input.evaluate().isEmpty && editorReady(tester),
    );
    expect(v.title, '新卷名中');
    expect(h.app.library.expandedVolumesOf(book), isEmpty);
    await tapWithMouse(tester, find.byKey(ValueKey('volume-menu-${v.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(input, '不要保存');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(v.title, '新卷名中');
    await finishWidget(tester, h);
  });

  testWidgets('宽屏折叠跨宽窄返回保持，窄面板选章不自动关闭', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('折叠');
      return h.app.library.openBook(s);
    }))!;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    final collapse = find.byKey(const ValueKey('sidebar-toggle'));
    expect(collapse, findsOneWidget);
    await tester.tap(collapse);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-volume')), findsNothing);
    tester.view.physicalSize = const Size(900, 600);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    final v = book.volumes.first;
    await tester.tap(find.byKey(ValueKey('toggle-volume-${v.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('select-chapter-${v.chapters.first.id}')),
    );
    await finishIo(tester, until: () => editorReady(tester));
    expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
    tester.view.physicalSize = const Size(1280, 820);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-volume')), findsNothing);
    await tester.tap(collapse);
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('chapter-row-${v.chapters.first.id}')),
      findsOneWidget,
    );
    await finishWidget(tester, h);
  });

  testWidgets('章节编号菜单校验、预览和卷内独立只读标题编号', (tester) async {
    final h = await widgetHarness(tester);
    final BookIndex book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('编号');
      return h.app.library.openBook(s);
    }))!;
    final v = book.volumes.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tapWithMouse(tester, find.byKey(ValueKey('volume-menu-${v.id}')));
    await tester.pumpAndSettle();
    // 卷菜单不再单独提供「卷设置」，编号入口收敛为「章节编号」子菜单。
    expect(find.text('卷设置'), findsNothing);
    expect(find.text('章节编号'), findsOneWidget);
    await tester.tap(find.text('章节编号'));
    await tester.pumpAndSettle();
    expect(find.text('跟随全局编号'), findsOneWidget);
    expect(find.text('卷内独立编号'), findsOneWidget);
    expect(find.text('不编号'), findsOneWidget);
    // 选择「卷内独立编号」先落模式，再直接打开规则浮窗。
    await tester.tap(find.text('卷内独立编号'));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('numbering-dialog')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const ValueKey('numbering-dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('numbering-padding')),
      '3',
    );
    await tester.pump();
    expect(find.textContaining('第001章'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('numbering-step')), '0');
    await tester.pump();
    final save = tester.widget<FilledButton>(
      find.byKey(const ValueKey('numbering-save')),
    );
    expect(save.onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('numbering-step')), '1');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('numbering-save')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('chapter-number')).evaluate().isNotEmpty &&
          editorReady(tester),
    );
    expect(v.numbering.padding, 3);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('chapter-title')))
          .controller!
          .text,
      v.chapters.first.title,
    );
    expect(find.byKey(const ValueKey('chapter-number')), findsOneWidget);
    expect(find.text('第001章'), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('三段圆角目录树：固定顶栏含+与菜单、卷去灰块、6px圆角行、仅激活章显示字数、页脚顶线', (tester) async {
    final h = await widgetHarness(tester);
    final BookIndex book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('三段目录');
      final b = await h.app.library.openBook(s);
      final v = b.volumes.first;
      await h.app.library.structure.appendChapter(b, v, title: '第二章标题');
      await h.app.library.setVolumeExpanded(b, v.id, true);
      return b;
    }))!;
    final v = book.volumes.first;
    final activeChapter = v.chapters.first;
    final inactiveChapter = v.chapters.last;

    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    final host = find.byKey(const ValueKey('chapter-pane-host'));
    final listView = find.descendant(of: host, matching: find.byType(ListView));
    expect(listView, findsOneWidget);

    // 1. 固定顶栏包含书名、统计、IconButton(add-volume, FluentIcons.add)、book-menu-button 与底部 1px hairline 分隔线。
    final addVolume = find.byKey(const ValueKey('add-volume'));
    expect(addVolume, findsOneWidget);
    expect(tester.widget(addVolume), isA<IconButton>());
    expect(
      find.descendant(of: listView, matching: addVolume),
      findsNothing,
      reason: 'add-volume 应固定在顶栏，不在滚动列表内',
    );
    expect(
      find.descendant(of: addVolume, matching: find.byIcon(FluentIcons.add)),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('book-menu-button')), findsOneWidget);
    final headerContainer = tester.widget<Container>(
      find
          .ancestor(
            of: addVolume,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).border is Border,
            ),
          )
          .first,
    );
    final headerBorder =
        (headerContainer.decoration! as BoxDecoration).border! as Border;
    expect(headerBorder.bottom.width, 1);
    expect(headerBorder.bottom.color, hairlineColor(tester.element(host)));

    // 2. 卷标题不再使用冷灰 ColoredBox (subtleFillColorSecondary)。
    final volumeToggle = find.byKey(ValueKey('toggle-volume-${v.id}'));
    final volumeColoredBoxes = tester.widgetList<ColoredBox>(
      find.descendant(
        of: find.byKey(ValueKey('volume-${v.id}')),
        matching: find.byType(ColoredBox),
      ),
    );
    for (final box in volumeColoredBoxes) {
      expect(
        box.color,
        isNot(
          FluentTheme.of(tester.element(host))
              .resources
              .subtleFillColorSecondary,
        ),
      );
    }
    expect(
      find.ancestor(
        of: volumeToggle,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius ==
                  BorderRadius.circular(6),
        ),
      ),
      findsWidgets,
    );

    // 3. 章节行使用 6px 圆角 BoxDecoration，激活行使用 activeSurfaceColor，按钮左内边距 22px。
    final activeRow = tester.widget<Container>(
      find.byKey(ValueKey('chapter-row-${activeChapter.id}')),
    );
    final activeDeco = activeRow.decoration! as BoxDecoration;
    expect(activeDeco.borderRadius, BorderRadius.circular(6));
    expect(activeDeco.color, activeSurfaceColor(tester.element(host)));

    final inactiveRow = tester.widget<Container>(
      find.byKey(ValueKey('chapter-row-${inactiveChapter.id}')),
    );
    final inactiveDeco = inactiveRow.decoration! as BoxDecoration;
    expect(inactiveDeco.borderRadius, BorderRadius.circular(6));
    expect(inactiveDeco.color, isNull);

    final activeBtn = tester.widget<Button>(
      find.byKey(ValueKey('select-chapter-${activeChapter.id}')),
    );
    expect(
      activeBtn.style?.padding?.resolve({}),
      const EdgeInsets.fromLTRB(22, 0, 8, 0),
    );

    // 4. 仅激活章节在行内展示字数；未激活章节不在行内渲染字数，而是通过 Tooltip 暴露字数。
    final activeTexts = find.descendant(
      of: find.byKey(ValueKey('select-chapter-${activeChapter.id}')),
      matching: find.byType(Text),
    );
    expect(activeTexts, findsNWidgets(2));
    expect(tester.widget<Text>(activeTexts.at(1)).data, '0 字');

    final inactiveSelect = find.byKey(
      ValueKey('select-chapter-${inactiveChapter.id}'),
    );
    final inactiveTexts = find.descendant(
      of: inactiveSelect,
      matching: find.byType(Text),
    );
    expect(inactiveTexts, findsOneWidget);
    final inactiveTooltip = tester.widget<Tooltip>(
      find
          .ancestor(of: inactiveTexts.first, matching: find.byType(Tooltip))
          .first,
    );
    expect(inactiveTooltip.message, contains('0 字'));

    // 5. 固定底栏具有 1px 顶部 hairline 边框。
    final footer = tester.widget<Container>(
      find.byKey(const ValueKey('sidebar-footer')),
    );
    final footerBorder =
        (footer.decoration! as BoxDecoration).border! as Border;
    expect(footerBorder.top.width, 1);
    expect(footerBorder.top.color, hairlineColor(tester.element(host)));

    await finishWidget(tester, h);
  });
}
