import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  for (final width in [1280.0, 900.0]) {
    testWidgets('编辑页使用左上角 30x30 静谧切换按钮与 Ctrl+\\ 快捷键 ($width)', (tester) async {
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

      // 原顶栏左侧侧栏、返回按钮及旧竖条边缘手柄均已取消。
      expect(find.byKey(const ValueKey('toggle-sidebar')), findsNothing);
      expect(find.byKey(const ValueKey('open-chapter-pane')), findsNothing);
      expect(find.byKey(const ValueKey('close-chapter-pane')), findsNothing);
      expect(find.byKey(const ValueKey('back-to-shelf')), findsNothing);
      expect(find.byKey(const ValueKey('pane-back-to-shelf')), findsNothing);
      expect(find.byKey(const ValueKey('sidebar-edge-handle')), findsNothing);
      expect(
        find.byKey(const ValueKey('sidebar-edge-handle-bar')),
        findsNothing,
      );

      final toggle = find.byKey(const ValueKey('sidebar-toggle'));
      final titleBar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(toggle, findsOneWidget);

      final toggleRect = tester.getRect(toggle);
      expect(toggleRect.width, 30);
      expect(toggleRect.height, 30);
      expect(toggleRect.top, closeTo(titleBar.bottom + 12, 0.5));

      if (width >= 1200) {
        // 宽屏默认展开：侧栏为左侧延伸，位于正文画布左上角 (left == 264 + 12 = 276)。
        final paneRect = tester.getRect(
          find.byKey(const ValueKey('chapter-pane-frame')),
        );
        expect(paneRect.left, 0);
        expect(paneRect.width, 264);
        expect(toggleRect.left, closeTo(paneRect.right + 12, 0.5));
        final compact = find.byKey(const ValueKey('editor-compact-status'));
        expect(compact, findsOneWidget);
        final compactDecor =
            tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: compact,
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration;
        expect(compactDecor.borderRadius, BorderRadius.circular(6));

        // 悬停出现 hoverSurfaceColor 背景和正文色图标。
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(500, 300));
        await mouse.moveTo(toggleRect.center);
        await tester.pumpAndSettle();
        final box = tester.widget<AnimatedContainer>(
          find.descendant(of: toggle, matching: find.byType(AnimatedContainer)),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, hoverSurfaceColor(tester.element(toggle)));
        expect(decoration.borderRadius, BorderRadius.circular(6));
        await mouse.removePointer();
        await tester.pumpAndSettle();

        // 点击收起：画布占据全宽，按钮位于页面内 x = 12 (全局 18)，右下角圆角矩形状态常驻。
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(tester.getRect(toggle).left, closeTo(kPageFrameInset + 12, 0.5));
        expect(tester.getRect(toggle).top, closeTo(titleBar.bottom + 12, 0.5));
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        expect(compact, findsOneWidget);
        final compactRect = tester.getRect(compact);
        expect(compactRect.right, greaterThan(width - 40));
        expect(compactRect.bottom, greaterThan(700 - 40));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('window-title-bar')),
            matching: compact,
          ),
          findsNothing,
        );

        // Ctrl+\ 再次展开：回到 276px 且右下角状态仍在。
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(tester.getRect(toggle).left, closeTo(264 + 12, 0.5));
        expect(compact, findsOneWidget);

        // Ctrl+\ 再次收起。
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
      } else {
        // 窄屏默认收起：按钮位于左缘页面内 x = 12 (全局 18)，右下角显示圆角矩形状态。
        expect(toggleRect.left, closeTo(kPageFrameInset + 12, 0.5));
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        expect(
          find.byKey(const ValueKey('editor-compact-status')),
          findsOneWidget,
        );

        // 点击展开：窄屏同样按左侧圆角外框延伸展开 248px，无暗色遮罩。
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final paneRect = tester.getRect(
          find.byKey(const ValueKey('chapter-pane-frame')),
        );
        expect(paneRect.width, 248);
        expect(tester.getRect(toggle).left, closeTo(248 + 12, 0.5));
        expect(
          find.byKey(const ValueKey('chapter-pane-barrier')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('editor-compact-status')),
          findsOneWidget,
        );

        // Ctrl+\ 收起浮层抽屉。
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.backslash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        expect(tester.getRect(toggle).left, closeTo(kPageFrameInset + 12, 0.5));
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
    expect(tester.getRect(toggle).left, closeTo(kPageFrameInset + 12, 0.5));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    expect(tester.getRect(toggle).left, closeTo(264 + 12, 0.5));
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
