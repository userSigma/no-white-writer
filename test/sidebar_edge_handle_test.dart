import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/sidebar_edge_handle.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  for (final width in [1280.0, 900.0]) {
    testWidgets('编辑页取消顶栏侧栏按钮，改由侧栏右边缘居中窄短竖条触发 ($width)', (tester) async {
      final h = await widgetHarness(tester, width: width, height: 700);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('边缘触发器');
        return h.app.library.openBook(summary);
      }))!;

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: workspaceShell(app: h.app, initialBook: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));

      // 原顶栏左侧侧栏与返回按钮均已取消。
      expect(find.byKey(const ValueKey('toggle-sidebar')), findsNothing);
      expect(find.byKey(const ValueKey('open-chapter-pane')), findsNothing);
      expect(find.byKey(const ValueKey('close-chapter-pane')), findsNothing);
      expect(find.byKey(const ValueKey('back-to-shelf')), findsNothing);
      expect(find.byKey(const ValueKey('pane-back-to-shelf')), findsNothing);

      final handle = find.byKey(const ValueKey('sidebar-edge-handle'));
      final bar = find.byKey(const ValueKey('sidebar-edge-handle-bar'));
      final titleBar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(handle, findsOneWidget);
      expect(bar, findsOneWidget);

      // 触发器垂直居中于编辑内容区（顶栏以下至窗口底边）。
      final expectedCenterY = titleBar.bottom + (700 - titleBar.bottom) / 2;
      final handleRect = tester.getRect(handle);
      expect(handleRect.center.dy, closeTo(expectedCenterY, 1));
      expect(handleRect.width, SidebarEdgeHandle.hitWidth);
      expect(handleRect.height, SidebarEdgeHandle.hitHeight);

      // 常态为窄短竖条（宽 4、高 36）。
      final restBarSize = tester.getSize(bar);
      expect(restBarSize.width, 4);
      expect(restBarSize.height, 36);

      if (width >= 1200) {
        // 宽屏默认展开：紧贴侧栏右边缘（280px）。
        final paneRect = tester.getRect(
          find.byKey(const ValueKey('chapter-pane-frame')),
        );
        expect(handleRect.left, closeTo(paneRect.right, 0.5));
        expect(
          find.byKey(const ValueKey('editor-compact-status')),
          findsNothing,
        );

        // 悬停高亮加宽加长。
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(500, 300));
        await mouse.moveTo(handleRect.center);
        await tester.pumpAndSettle();
        expect(tester.getSize(bar).width, 5);
        expect(tester.getSize(bar).height, 44);
        await mouse.removePointer();
        await tester.pumpAndSettle();

        // 点击收起：触发器跟随滑至编辑区最左侧正中（x = 0），右下角出现轻量悬浮状态。
        await tester.tap(handle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final midLeft = tester.getRect(handle).left;
        expect(midLeft, greaterThan(0));
        expect(midLeft, lessThan(280));
        await tester.pumpAndSettle();

        expect(tester.getRect(handle).left, closeTo(0, 0.5));
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        final compact = find.byKey(const ValueKey('editor-compact-status'));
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

        // 再次点击展开：滑回 280px 且右下角悬浮状态隐藏。
        await tester.tap(handle);
        await tester.pumpAndSettle();
        expect(tester.getRect(handle).left, closeTo(280, 0.5));
        expect(compact, findsNothing);
      } else {
        // 窄屏默认收起：触发器位于左缘 x = 0，右下角显示紧凑状态。
        expect(handleRect.left, closeTo(0, 0.5));
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
        expect(
          find.byKey(const ValueKey('editor-compact-status')),
          findsOneWidget,
        );

        // 点击展开：滑至 240px 且紧贴侧栏右边缘。
        await tester.tap(handle);
        await tester.pumpAndSettle();
        final paneRect = tester.getRect(
          find.byKey(const ValueKey('chapter-pane-frame')),
        );
        expect(tester.getRect(handle).left, closeTo(paneRect.right, 0.5));
        expect(
          find.byKey(const ValueKey('editor-compact-status')),
          findsNothing,
        );

        // 再次点击收起：回到 x = 0。
        await tester.tap(handle);
        await tester.pumpAndSettle();
        expect(tester.getRect(handle).left, closeTo(0, 0.5));
        expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
      }

      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('侧栏边缘触发器支持键盘聚焦并响应 Enter/Space 切换', (tester) async {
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

    final handle = find.byKey(const ValueKey('sidebar-edge-handle'));
    final focus = Focus.of(
      tester.element(
        find.descendant(of: handle, matching: find.byType(GestureDetector)),
      ),
    );
    focus.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(tester.getRect(handle).left, closeTo(0, 0.5));

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    expect(tester.getRect(handle).left, closeTo(280, 0.5));
    await finishWidget(tester, h);
  });
}
