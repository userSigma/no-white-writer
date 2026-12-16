import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/app.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  for (final width in [1280.0, 900.0]) {
    testWidgets('编辑页使用左上角切换按钮与 Ctrl+\\ 快捷键 ($width)', (tester) async {
      final h = await widgetHarness(tester, width: width, height: 700);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('静谧切换');
        return h.app.library.openBook(summary);
      }))!;

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: workspaceShell(app: h.app, initialBook: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));

      final toggle = find.byKey(const ValueKey('sidebar-toggle'));
      final compact = find.byKey(const ValueKey('editor-compact-status'));
      expect(toggle, findsOneWidget);
      expect(compact, findsOneWidget);

      if (width >= 1200) {
        // 宽屏默认展开：点击收起 -> Ctrl+\ 展开 -> Ctrl+\ 收起，右下角状态常驻且不进入顶栏。
        expect(
          find.byKey(const ValueKey('chapter-pane-frame')),
          findsOneWidget,
        );

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        expect(compact, findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('window-title-bar')),
            matching: compact,
          ),
          findsNothing,
        );

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('chapter-pane-frame')),
          findsOneWidget,
        );
        expect(compact, findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
      } else {
        // 窄屏默认收起：点击展开 -> Ctrl+\ 收起。
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('chapter-pane-frame')),
          findsOneWidget,
        );
        expect(compact, findsOneWidget);

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
      }

      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('左上角切换按钮支持键盘聚焦并响应 Enter/Space 切换', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('键盘触发');
      return h.app.library.openBook(summary);
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    final toggle = find.byKey(const ValueKey('sidebar-toggle'));
    final focus = Focus.of(
      tester.element(
        find.descendant(of: toggle, matching: find.byType(GestureDetector)),
      ),
    );
    focus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('点击切换按钮不抢占正文与组词焦点', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('焦点保护');
      return h.app.library.openBook(summary);
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    final bodyField = find.byKey(const ValueKey('chapter-body'));
    await tester.tap(bodyField);
    await tester.pump();
    expect(tester.widget<TextField>(bodyField).focusNode!.hasFocus, isTrue);

    // 非组词态点击切换按钮：侧栏切换但正文焦点不丢失。
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(tester.widget<TextField>(bodyField).focusNode!.hasFocus, isTrue);

    // 组词态点击切换按钮：不抢占焦点、不切换侧栏、组词态保留。
    const composing = TextEditingValue(
      text: '正在组词',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(h.app.editor.text.value, composing);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(tester.widget<TextField>(bodyField).focusNode!.hasFocus, isTrue);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '正在组词',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    await tester.pump();
    await finishWidget(tester, h);
  });
}
