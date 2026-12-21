import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/context_menu.dart';
import 'package:no_white_writer/ui/editor_keyboard_toolbar.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/fake_platform.dart';
import 'support/page_harness.dart';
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

  group('EditorKeyboardToolbar.insertSnippet 单元测试', () {
    test('在文本中间插入双引号时将光标精准落在引号之间', () {
      final TextEditingController controller = TextEditingController.fromValue(
        const TextEditingValue(
          text: '他说好',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      addTearDown(controller.dispose);

      final bool modified = EditorKeyboardToolbar.insertSnippet(
        controller,
        '“”',
        cursorOffsetFromEnd: 1,
      );

      expect(modified, isTrue);
      expect(controller.text, '他说“”好');
      expect(controller.selection, const TextSelection.collapsed(offset: 3));
    });

    test('存在非折叠选区时替换选中文本并定位光标', () {
      final TextEditingController controller = TextEditingController.fromValue(
        const TextEditingValue(
          text: '春风吹又生',
          selection: TextSelection(baseOffset: 2, extentOffset: 4),
        ),
      );
      addTearDown(controller.dispose);

      final bool modified = EditorKeyboardToolbar.insertSnippet(
        controller,
        '“”',
        cursorOffsetFromEnd: 1,
      );

      expect(modified, isTrue);
      expect(controller.text, '春风“”生');
      expect(controller.selection, const TextSelection.collapsed(offset: 3));
    });

    test('插入省略号与破折号时光标落在插入内容末尾，无效选区时追加到文末', () {
      final TextEditingController controller = TextEditingController(
        text: '雨停了',
      );
      addTearDown(controller.dispose);

      expect(EditorKeyboardToolbar.insertSnippet(controller, '……'), isTrue);
      expect(controller.text, '雨停了……');
      expect(controller.selection, const TextSelection.collapsed(offset: 5));

      expect(EditorKeyboardToolbar.insertSnippet(controller, '——'), isTrue);
      expect(controller.text, '雨停了……——');
      expect(controller.selection, const TextSelection.collapsed(offset: 7));
    });

    test('处于 IME 组词态时返回 false 且不改动文本与选区', () {
      const TextEditingValue composingValue = TextEditingValue(
        text: '窗外yu',
        selection: TextSelection.collapsed(offset: 4),
        composing: TextRange(start: 2, end: 4),
      );
      final TextEditingController controller = TextEditingController.fromValue(
        composingValue,
      );
      addTearDown(controller.dispose);

      final bool modified = EditorKeyboardToolbar.insertSnippet(
        controller,
        '“”',
        cursorOffsetFromEnd: 1,
      );

      expect(modified, isFalse);
      expect(controller.value, composingValue);
    });
  });

  testWidgets('移动端编辑器 (390x844) 键盘弹出时快捷条贴合键盘上方、插标点保焦点、组词禁用、撤销重做与切章重置、收起键盘', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    final BookIndex book = (await tester.runAsync(() async {
      final BookSummary summary = await h.app.library.createBook('键盘工具条书');
      final BookIndex opened = await h.app.library.openBook(summary);
      final Volume volume = opened.volumes.first;
      await h.app.library.structure.appendChapter(opened, volume, title: '第二章');
      await h.app.library.setVolumeExpanded(opened, volume.id, true);
      return opened;
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    // 键盘未弹出时不显示快捷条
    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);

    // 模拟 300px 软键盘弹出
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    final Finder toolbar = find.byKey(
      const ValueKey('editor-keyboard-toolbar'),
    );
    expect(toolbar, findsOneWidget);
    expect(tester.takeException(), isNull);

    // 快捷条紧贴软键盘上方 (844 - 300 = 544) 且高度 44dp、零溢出
    final Rect toolbarRect = tester.getRect(toolbar);
    expect(toolbarRect.left, closeTo(0, 0.5));
    expect(toolbarRect.right, closeTo(390, 0.5));
    expect(toolbarRect.bottom, closeTo(544, 0.5));
    expect(toolbarRect.height, closeTo(44, 0.5));

    // 聚焦正文并等待 UndoHistory 记录初始基线
    final Finder bodyFinder = find.byKey(const ValueKey('chapter-body'));
    await tester.tap(bodyFinder);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    // 插入双引号：落入引号中间且正文不丢焦点
    await tester.tap(find.byKey(const ValueKey('toolbar-insert-quotes')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);
    expect(h.app.editor.text.text, contains('“”'));
    final int quoteIndex = h.app.editor.text.text.indexOf('“”');
    expect(
      h.app.editor.text.selection,
      TextSelection.collapsed(offset: quoteIndex + 1),
    );

    // 移动光标到末尾并依次插入省略号、破折号、逗号、句号
    h.app.editor.text.selection = TextSelection.collapsed(
      offset: h.app.editor.text.text.length,
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('toolbar-insert-ellipsis')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(h.app.editor.text.text, endsWith('……'));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('toolbar-insert-dash')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(h.app.editor.text.text, endsWith('……——'));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('toolbar-insert-comma')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('toolbar-insert-period')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(h.app.editor.text.text, endsWith('……——，。'));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    expect(find.byKey(const ValueKey('toolbar-word-count')), findsOneWidget);

    // 撤销与重做：回退逗号与句号并重做恢复，同时保持焦点
    final String beforeUndo = h.app.editor.text.text;
    await tester.tap(find.byKey(const ValueKey('toolbar-undo')));
    await tester.pumpAndSettle();
    expect(h.app.editor.text.text, isNot(beforeUndo));
    expect(h.app.editor.text.text, endsWith('……——'));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('toolbar-redo')));
    await tester.pumpAndSettle();
    expect(h.app.editor.text.text, beforeUndo);
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);

    // 组词态下禁用快捷标点，点击不改正文
    final TextEditingValue composingValue = TextEditingValue(
      text: '${h.app.editor.text.text}ni',
      selection: TextSelection.collapsed(
        offset: h.app.editor.text.text.length + 2,
      ),
      composing: TextRange(
        start: h.app.editor.text.text.length,
        end: h.app.editor.text.text.length + 2,
      ),
    );
    h.app.editor.text.value = composingValue;
    await tester.pump();

    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('toolbar-insert-quotes')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-undo')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-redo')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('toolbar-insert-quotes')));
    await tester.pump();
    expect(h.app.editor.text.value, composingValue);

    // 退出组词态
    h.app.editor.text.value = TextEditingValue(
      text: beforeUndo,
      selection: TextSelection.collapsed(offset: beforeUndo.length),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // 聚焦标题时，正文标点与撤销按钮禁用（不误改正文），收起键盘按钮仍可用
    await tester.tap(find.byKey(const ValueKey('chapter-title')));
    await tester.pump();
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isFalse);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-undo')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('toolbar-hide-keyboard')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('toolbar-insert-quotes')));
    await tester.pump();
    expect(h.app.editor.text.text, beforeUndo);

    // 切换章节应重置撤销栈且不抛 disposed 异常；切章后聚焦正文仍不可撤销旧章，且新章编辑可正常撤销/重做
    final ChapterMeta secondChapter = book.volumes.first.chapters[1];
    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('select-chapter-${secondChapter.id}')),
    );
    await finishIo(
      tester,
      until: () =>
          h.app.editor.chapter?.id == secondChapter.id && editorReady(tester),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(bodyFinder);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-undo')))
          .onPressed,
      isNull,
    );

    // 在第二章插入标点后，重挂载的正文 UndoHistory 应正常记录并支持撤销与重做
    final String ch2Initial = h.app.editor.text.text;
    await tester.tap(find.byKey(const ValueKey('toolbar-insert-quotes')));
    await tester.pump(const Duration(milliseconds: 600));
    final String ch2Edited = h.app.editor.text.text;
    expect(ch2Edited, contains('“”'));
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-undo')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const ValueKey('toolbar-undo')));
    await tester.pumpAndSettle();
    expect(h.app.editor.text.text, ch2Initial);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('toolbar-redo')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const ValueKey('toolbar-redo')));
    await tester.pumpAndSettle();
    expect(h.app.editor.text.text, ch2Edited);

    // 点击收起键盘取消正文焦点
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isTrue);
    await tester.tap(find.byKey(const ValueKey('toolbar-hide-keyboard')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(bodyFinder).focusNode!.hasFocus, isFalse);
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });

  testWidgets('窄屏 (360x800) 在高字数与高字体缩放下五枚标点完整可见且零溢出', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 360, height: 800);
    final BookIndex book = (await tester.runAsync(() async {
      final BookSummary summary = await h.app.library.createBook('窄屏快捷条');
      return h.app.library.openBook(summary);
    }))!;

    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    h.app.editor.text.text = List<String>.filled(12, '字').join();
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('editor-keyboard-toolbar')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('toolbar-word-count')))
          .data,
      '12 字',
    );

    // 1.6x 系统缩放下快捷条内仍受 1.15x 限幅且零溢出；常规字数宽度下五枚标点完整落在分隔线左侧
    final Rect dividerRect = tester.getRect(
      find.byKey(const ValueKey('toolbar-divider')),
    );
    for (final String key in const <String>[
      'toolbar-insert-quotes',
      'toolbar-insert-ellipsis',
      'toolbar-insert-dash',
      'toolbar-insert-comma',
      'toolbar-insert-period',
    ]) {
      final Rect btnRect = tester.getRect(find.byKey(ValueKey(key)));
      expect(
        btnRect.right,
        lessThanOrEqualTo(dividerRect.left + 0.5),
        reason: '$key 在 360dp 下应完整位于分隔线左侧不被裁切',
      );
    }

    // 切至 1,234 字与 1.6x 缩放：Ahem 测试等宽字较宽时依赖横向滚动，零溢出且句号仍可达
    h.app.editor.text.text = List<String>.filled(1234, '字').join();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('toolbar-word-count')))
          .data,
      '1,234 字',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('toolbar-insert-period')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });

  testWidgets('移动端横屏 (844x390) 快捷条避让左右挖孔 SafeArea、隐藏右下状态胶囊且极窄剩余高度安全退让零溢出', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 844, height: 390);
    final BookIndex book = (await tester.runAsync(() async {
      final BookSummary summary = await h.app.library.createBook('横屏快捷条');
      return h.app.library.openBook(summary);
    }))!;

    tester.view.viewPadding = const FakeViewPadding(left: 44, right: 44);
    tester.view.padding = const FakeViewPadding(left: 44, right: 44);
    addTearDown(() {
      tester.view.resetViewPadding();
      tester.view.resetPadding();
    });

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    // 键盘未弹出时，横屏显示右下状态胶囊、不显示快捷条
    expect(find.byKey(const ValueKey('editor-compact-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);

    // 键盘弹出 180px：显示快捷条、隐藏右下状态胶囊、左右按钮避让 44px 刘海/挖孔
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('editor-compact-status')), findsNothing);
    final Finder toolbar = find.byKey(
      const ValueKey('editor-keyboard-toolbar'),
    );
    expect(toolbar, findsOneWidget);

    final Rect quotesRect = tester.getRect(
      find.byKey(const ValueKey('toolbar-insert-quotes')),
    );
    final Rect hideRect = tester.getRect(
      find.byKey(const ValueKey('toolbar-hide-keyboard')),
    );
    expect(quotesRect.left, greaterThanOrEqualTo(44.0));
    expect(hideRect.right, lessThanOrEqualTo(844.0 - 44.0));

    // 极窄分屏/横屏下剩余高度不足 44dp：安全省略快捷条且零 RenderFlex 溢出
    tester.view.viewInsets = const FakeViewPadding(bottom: 360);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });

  testWidgets('桌面视口 (1280x820) 编辑器永不渲染移动端键盘快捷条', (WidgetTester tester) async {
    final AppHarness h = await widgetHarness(tester, width: 1280, height: 820);
    final BookIndex book = (await tester.runAsync(() async {
      final BookSummary summary = await h.app.library.createBook('桌面无快捷条');
      return h.app.library.openBook(summary);
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);

    // 即便存在非零 viewInsets，桌面宽屏也不显示移动端快捷条
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });
}
