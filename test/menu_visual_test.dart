import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/context_menu.dart';
import 'package:no_white_writer/ui/export_notice.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/settings/custom_theme_section.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

Color _rowFill(WidgetTester tester, Finder row) {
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

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return (math.max(first, second) + .05) / (math.min(first, second) + .05);
}

void _expectBorderless(Button button) {
  for (final states in <Set<WidgetState>>[
    {},
    {WidgetState.hovered},
    {WidgetState.focused},
    {WidgetState.disabled},
    {WidgetState.pressed},
  ]) {
    final shape = button.style?.shape?.resolve(states);
    expect(shape, isA<RoundedRectangleBorder>());
    expect((shape! as RoundedRectangleBorder).side, BorderSide.none);
  }
}

void _expectLabelLeftAligned(
  WidgetTester tester,
  String label, {
  bool hasCheckSlot = true,
}) {
  final text = find.text(label);
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  expect(boxes, hasLength(1));
  expect(paragraph.textAlign, TextAlign.start, reason: '$label 应左对齐');
  final paintedLeft = paragraph.localToGlobal(boxes.single.toRect().topLeft).dx;
  final row = find.ancestor(of: text, matching: find.byType(Button)).first;
  final rowLeft = tester.getRect(row).left;
  if (hasCheckSlot) {
    expect(
      paintedLeft,
      greaterThanOrEqualTo(rowLeft + 24),
      reason: '$label 应在固定勾选槽后左对齐',
    );
  } else {
    expect(
      paintedLeft,
      inInclusiveRange(rowLeft + 8, rowLeft + 14),
      reason: '$label 无勾选槽时应紧凑左对齐',
    );
  }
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
    expect(_rowFill(tester, row), AppThemeData.light.hoverSurface);

    for (var frame = 0; frame < 12; frame++) {
      await mouse.moveTo(
        tester.getCenter(row) + Offset(frame.isEven ? 2 : -2, 0),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        _rowFill(tester, row),
        AppThemeData.light.hoverSurface,
        reason: '行内移动第 $frame 帧不应清除悬停底色',
      );
    }
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await tester.pumpAndSettle();
    expect(_rowFill(tester, row), AppThemeData.light.hoverSurface);
    await mouse.moveTo(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(_rowFill(tester, row), AppThemeData.light.menuSurface);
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
        final painted = Color.alphaBlend(_rowFill(tester, row), surface);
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
      expect(_rowFill(tester, rows.at(index)), AppThemeData.light.hoverSurface);
      expect(
        _rowFill(tester, rows.at(1 - index)),
        AppThemeData.light.menuSurface,
      );
    }
    await mouse.moveTo(tester.getCenter(rows.at(2)));
    await tester.pumpAndSettle();
    expect(_rowFill(tester, rows.at(2)), Colors.transparent);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await mouse.removePointer();
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);
  });

  for (final (brightness, dpi) in [
    (Brightness.light, 1.0),
    (Brightness.dark, 1.25),
  ]) {
    testWidgets('菜单文字左对齐 $brightness DPI $dpi', (tester) async {
      final h = await widgetHarness(tester);
      tester.view.devicePixelRatio = dpi;
      String? choice;
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.builtinFor(brightness)),
          home: Builder(
            builder: (context) => Button(
              onPressed: () async {
                choice = await showContextMenu(
                  context,
                  const Offset(100, 100),
                  const [
                    MenuAction('rename', '重命名章'),
                    MenuAction('move', '移动'),
                    MenuAction('export', '导出本章'),
                    MenuAction('delete', '删除章'),
                    MenuAction('checked', '已选项目', checked: true),
                    MenuAction('disabled', '禁用项目', enabled: false),
                    MenuAction(
                      'parent',
                      '更多操作',
                      children: [MenuAction('child', '子菜单动作')],
                    ),
                  ],
                );
              },
              child: const Text('打开菜单'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开菜单'));
      await tester.pumpAndSettle();
      for (final label in [
        '重命名章',
        '移动',
        '导出本章',
        '删除章',
        '已选项目',
        '禁用项目',
        '更多操作',
      ]) {
        _expectLabelLeftAligned(tester, label);
      }
      expect(find.byIcon(FluentIcons.check_mark), findsOneWidget);
      expect(find.byIcon(FluentIcons.chevron_right), findsOneWidget);
      await tester.tap(find.text('更多操作'));
      await tester.pumpAndSettle();
      _expectLabelLeftAligned(tester, '子菜单动作', hasCheckSlot: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(choice, 'child');
      expect(find.byKey(const ValueKey('context-menu')), findsNothing);
      await finishWidget(tester, h);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('真实卷章行去常态卡框且保留当前章与焦点 $brightness 1280.0', (tester) async {
      final h = await widgetHarness(tester, width: 1280);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('平面目录');
        final book = await h.app.library.openBook(summary);
        await h.app.library.setVolumeExpanded(
          book,
          book.volumes.first.id,
          true,
        );
        return book;
      }))!;
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.builtinFor(brightness)),
          home: editorPage(app: h.app, book: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));
      final volume = book.volumes.first, chapter = volume.chapters.first;
      final card = tester.widget<Container>(
        find.byKey(ValueKey('volume-${volume.id}')),
      );
      expect((card.decoration as BoxDecoration?)?.border, isNull);
      final select = tester.widget<Button>(
        find.byKey(ValueKey('select-chapter-${chapter.id}')),
      );
      _expectBorderless(select);
      final row = tester.widget<Container>(
        find.byKey(ValueKey('chapter-row-${chapter.id}')),
      );
      final rowDeco = row.decoration as BoxDecoration?;
      expect(rowDeco?.color, isNotNull);
      expect(rowDeco?.borderRadius, BorderRadius.circular(6));
      await tapWithMouse(
        tester,
        find.byKey(ValueKey('chapter-menu-${chapter.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('重命名章'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });

    testWidgets(
      'AppMenuSurface 采用 8px 圆角和 1px 发丝描边，菜单项保持 5px 无描边 $brightness',
      (tester) async {
        final h = await widgetHarness(tester);
        await tester.pumpWidget(
          FluentApp(
            theme: buildFluentTheme(AppThemeData.builtinFor(brightness)),
            home: Builder(
              builder: (context) => Button(
                onPressed: () =>
                    showContextMenu(context, const Offset(100, 100), const [
                      MenuAction('rename', '重命名'),
                      MenuAction('delete', '删除', destructive: true),
                    ]),
                child: const Text('打开面板'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开面板'));
        await tester.pumpAndSettle();

        final surfaceFinder = find.byType(AppMenuSurface);
        expect(surfaceFinder, findsOneWidget);
        final outerContainer = tester.widget<Container>(
          find
              .descendant(of: surfaceFinder, matching: find.byType(Container))
              .first,
        );
        final outerDeco = outerContainer.decoration! as BoxDecoration;
        final ctx = tester.element(surfaceFinder);
        expect(outerDeco.color, menuSurfaceColor(ctx));
        expect(outerDeco.borderRadius, BorderRadius.circular(8));
        expect(outerDeco.border, Border.all(color: hairlineColor(ctx)));
        expect(outerDeco.boxShadow, hasLength(2));

        final innerMenu = find.byKey(const ValueKey('context-menu'));
        final innerDeco =
            tester.widget<Container>(innerMenu).decoration! as BoxDecoration;
        expect(innerDeco.border, isNull);

        final buttons = tester.widgetList<Button>(
          find.descendant(of: innerMenu, matching: find.byType(Button)),
        );
        expect(buttons, isNotEmpty);
        for (final button in buttons) {
          _expectBorderless(button);
          final shape =
              button.style?.shape?.resolve({}) as RoundedRectangleBorder;
          expect(
            shape.borderRadius,
            const BorderRadius.all(Radius.circular(5)),
          );
        }

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      },
    );

    testWidgets('showExportNotice 路径使用 6px 内嵌预览框且打开失败呈危险色 $brightness', (
      tester,
    ) async {
      final h = await widgetHarness(tester);
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.builtinFor(brightness)),
          home: Builder(
            builder: (context) => Button(
              onPressed: () => showExportNotice(
                context,
                title: '导出成功',
                message: '已导出至：',
                filePath: 'C:/exports/demo.txt',
                openDirectory: (_) => Future.error('dir missing'),
              ),
              child: const Text('打开导出弹窗'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开导出弹窗'));
      await tester.pumpAndSettle();

      final boxFinder = find.byKey(const ValueKey('export-result-path-box'));
      expect(boxFinder, findsOneWidget);
      expect(
        find.descendant(
          of: boxFinder,
          matching: find.byKey(const ValueKey('export-result-path')),
        ),
        findsOneWidget,
      );
      final boxDeco =
          tester.widget<Container>(boxFinder).decoration! as BoxDecoration;
      final ctx = tester.element(boxFinder);
      expect(boxDeco.color, paperOrInk(ctx));
      expect(boxDeco.borderRadius, BorderRadius.circular(6));
      expect(boxDeco.border, Border.all(color: hairlineColor(ctx)));

      await tester.tap(find.byKey(const ValueKey('export-open-directory')));
      await tester.pumpAndSettle();
      final errFinder = find.byKey(const ValueKey('export-open-error'));
      expect(errFinder, findsOneWidget);
      expect(tester.widget<Text>(errFinder).style?.color, dangerColor(ctx));

      await tester.tap(find.byKey(const ValueKey('export-close')));
      await tester.pumpAndSettle();
      await finishWidget(tester, h);
    });
  }

  testWidgets('dangerFilledButtonStyle 与书籍/卷章/自定义主题删除确认按钮使用朱膘红样式', (
    tester,
  ) async {
    void expectDangerStyle(ButtonStyle? style) {
      expect(style, isNotNull);
      expect(style!.backgroundColor?.resolve({}), AppColors.danger);
      expect(
        style.backgroundColor?.resolve({WidgetState.hovered}),
        const Color(0xFFCE4739),
      );
      expect(
        style.backgroundColor?.resolve({WidgetState.pressed}),
        AppColors.dangerPressed,
      );
      expect(
        style.backgroundColor?.resolve({WidgetState.disabled}),
        AppColors.danger.withValues(alpha: 0.45),
      );
      expect(style.foregroundColor?.resolve({}), Colors.white);
    }

    expectDangerStyle(dangerFilledButtonStyle());

    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('删除确认色'),
    ))!;
    final book = (await tester.runAsync(
      () => h.app.library.openBook(summary),
    ))!;
    final volume = book.volumes.first;
    final chapter = volume.chapters.first;
    await tester.runAsync(
      () => h.app.library.setVolumeExpanded(book, volume.id, true),
    );
    final customTheme = h.app.settings.addCustomTheme(
      background: 0xFFFAF9F5,
      accent: 0xFF006D87,
      name: '待删主题',
    )!;

    // 1. 书架删除作品确认框
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app),
      ),
    );
    await tester.pumpAndSettle();
    await tapWithMouse(tester, find.byKey(ValueKey('book-menu-${summary.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    final bookDeleteBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    expectDangerStyle(bookDeleteBtn.style);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 2. 编辑器卷与章删除确认框
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除卷'));
    await tester.pumpAndSettle();
    final volumeDeleteBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    expectDangerStyle(volumeDeleteBtn.style);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tapWithMouse(
      tester,
      find.byKey(ValueKey('chapter-menu-${chapter.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除章'));
    await tester.pumpAndSettle();
    final chapterDeleteBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    expectDangerStyle(chapterDeleteBtn.style);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 3. 自定义主题删除确认框
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: ScaffoldPage(
          content: CustomThemeSection(
            settings: h.app.settings,
            blocked: false,
            onModalChanged: (_) {},
            notice: (_, {error = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('custom-theme-menu-${customTheme.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    final themeDeleteBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    expectDangerStyle(themeDeleteBtn.style);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await finishWidget(tester, h);
  });

  testWidgets('自定义中灰主题的删除菜单在所有交互底色上保持可读', (tester) async {
    final h = await widgetHarness(tester);
    final theme = h.app.settings.addCustomTheme(
      background: 0xFFAAAAAA,
      accent: 0xFF8C3A2B,
      name: '菜单对比度',
    )!;
    h.app.settings.setThemeMode('custom:${theme.id}');
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: Center(
          child: SizedBox(
            width: 240,
            child: AppMenuSurface(
              child: AppMenuItem(
                label: '删除',
                destructive: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final buttonFinder = find.ancestor(
      of: find.text('删除'),
      matching: find.byType(Button),
    );
    final button = tester.widget<Button>(buttonFinder);
    final fg = button.style!.foregroundColor!.resolve({});
    final derived = appThemeOf(tester.element(buttonFinder));
    for (final background in [
      derived.menuSurface,
      derived.hoverSurface,
      derived.activeSurface,
    ]) {
      expect(_contrast(fg!, background), greaterThanOrEqualTo(4.5));
    }
    await finishWidget(tester, h);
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
      expect(tester.getSize(row).height, 40);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(chosen, 'scaled');
      expect(find.byKey(const ValueKey('context-menu')), findsNothing);
    },
  );

  testWidgets('选项菜单整体缩小且字号减小，宽度随文字长度自适应并缩窄左右间距', (tester) async {
    Future<double> openAndMeasureWidth(List<MenuAction> actions) async {
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.light),
          home: Builder(
            builder: (context) => Button(
              onPressed: () =>
                  showContextMenu(context, const Offset(40, 40), actions),
              child: const Text('打开自适应菜单'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开自适应菜单'));
      await tester.pumpAndSettle();
      return tester.getSize(find.byKey(const ValueKey('context-menu'))).width;
    }

    final shortWidth = await openAndMeasureWidth(const [
      MenuAction('edit', '编辑'),
      MenuAction('delete', '删除', destructive: true),
    ]);
    final shortPanel = find.byKey(const ValueKey('context-menu'));
    expect(
      tester.getSize(find.byType(AppMenuItem).first).height,
      kAppMenuRowHeightTestExpected,
    );
    final shortLabel = tester.widget<Text>(find.text('编辑'));
    expect(shortLabel.style?.fontSize, kAppMenuFontSize);
    expect(shortWidth, lessThan(130));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    final longWidth = await openAndMeasureWidth(const [
      MenuAction('long', '这是一个较长的菜单选项名称测试'),
      MenuAction('sub', '展开子菜单', children: [MenuAction('child', '子项')]),
    ]);
    expect(shortPanel, findsOneWidget);
    expect(longWidth, greaterThan(shortWidth + 40));
    final longParagraph = tester.renderObject<RenderParagraph>(
      find.text('这是一个较长的菜单选项名称测试'),
    );
    expect(longParagraph.didExceedMaxLines, isFalse);
    final chevronRect = tester.getRect(find.byIcon(FluentIcons.chevron_right));
    final subLabelParagraph = tester.renderObject<RenderParagraph>(
      find.text('展开子菜单'),
    );
    final subBoxes = subLabelParagraph.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
    final subTextRight = subLabelParagraph
        .localToGlobal(subBoxes.single.toRect().topRight)
        .dx;
    expect(
      chevronRect.left - subTextRight,
      lessThanOrEqualTo(
        longWidth -
            kAppMenuRowHorizontalPadding * 2 -
            subBoxes.single.toRect().width,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });
}

const double kAppMenuRowHeightTestExpected = 30;
