import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';
import 'support/pointer.dart';

const _frameKey = ValueKey('sidebar-frame');
const _hostKey = ValueKey('chapter-pane-host');

Future<BookIndex> _openBook(WidgetTester tester, dynamic h) async {
  return (await tester.runAsync(() async {
    final summary = await h.app.library.createBook('动画');
    return h.app.library.openBook(summary);
  }))!;
}

Future<void> _pumpEditor(
  WidgetTester tester,
  dynamic h,
  BookIndex book, {
  Size size = const Size(1280, 820),
}) async {
  await tester.binding.setSurfaceSize(size);
  await tester.pump(); // 确保 MediaQuery 响应尺寸变化
  await tester.pumpWidget(
    FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      home: editorPage(app: h.app, book: book),
    ),
  );
  await finishIo(tester, until: () => editorReady(tester));
}

double _paneWidth(WidgetTester tester) =>
    tester.getRect(find.byKey(_frameKey, skipOffstage: false)).right;

/// 等待真实 IO 完成但只推进 1ms 一帧，避免顺手把 200ms 过渡跑完。
Future<void> _waitIo(WidgetTester tester, bool Function() done) async {
  for (int i = 0; i < 500 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue, reason: '等待条件成立');
}

void main() {
  testWidgets('宽屏 1280 推开式 264px 异色无阴影侧栏推动正文居中，窄屏 900 248px 浮层抽屉不移动正文', (
    tester,
  ) async {
    // 宽屏 1280：264px Push 侧栏 + troughSurfaceColor + 右发丝线 + 无阴影。
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      h.app.settings.setSidebarCollapsed(true);
      await _pumpEditor(tester, h, book, size: const Size(1280, 700));
      final title = find.byKey(const ValueKey('chapter-title'));
      final body = find.byKey(const ValueKey('chapter-body'));
      expect(tester.getRect(title).center.dx, closeTo(640, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(640, 0.5));

      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();

      final frame = find.byKey(const ValueKey('chapter-pane-frame'));
      final pane = tester.getRect(frame);
      final bar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(pane.width, 264);
      expect(pane.topLeft, bar.bottomLeft);
      expect(pane.bottom, 700);
      expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
      final decoration =
          tester.widget<Container>(frame).decoration! as BoxDecoration;
      expect(decoration.color, tabBarSurfaceColor(tester.element(frame)));
      expect(
        decoration.boxShadow == null || decoration.boxShadow!.isEmpty,
        isTrue,
      );
      expect(decoration.border, isNull);

      // 正文画布在 [264, 1280 - kPageFrameInset] 内居中 (center.dx == (264 + 1274) / 2 = 769)。
      final double openCenter = (264 + (1280 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(openCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(openCenter, 0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      expect(tester.getRect(title).center.dx, closeTo(640, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(640, 0.5));
      await finishWidget(tester, h);
    }

    // 窄屏 900：同样作为左侧圆角外框自然延伸，使用 tabBarSurfaceColor、无边框阴影与遮罩。
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      await _pumpEditor(tester, h, book, size: const Size(900, 700));
      final title = find.byKey(const ValueKey('chapter-title'));
      final body = find.byKey(const ValueKey('chapter-body'));
      final pageFrame = find.byKey(const ValueKey('app-page-frame'));
      expect(tester.getRect(pageFrame).left, kPageFrameInset);
      final double collapsedCenter =
          (kPageFrameInset + (900 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(collapsedCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(collapsedCenter, 0.5));
      final toggle = find.byKey(const ValueKey('sidebar-toggle'));
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final frame = find.byKey(const ValueKey('chapter-pane-frame'));
      expect(tester.getRect(frame).left, lessThan(0));
      expect(tester.getRect(frame).right, greaterThan(0));
      expect(tester.getRect(pageFrame).left, greaterThan(kPageFrameInset));
      expect(tester.getRect(pageFrame).left, lessThan(248));
      await tester.pumpAndSettle();
      final pane = tester.getRect(frame);
      final bar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(pane.width, 248);
      expect(pane.topLeft, bar.bottomLeft);
      expect(pane.bottom, 700);
      expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
      final decoration =
          tester.widget<Container>(frame).decoration! as BoxDecoration;
      expect(decoration.color, tabBarSurfaceColor(tester.element(frame)));
      expect(decoration.border, isNull);
      expect(
        decoration.boxShadow == null || decoration.boxShadow!.isEmpty,
        isTrue,
      );
      expect(tester.getRect(pageFrame).left, 248);
      final double openCenter = (248 + (900 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(openCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(openCenter, 0.5));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      expect(tester.getRect(pageFrame).left, kPageFrameInset);
      expect(tester.getRect(body).center.dx, closeTo(collapsedCenter, 0.5));
      await finishWidget(tester, h);
    }
  });

  testWidgets('折叠与展开是真实过渡：中间帧宽度介于两端，可反向，终态精确', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);

    expect(_paneWidth(tester), 264);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double middle = _paneWidth(tester);
    expect(middle, greaterThan(0));
    expect(middle, lessThan(264));

    // 反向：展开中再次点击，不得继续塌陷到 0。
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => !h.app.settings.settings.sidebarCollapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double reversed = _paneWidth(tester);
    expect(reversed, greaterThan(middle));

    await tester.pump(const Duration(milliseconds: 400));
    expect(_paneWidth(tester), 264);
    expect(h.app.settings.settings.sidebarCollapsed, isFalse);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    expect(h.app.settings.settings.sidebarCollapsed, isTrue);
    // 不是 84px 窄轨。
    expect(find.byKey(_frameKey, skipOffstage: false), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('减少动画时折叠立即到位，不播放中间帧', (tester) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    expect(_paneWidth(tester), 264);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await finishIo(
      tester,
      until: () => h.app.settings.settings.sidebarCollapsed,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(_paneWidth(tester), 0);
    await finishWidget(tester, h);
  });

  testWidgets('主页标签固定左上且收起可达，设置保留侧栏底部', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    await tester.pump();
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-button')), findsOneWidget);
    expect(find.text('导出本章'), findsNothing);
    expect(find.byKey(const ValueKey('open-chapter-pane')), findsNothing);
    expect(find.byKey(const ValueKey('toggle-sidebar')), findsNothing);

    final Rect homeTab = tester.getRect(find.byKey(const ValueKey('tab-home')));
    final Rect gear = tester.getRect(
      find.byKey(const ValueKey('settings-button')),
    );
    final Rect pane = tester.getRect(
      find.byKey(const ValueKey('sidebar-frame')),
    );
    expect(homeTab.left, greaterThanOrEqualTo(pane.left));
    expect(homeTab.center.dx, lessThan(pane.center.dx));
    final Rect bar = tester.getRect(
      find.byKey(const ValueKey('window-title-bar')),
    );
    expect(homeTab.top, greaterThanOrEqualTo(bar.top));
    expect(homeTab.bottom, lessThanOrEqualTo(bar.bottom));
    expect(homeTab.center.dy, closeTo(bar.center.dy, 2));
    expect(bar.bottom, lessThanOrEqualTo(pane.top));
    expect(gear.right, lessThanOrEqualTo(pane.right));
    expect(gear.left, greaterThanOrEqualTo(pane.left));
    expect(gear.center.dx, lessThan(pane.center.dx));
    expect(gear.bottom, inInclusiveRange(pane.bottom - 56, pane.bottom));

    expect(
      find.byKey(const ValueKey('editor-save-status'), skipOffstage: false),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('editor-compact-status')), findsOneWidget);
    // 目录与设置一起隐藏；左上主页标签保持可达。
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('tab-home')).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-button')), findsNothing);
    expect(find.byKey(const ValueKey('editor-compact-status')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('窄窗目录是同一实例的浮层：打开、Escape 关闭、草稿不丢', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book, size: const Size(900, 700));
    await tester.pump(); // 确保 UI 响应窗口尺寸变化
    expect(find.byKey(const ValueKey('sidebar-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('toggle-sidebar')), findsNothing);
    expect(find.byKey(_hostKey, skipOffstage: false), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    final Finder pane = find.byType(ChapterPane, skipOffstage: false);
    expect(pane, findsOneWidget);
    final Rect box = tester.getRect(pane);
    expect(box.width, lessThanOrEqualTo(900));
    expect(box.height, lessThanOrEqualTo(700));

    // 无内联编辑时，普通 Escape 收起侧栏。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('chapter-pane-frame')).evaluate().isEmpty,
    );
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(book.volumes.first.title, '未命名卷');

    // 重新打开：真实内联卷名草稿通过切换按钮收起时先提交，不丢字。
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    final volume = book.volumes.first;
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final input = find.byKey(ValueKey('volume-name-${volume.id}'));
    expect(input, findsOneWidget);
    await tester.enterText(input, '窄窗卷名');
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('chapter-pane-frame')).evaluate().isEmpty,
    );
    expect(book.volumes.first.title, '窄窗卷名');
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('宽窄往返不复制目录实例，也不自动改变折叠偏好', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    expect(find.byType(ChapterPane, skipOffstage: false), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pumpAndSettle();
    expect(find.byType(ChapterPane), findsOneWidget);
    expect(h.app.settings.settings.sidebarCollapsed, isFalse);

    await tester.binding.setSurfaceSize(const Size(1280, 820));
    await tester.pumpAndSettle();
    expect(find.byType(ChapterPane, skipOffstage: false), findsOneWidget);
    expect(_paneWidth(tester), 264);
    await finishWidget(tester, h);
  });

  testWidgets('1280 宽侧栏 264，80ms 中间帧，200ms 帧到位', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book, size: const Size(1280, 820));
    expect(_paneWidth(tester), 264);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final double at80 = _paneWidth(tester);
    expect(at80, greaterThan(0));
    expect(at80, lessThan(264));
    await tester.pump(const Duration(milliseconds: 120));
    expect(_paneWidth(tester), 0);
    await finishWidget(tester, h);
  });

  testWidgets('折叠后隐藏目录不可 Tab 到达，也不挡住正文点击', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    expect(
      tester
          .widget<Offstage>(
            find
                .ancestor(
                  of: find.byKey(_hostKey, skipOffstage: false),
                  matching: find.byType(Offstage),
                )
                .first,
          )
          .offstage,
      isTrue,
    );
    // 折叠区域的点击落在正文层，不会打开目录。
    await tester.tapAt(const Offset(60, 300));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
    expect(h.app.settings.settings.sidebarCollapsed, isTrue);
    // Tab 焦点不会进入隐藏目录。
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final BuildContext? focus = FocusManager.instance.primaryFocus?.context;
    if (focus != null) {
      bool inside = false;
      focus.visitAncestorElements((Element e) {
        if (e.widget.key == _hostKey) inside = true;
        return !inside;
      });
      expect(inside, isFalse, reason: '隐藏目录不得获得键盘焦点');
    }
    await finishWidget(tester, h);
  });

  testWidgets('折叠偏好落盘，重读为已折叠', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    await finishWidget(tester, h);

    // 用同一数据目录重新读设置，模拟重启后读盘。
    final loaded = (await tester.runAsync(h.app.settingsStore.load))!;
    expect(loaded.sidebarCollapsed, isTrue);
  });

  testWidgets('以已折叠偏好启动时第一帧就在 0，不播放收起动画', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    h.app.settings.setSidebarCollapsed(true);
    // 先落盘，避免测试拆卸时还有在途写入占用临时目录。
    await tester.runAsync(h.app.settings.flush);
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await tester.pump();
    expect(_paneWidth(tester), 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_paneWidth(tester), 0);
    // 首帧观察完再等待初始选择与 remember IO 结束，不能提前删除夹具根。
    await finishIo(tester, until: () => editorReady(tester));
    await finishWidget(tester, h);
  });

  testWidgets('响应式往返保留内联卷名草稿，不重建输入', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    final volume = book.volumes.first;
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final input = find.byKey(ValueKey('volume-name-${volume.id}'));
    await tester.enterText(input, '宽窄之间的草稿');

    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pump();
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    await tester.pump();
    final input2 = find.byKey(ValueKey('volume-name-${volume.id}'));
    expect(input2, findsOneWidget);
    expect(tester.widget<TextBox>(input2).controller!.text, '宽窄之间的草稿');
    // 提交草稿后收尾，避免拆卸时仍有在途写盘。
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await finishIo(tester);
    await finishWidget(tester, h);
  });

  testWidgets('标题或正文组词中折叠被拒绝，结束后可折叠', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    h.app.editor.title.value = const TextEditingValue(
      text: '组词中的标题',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 0, end: 3),
    );
    await tester.pump();
    expect(h.app.editor.isComposing, isTrue);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(h.app.settings.settings.sidebarCollapsed, isFalse);
    expect(_paneWidth(tester), 264);

    h.app.editor.title.value = const TextEditingValue(
      text: '组词中的标题',
      selection: TextSelection.collapsed(offset: 5),
    );
    await tester.pump();
    expect(h.app.editor.isComposing, isFalse);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    await finishWidget(tester, h);
  });

  testWidgets('内联草稿保存失败时折叠被拒，草稿仍在且可重试', (tester) async {
    final writer = _FailBookWriter();
    final h = await widgetHarness(tester, writer: writer);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);
    final volume = book.volumes.first;
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final input = find.byKey(ValueKey('volume-name-${volume.id}'));
    await tester.enterText(input, '写盘失败也要留住');
    writer.failing = true;
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await finishIo(tester);
    expect(h.app.settings.settings.sidebarCollapsed, isFalse);
    expect(find.byKey(ValueKey('volume-name-${volume.id}')), findsOneWidget);
    expect(
      tester
          .widget<TextBox>(find.byKey(ValueKey('volume-name-${volume.id}')))
          .controller!
          .text,
      '写盘失败也要留住',
    );

    writer.failing = false;
    // 用户修好写盘后，先让内联名字真正提交，再折叠。
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await finishIo(tester);
    expect(find.byKey(ValueKey('volume-name-${volume.id}')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    await finishWidget(tester, h);
  });
}

class _FailBookWriter extends AtomicFileWriter {
  bool failing = false;

  @override
  Future<void> writeAtomically(File file, String text) async {
    if (failing && file.path.endsWith('book.json')) {
      throw const FileSystemException('模拟写盘失败');
    }
    await super.writeAtomically(file, text);
  }
}
