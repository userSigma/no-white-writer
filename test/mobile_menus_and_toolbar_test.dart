import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/context_menu.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/fake_platform.dart';
import 'support/widget_harness.dart';

void _setViewport(WidgetTester tester, double width, double height) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = Size(width, height);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<AppHarness> _mobileHarness(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  final AppHarness h = await widgetHarness(
    tester,
    width: width,
    height: height,
  );
  final FakePlatformServices platform = h.app.platform as FakePlatformServices;
  platform
    ..isMobile = true
    ..supportsCustomTitleBar = false;
  return h;
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('settings-button')));
  await finishIo(
    tester,
    until: () =>
        find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '紧凑视口 (390x844) showContextMenu 渲染底部面板、48dp 触控行高、二级子菜单钻取与禁用/危险态',
    (WidgetTester tester) async {
      _setViewport(tester, 390, 844);
      String? result = 'unset';
      late BuildContext hostContext;

      await tester.pumpWidget(
        FluentApp(
          home: Builder(
            builder: (BuildContext context) {
              hostContext = context;
              return Center(
                child: Button(
                  key: const ValueKey('open-sheet'),
                  onPressed: () async {
                    result = await showContextMenu(
                      context,
                      const Offset(120, 240),
                      const <MenuAction>[
                        MenuAction('rename', '重命名'),
                        MenuAction('pin', '已固定', checked: true),
                        MenuAction('disabled', '不可用项', enabled: false),
                        MenuAction(
                          'export',
                          '导出',
                          children: <MenuAction>[
                            MenuAction('export-txt', 'TXT (.txt)'),
                            MenuAction('export-epub', 'EPUB (.epub)'),
                          ],
                        ),
                        MenuAction('delete', '删除', destructive: true),
                      ],
                    );
                  },
                  child: const Text('打开菜单'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-sheet')));
      await tester.pumpAndSettle();

      // 紧凑视口渲染底部操作面板，不渲染桌面上下文菜单树
      final Finder sheet = find.byKey(const ValueKey('mobile-action-sheet'));
      expect(sheet, findsOneWidget);
      expect(find.byKey(const ValueKey('context-menu-tree')), findsNothing);
      expect(find.byKey(const ValueKey('mobile-sheet-back')), findsNothing);

      // 底部对齐且全宽
      final Rect sheetRect = tester.getRect(sheet);
      expect(sheetRect.left, closeTo(0, 0.5));
      expect(sheetRect.right, closeTo(390, 0.5));
      expect(sheetRect.bottom, closeTo(844, 0.5));

      // 每个菜单项行高 >= 48dp
      for (final String label in const <String>[
        '重命名',
        '已固定',
        '不可用项',
        '导出',
        '删除',
      ]) {
        final Finder row = find
            .ancestor(of: find.text(label), matching: find.byType(Button))
            .first;
        expect(
          tester.getSize(row).height,
          greaterThanOrEqualTo(48.0),
          reason: '$label 行高应 >= 48dp',
        );
      }

      // 危险项使用 dangerColor，禁用项使用 hintTextColor 且点击不关闭面板
      final Text deleteText = tester.widget<Text>(find.text('删除'));
      expect(deleteText.style?.color, dangerColor(hostContext));

      // 勾选项显示勾选图标
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mobile-sheet-item-pin')),
          matching: find.byIcon(FluentIcons.check_mark),
        ),
        findsOneWidget,
      );

      final Text disabledText = tester.widget<Text>(find.text('不可用项'));
      expect(disabledText.style?.color, hintTextColor(hostContext));

      await tester.tap(find.text('不可用项'));
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(result, 'unset');

      // 点击「导出」进入二级子菜单，显示返回按钮与子项
      await tester.tap(find.text('导出'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mobile-sheet-back')), findsOneWidget);
      expect(find.text('TXT (.txt)'), findsOneWidget);
      expect(find.text('EPUB (.epub)'), findsOneWidget);
      expect(find.text('重命名'), findsNothing);

      // 子菜单行高也 >= 48dp
      for (final String label in const <String>['TXT (.txt)', 'EPUB (.epub)']) {
        final Finder row = find
            .ancestor(of: find.text(label), matching: find.byType(Button))
            .first;
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48.0));
      }

      // 点击返回按钮回到根层级
      await tester.tap(find.byKey(const ValueKey('mobile-sheet-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mobile-sheet-back')), findsNothing);
      expect(find.text('重命名'), findsOneWidget);
      expect(find.text('TXT (.txt)'), findsNothing);

      // 再次钻取并点击子项 'export-txt' -> 关闭面板并返回 'export-txt'
      await tester.tap(find.text('导出'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TXT (.txt)'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(result, 'export-txt');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('紧凑视口底部面板二级子菜单支持系统返回与 Escape 分级退出，点击外部遮罩直接关闭', (
    WidgetTester tester,
  ) async {
    _setViewport(tester, 390, 844);
    String? result = 'unset';

    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (BuildContext context) => Center(
            child: Button(
              key: const ValueKey('open-sheet'),
              onPressed: () async {
                result = await showContextMenu(
                  context,
                  const Offset(100, 100),
                  const <MenuAction>[
                    MenuAction('edit', '编辑'),
                    MenuAction(
                      'export',
                      '导出',
                      children: <MenuAction>[
                        MenuAction('export-txt', 'TXT (.txt)'),
                        MenuAction('export-epub', 'EPUB (.epub)'),
                      ],
                    ),
                  ],
                );
              },
              child: const Text('打开菜单'),
            ),
          ),
        ),
      ),
    );

    // 1. 系统返回 (Navigator.maybePop): 子菜单先回根层级，再按一次关闭并返回 null
    await tester.tap(find.byKey(const ValueKey('open-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-sheet-back')), findsOneWidget);

    await Navigator.maybePop(
      tester.element(find.byKey(const ValueKey('mobile-action-sheet'))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-sheet-back')), findsNothing);
    expect(find.text('编辑'), findsOneWidget);
    expect(result, 'unset');

    await Navigator.maybePop(
      tester.element(find.byKey(const ValueKey('mobile-action-sheet'))),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsNothing);
    expect(result, isNull);

    // 2. Escape 键: 子菜单先回根层级，再按一次关闭并返回 null
    result = 'unset';
    await tester.tap(find.byKey(const ValueKey('open-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-sheet-back')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-sheet-back')), findsNothing);
    expect(result, 'unset');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsNothing);
    expect(result, isNull);

    // 3. 在二级子菜单中点击外部遮罩: 一次点击直接关闭整个面板并返回 null
    result = 'unset';
    await tester.tap(find.byKey(const ValueKey('open-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-sheet-back')), findsOneWidget);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsNothing);
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('紧凑视口底部面板长菜单可滚动到底部并选中第 20 项', (WidgetTester tester) async {
    _setViewport(tester, 390, 500);
    String? result = 'unset';

    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (BuildContext context) => Center(
            child: Button(
              key: const ValueKey('open-long-sheet'),
              onPressed: () async {
                result = await showContextMenu(
                  context,
                  const Offset(50, 50),
                  <MenuAction>[
                    for (int i = 1; i <= 20; i++)
                      MenuAction('item-$i', '菜单项 $i'),
                  ],
                );
              },
              child: const Text('打开长菜单'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-long-sheet')));
    await tester.pumpAndSettle();

    final Finder sheet = find.byKey(const ValueKey('mobile-action-sheet'));
    expect(sheet, findsOneWidget);
    expect(tester.getSize(sheet).height, lessThanOrEqualTo(500 * 0.72 + 0.5));
    expect(tester.takeException(), isNull);

    // 向下滚动到底部并点击「菜单项 20」
    final Finder scrollable = find.descendant(
      of: sheet,
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('菜单项 20'),
      200,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('菜单项 20'));
    await tester.pumpAndSettle();

    expect(sheet, findsNothing);
    expect(result, 'item-20');
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面视口 (1280x820) showContextMenu 保持 context-menu-tree 不变', (
    WidgetTester tester,
  ) async {
    _setViewport(tester, 1280, 820);

    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (BuildContext context) => Center(
            child: Button(
              key: const ValueKey('open-menu'),
              onPressed: () => showContextMenu(
                context,
                const Offset(120, 120),
                const <MenuAction>[MenuAction('edit', '编辑')],
              ),
              child: const Text('打开菜单'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('context-menu-tree')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-action-sheet')), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu-tree')), findsNothing);
  });

  for (final Size size in const <Size>[Size(360, 800), Size(390, 844)]) {
    testWidgets(
      '紧凑视口 (${size.width.toInt()}x${size.height.toInt()}) 设置页全屏铺满、四分类切换零溢出、关闭与返回键落盘退出',
      (WidgetTester tester) async {
        final AppHarness h = await _mobileHarness(
          tester,
          width: size.width,
          height: size.height,
        );

        await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
        await finishIo(tester);
        await tester.pumpAndSettle();

        await _openSettings(tester);

        // 全屏铺满整个视口，无居中弹窗留白
        final Finder menu = find.byKey(const ValueKey('settings-menu'));
        expect(menu, findsOneWidget);
        expect(find.byType(ContentDialog), findsNothing);
        final Rect menuRect = tester.getRect(menu);
        expect(menuRect.left, closeTo(0, 0.5));
        expect(menuRect.top, closeTo(0, 0.5));
        expect(menuRect.right, closeTo(size.width, 0.5));
        expect(menuRect.bottom, closeTo(size.height, 0.5));

        // 关闭按钮触控尺寸 >= 48x48
        final Finder close = find.byKey(const ValueKey('settings-close'));
        expect(close.hitTestable(), findsOneWidget);
        final Size closeSize = tester.getSize(close);
        expect(closeSize.width, greaterThanOrEqualTo(48.0));
        expect(closeSize.height, greaterThanOrEqualTo(48.0));

        // 水平分类条位于内容区上方
        final Rect navRect = tester.getRect(
          find.byKey(const ValueKey('settings-categories')),
        );
        final Rect contentRect = tester.getRect(
          find.byKey(const ValueKey('settings-category-content')),
        );
        expect(navRect.bottom, lessThanOrEqualTo(contentRect.top));

        // 依次切换四个分类：外观 / 编辑器 / 文件 / 关于，均零溢出
        for (final String category in const <String>[
          'appearance',
          'editor',
          'files',
          'about',
        ]) {
          final Finder pill = find.byKey(
            ValueKey('settings-category-$category'),
          );
          await tester.ensureVisible(pill);
          await tester.pumpAndSettle();
          expect(tester.getSize(pill).height, greaterThanOrEqualTo(40.0));
          await tester.tap(pill);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'category=$category');
        }

        // 修改设置后点关闭按钮 -> 落盘并关闭
        h.app.settings.setFontSize(22);
        await tester.tap(close);
        await finishIo(tester);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
        expect((await tester.runAsync(h.app.settingsStore.load))!.fontSize, 22);

        // 再次打开，修改设置后触发 Android 系统返回 (Navigator.maybePop) -> 落盘并关闭
        await _openSettings(tester);
        h.app.settings.setFontSize(24);
        await Navigator.maybePop(
          tester.element(find.byKey(const ValueKey('settings-menu'))),
        );
        await finishIo(tester);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
        expect((await tester.runAsync(h.app.settingsStore.load))!.fontSize, 24);
        expect(tester.takeException(), isNull);

        await finishWidget(tester, h);
      },
    );
  }

  testWidgets('设置页打开期间横竖屏旋转跨越 600dp (390x844 <-> 844x390) 平滑切换且支持遮罩关闭', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(tester);
    await tester.pumpAndSettle();

    await _openSettings(tester);
    expect(find.byType(ContentDialog), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-desktop-backdrop')),
      findsNothing,
    );

    // 旋转至横屏 844x390 (>= 600dp) -> 切换为带遮罩的居中 ContentDialog
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-desktop-backdrop')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    // 再旋转回竖屏 390x844 (< 600dp) -> 恢复全屏紧凑设置页
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-desktop-backdrop')),
      findsNothing,
    );
    final Rect compactRect = tester.getRect(
      find.byKey(const ValueKey('settings-menu')),
    );
    expect(compactRect.width, closeTo(390, 0.5));
    expect(compactRect.height, closeTo(844, 0.5));

    // 再切回横屏并点击弹窗外遮罩 -> 通过 requestClose 关闭
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(8, 8));
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });

  testWidgets('桌面视口 (1280x820) 设置页保持居中 ContentDialog (800px)、双栏布局及遮罩关闭', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await widgetHarness(tester, width: 1280, height: 820);

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(tester);
    await tester.pumpAndSettle();

    await _openSettings(tester);

    expect(find.byType(ContentDialog), findsOneWidget);
    final Finder surface = find
        .descendant(
          of: find.byKey(const ValueKey('settings-menu')),
          matching: find.byType(Container),
        )
        .first;
    final Rect menuRect = tester.getRect(surface);
    expect(menuRect.width, lessThanOrEqualTo(800));
    expect(menuRect.left, greaterThan(0));
    expect(menuRect.right, lessThan(1280));

    final Rect navRect = tester.getRect(
      find.byKey(const ValueKey('settings-categories')),
    );
    final Rect contentRect = tester.getRect(
      find.byKey(const ValueKey('settings-category-content')),
    );
    expect(navRect.right, lessThan(contentRect.left));

    // 点击卡片内部空白处不误关弹窗
    await tester.tapAt(menuRect.topLeft + const Offset(36, 26));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);

    // 点击弹窗外遮罩关闭弹窗
    await tester.tapAt(const Offset(10, 10));
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-menu')), findsNothing);

    await finishWidget(tester, h);
  });
}
