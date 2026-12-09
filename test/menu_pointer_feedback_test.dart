import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/ui/context_menu.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

Color rowFill(WidgetTester tester, Finder row) {
  final background = find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedContainer && widget.decoration is ShapeDecoration,
    ),
  );
  final painted = tester.widget<DecoratedBox>(
    find.descendant(of: background, matching: find.byType(DecoratedBox)).first,
  );
  return (painted.decoration as ShapeDecoration).color!;
}

void main() {
  setUp(() {
    final original = FocusManager.instance.highlightStrategy;
    addTearDown(() => FocusManager.instance.highlightStrategy = original);
  });

  testWidgets('首次鼠标移入独立于焦点高亮模式，连续移动保持稳定并在移出时清理', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    const rowKey = ValueKey('probe-menu-row');
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: Center(
          child: SizedBox(
            width: 220,
            child: AppMenuItem(key: rowKey, label: '第一项', onPressed: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(rowKey);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
    expect(rowFill(tester, row), AppThemeData.light.hoverSurface);

    for (var frame = 0; frame < 12; frame++) {
      await mouse.moveTo(
        tester.getCenter(row) + Offset(frame.isEven ? 2 : -2, 0),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        rowFill(tester, row),
        AppThemeData.light.hoverSurface,
        reason: '行内移动第 $frame 帧不应清除悬停底色',
      );
    }
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await tester.pumpAndSettle();
    expect(rowFill(tester, row), AppThemeData.light.hoverSurface);
    await mouse.moveTo(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(rowFill(tester, row), AppThemeData.light.menuSurface);
    await mouse.removePointer();
  });

  testWidgets('键盘焦点框切换保留同一个按钮 State，不重建指针目标', (tester) async {
    final keyboard = ValueNotifier(false);
    addTearDown(keyboard.dispose);
    await tester.pumpWidget(
      FluentApp(
        home: Center(
          child: SizedBox(
            width: 220,
            child: ValueListenableBuilder<bool>(
              valueListenable: keyboard,
              builder: (context, value, _) => AppMenuItem(
                label: '稳定菜单项',
                onPressed: () {},
                keyboardFocused: value,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.descendant(
      of: find.byType(AppMenuItem),
      matching: find.byType(HoverButton),
    );
    final originalState = tester.state(button);
    keyboard.value = true;
    await tester.pumpAndSettle();
    expect(tester.state(button), same(originalState));
    keyboard.value = false;
    await tester.pumpAndSettle();
    expect(tester.state(button), same(originalState));
  });

  testWidgets('悬停进出过渡的每帧亮度都在两端底色之间，不经过黑色闪帧', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    const rowKey = ValueKey('animated-menu-row');
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: Center(
          child: SizedBox(
            width: 220,
            child: AppMenuSurface(
              child: AppMenuItem(key: rowKey, label: '过渡检查', onPressed: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final surface = AppThemeData.light.menuSurface;
    final minimum = AppThemeData.light.hoverSurface.computeLuminance();
    final maximum = surface.computeLuminance();
    final row = find.byKey(rowKey);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    for (final inside in [true, false, true, false]) {
      await mouse.moveTo(inside ? tester.getCenter(row) : const Offset(5, 5));
      await tester.pump();
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        final painted = Color.alphaBlend(rowFill(tester, row), surface);
        expect(
          painted.computeLuminance(),
          inInclusiveRange(minimum - .001, maximum + .001),
          reason: 'inside=$inside frame=$frame 不应经过透明黑产生的暗色',
        );
      }
    }
    await mouse.removePointer();
  });

  testWidgets('右键菜单无须先敲键盘就能逐行高亮，禁用行保持无高亮', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: Builder(
          builder: (context) => Button(
            onPressed: () =>
                showContextMenu(context, const Offset(80, 80), const [
                  MenuAction('first', '菜单第一项'),
                  MenuAction('second', '菜单第二项'),
                  MenuAction('disabled', '禁用菜单项', enabled: false),
                ]),
            child: const Text('打开菜单'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();
    final rows = find.byType(AppMenuItem);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(20, 20));
    for (final index in [0, 1, 0, 1]) {
      await mouse.moveTo(tester.getCenter(rows.at(index)));
      await tester.pumpAndSettle();
      expect(rowFill(tester, rows.at(index)), AppThemeData.light.hoverSurface);
      expect(
        rowFill(tester, rows.at(1 - index)),
        AppThemeData.light.menuSurface,
      );
    }
    await mouse.moveTo(tester.getCenter(rows.at(2)));
    await tester.pumpAndSettle();
    expect(rowFill(tester, rows.at(2)), Colors.transparent);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await mouse.removePointer();
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);
  });
}
