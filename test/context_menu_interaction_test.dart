import 'dart:ui' show CheckedState;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/ui/context_menu.dart';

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

  testWidgets(
    'text scale 2 keeps context-menu rows sized and keyboard operable',
    (tester) async {
      String? chosen;
      await tester.pumpWidget(
        FluentApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Button(
              onPressed: () async {
                chosen = await showContextMenu(
                  context,
                  const Offset(80, 80),
                  const [MenuAction('scaled', '放大菜单项')],
                );
              },
              child: const Text('打开缩放菜单'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开缩放菜单'));
      await tester.pumpAndSettle();

      final row = find.byKey(const ValueKey('context-menu'));
      expect(tester.getSize(row).height, 46);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosen, 'scaled');
      expect(find.byKey(const ValueKey('context-menu')), findsNothing);
    },
  );
}
