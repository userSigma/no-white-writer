import 'dart:ui' show CheckedState;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/ui/context_menu.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('子菜单延迟悬停打开并由左右方向键与 Escape 返回', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            onPressed: () =>
                showContextMenu(context, const Offset(80, 80), const [
                  MenuAction(
                    'parent',
                    '更多',
                    children: [
                      MenuAction('disabled', '不可用', enabled: false),
                      MenuAction('child', '可用子项'),
                    ],
                  ),
                ]),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final parent = find.text('更多');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(parent));
    await mouse.moveTo(tester.getCenter(parent));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('context-submenu-1')), findsNothing);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('可用子项'), findsOneWidget);
    expect(find.text('不可用'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('context-submenu-1')), findsNothing);
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);
  });

  testWidgets('键盘进入子菜单可跳过禁用项，Left 回父级，checked 语义暴露', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            onPressed: () =>
                showContextMenu(context, const Offset(80, 80), const [
                  MenuAction(
                    'parent',
                    '更多',
                    children: [
                      MenuAction('disabled', '不可用', enabled: false),
                      MenuAction('checked', '已勾选', checked: true),
                    ],
                  ),
                ], keyboardInvoked: true),
            child: const Text('键盘打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('键盘打开'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.byKey(const ValueKey('context-submenu-1')), findsOneWidget);
    final checkedData = tester
        .getSemantics(find.text('已勾选'))
        .getSemanticsData();
    expect(checkedData.flagsCollection.isChecked, CheckedState.isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.byKey(const ValueKey('context-submenu-1')), findsNothing);
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  for (final position in [
    Offset.zero,
    const Offset(599, 0),
    const Offset(0, 419),
    const Offset(599, 419),
  ]) {
    testWidgets('菜单四角 $position 跳禁用、Tab限域、末项滚动和焦点恢复', (tester) async {
      final h = await widgetHarness(tester, width: 600, height: 420);
      String? chosen;
      var background = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        FluentApp(
          home: Builder(
            builder: (context) => Column(
              children: [
                Button(
                  focusNode: focus,
                  onPressed: () async {
                    chosen = await showContextMenu(context, position, [
                      const MenuAction('disabled', '禁用', enabled: false),
                      for (int i = 1; i <= 20; i++) MenuAction('$i', '项目 $i'),
                    ]);
                  },
                  child: const Text('测试菜单'),
                ),
                Button(onPressed: () => background++, child: const Text('背景')),
              ],
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      await tester.tap(find.text('测试菜单'));
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('context-menu'));
      final rect = tester.getRect(menu);
      expect(rect.left, greaterThanOrEqualTo(8));
      expect(rect.right, lessThanOrEqualTo(592));
      expect(rect.bottom, lessThanOrEqualTo(412));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      for (int i = 0; i < 18; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      }
      await tester.pumpAndSettle();
      expect(find.text('项目 20').hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosen, '20');
      expect(background, 0);
      expect(focus.hasFocus, isTrue);
      await finishWidget(tester, h);
    });
  }

  testWidgets('菜单方向键跳过中间禁用项，全禁用安全取消且背景不接收首次点击', (tester) async {
    final h = await widgetHarness(tester);
    String? choice;
    var allDisabled = false;
    var background = 0;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Column(
            children: [
              Button(
                onPressed: () async {
                  choice = await showContextMenu(
                    context,
                    const Offset(100, 100),
                    [
                      MenuAction('a', '首项', enabled: !allDisabled),
                      const MenuAction('b', '不可用', enabled: false),
                      MenuAction('c', '末项', enabled: !allDisabled),
                    ],
                  );
                },
                child: const Text('测试开关'),
              ),
              Button(onPressed: () => background++, child: const Text('背景动作')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试开关'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(choice, 'c');
    allDisabled = true;
    await tester.tap(find.text('测试开关'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    // Deliberately hit the barrier at an underlying control's coordinates.
    await tester.tapAt(tester.getCenter(find.text('背景动作')));
    await tester.pumpAndSettle();
    expect(background, 0);
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('空菜单不创建无法操作的路由', (tester) async {
    final h = await widgetHarness(tester);
    var finished = false;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            onPressed: () async {
              await showContextMenu(context, Offset.zero, []);
              finished = true;
            },
            child: const Text('空菜单'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('空菜单'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('书架右键菜单 Escape 取消后 Shift+F10 键盘呼出仍可用', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.runAsync(() => h.app.library.createBook('右键无框'));
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('右键无框').first),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('context-menu'));
    expect(menu, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });
}
