import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/state/library_controller.dart';
import 'package:no_white_writer/ui/context_menu.dart';
import 'package:no_white_writer/ui/export_notice.dart';
import 'package:no_white_writer/ui/menu_surface.dart';
import 'package:no_white_writer/ui/settings/custom_theme_section.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';
import 'support/pointer.dart';

void expectBorderless(Button button) {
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

void expectLabelLeftAligned(WidgetTester tester, String label) {
  final text = find.text(label);
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  expect(boxes, hasLength(1));
  expect(paragraph.textAlign, TextAlign.start, reason: '$label 应左对齐');
  final paintedLeft = paragraph.localToGlobal(boxes.single.toRect().topLeft).dx;
  final row = find.ancestor(of: text, matching: find.byType(Button)).first;
  expect(
    paintedLeft,
    greaterThanOrEqualTo(tester.getRect(row).left + 26),
    reason: '$label 应在固定勾选槽后左对齐',
  );
}

void main() {
  for (final brightness in Brightness.values) {
    for (final dpi in [1.0, 1.25]) {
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
          expectLabelLeftAligned(tester, label);
        }
        expect(find.byIcon(FluentIcons.check_mark), findsOneWidget);
        expect(find.byIcon(FluentIcons.chevron_right), findsOneWidget);
        await tester.tap(find.text('更多操作'));
        await tester.pumpAndSettle();
        expectLabelLeftAligned(tester, '子菜单动作');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(choice, 'child');
        expect(find.byKey(const ValueKey('context-menu')), findsNothing);
        await finishWidget(tester, h);
      });
    }
  }

  for (final brightness in Brightness.values) {
    for (final width in [1280.0, 900.0]) {
      testWidgets('真实书架右键菜单无容器与项目描边 $brightness $width', (tester) async {
        final h = await widgetHarness(tester, width: width);
        await tester.runAsync(() => h.app.library.createBook('右键无框'));
        await tester.pumpWidget(
          FluentApp(
            theme: buildFluentTheme(AppThemeData.builtinFor(brightness)),
            home: shelfPage(app: h.app),
          ),
        );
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
        final box = tester.widget<Container>(menu).decoration! as BoxDecoration;
        expect(box.border, isNull);
        final buttons = tester.widgetList<Button>(
          find.descendant(of: menu, matching: find.byType(Button)),
        );
        for (final button in buttons) {
          expectBorderless(button);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(menu, findsNothing);
        // Existing keyboard entry must still work after pointer dismissal.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(menu, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      });

      testWidgets('真实卷章行去常态卡框且保留当前章与焦点 $brightness $width', (tester) async {
        final h = await widgetHarness(tester, width: width);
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
        if (width < 1200) {
          await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
          await tester.pumpAndSettle();
        }
        final volume = book.volumes.first, chapter = volume.chapters.first;
        final card = tester.widget<Container>(
          find.byKey(ValueKey('volume-${volume.id}')),
        );
        expect((card.decoration as BoxDecoration?)?.border, isNull);
        final select = tester.widget<Button>(
          find.byKey(ValueKey('select-chapter-${chapter.id}')),
        );
        expectBorderless(select);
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
    }
  }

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

  testWidgets('菜单打开后改变书架排序仍编辑原书 ID', (tester) async {
    final h = await widgetHarness(tester);
    final target = (await tester.runAsync(() async {
      final target = await h.app.library.createBook('Z-原菜单');
      await h.app.library.createBook('A-其他书');
      return target;
    }))!;
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.pumpAndSettle();
    await tapWithMouse(tester, find.byKey(ValueKey('book-menu-${target.id}')));
    await tester.pumpAndSettle();
    h.app.library.setSort(LibrarySort.title);
    await tester.pump();
    await tester.tap(find.text('编辑信息'));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('book-title-input')).evaluate().isNotEmpty,
    );
    expect(
      tester
          .widget<TextBox>(find.byKey(const ValueKey('book-title-input')))
          .controller!
          .text,
      'Z-原菜单',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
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

  for (final brightness in Brightness.values) {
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
          expectBorderless(button);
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
    await tester.tap(find.byKey(const ValueKey('settings-theme-manage')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('custom-theme-delete-${customTheme.id}')),
    );
    await tester.pumpAndSettle();
    final themeDeleteBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '删除'),
    );
    expectDangerStyle(themeDeleteBtn.style);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await finishWidget(tester, h);
  });

  for (final brightness in Brightness.values) {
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
}
