import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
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
  tester.view.physicalSize = size;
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

Future<AppHarness> _workspace(WidgetTester tester, double width) async {
  final h = await widgetHarness(tester, width: width);
  final book = (await tester.runAsync(() async {
    final summary = await h.app.library.createBook('侧栏底部验收');
    final book = await h.app.library.openBook(summary);
    await h.app.editor.open(
      inBook: book,
      inVolume: book.volumes.first,
      inChapter: book.allChapters.single,
    );
    return book;
  }))!;
  await tester.pumpWidget(
    FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      home: workspaceShell(app: h.app, initialBook: book),
    ),
  );
  await finishIo(tester, until: () => editorReady(tester));
  return h;
}

void main() {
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
    // 默认展开往返
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      await _pumpEditor(tester, h, book);
      expect(find.byType(ChapterPane, skipOffstage: false), findsOneWidget);

      tester.view.physicalSize = const Size(900, 700);
      await tester.pumpAndSettle();
      expect(find.byType(ChapterPane), findsOneWidget);
      expect(h.app.settings.settings.sidebarCollapsed, isFalse);

      tester.view.physicalSize = const Size(1280, 820);
      await tester.pumpAndSettle();
      expect(find.byType(ChapterPane, skipOffstage: false), findsOneWidget);
      expect(_paneWidth(tester), 264);
      await finishWidget(tester, h);
    }

    // 宽屏折叠跨宽窄返回保持，窄面板选章不自动关闭
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      await _pumpEditor(tester, h, book);
      final collapse = find.byKey(const ValueKey('sidebar-toggle'));
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-volume')), findsNothing);

      tester.view.physicalSize = const Size(900, 600);
      await tester.pumpAndSettle();
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      final v = book.volumes.first;
      await tester.tap(find.byKey(ValueKey('toggle-volume-${v.id}')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('select-chapter-${v.chapters.first.id}')),
      );
      await finishIo(tester, until: () => editorReady(tester));
      expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

      tester.view.physicalSize = const Size(1280, 820);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-volume')), findsNothing);
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('chapter-row-${v.chapters.first.id}')),
        findsOneWidget,
      );
      await finishWidget(tester, h);
    }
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

    tester.view.physicalSize = const Size(900, 700);
    await tester.pump();
    tester.view.physicalSize = const Size(1280, 820);
    await tester.pump();
    final input2 = find.byKey(ValueKey('volume-name-${volume.id}'));
    expect(input2, findsOneWidget);
    expect(tester.widget<TextBox>(input2).controller!.text, '宽窄之间的草稿');
    // 提交草稿后收尾，避免拆卸时仍有在途写盘。
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await finishIo(tester);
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

  testWidgets('窄窗加号新建后 Escape 关闭目录并聚焦新章标题', (tester) async {
    final h = await _workspace(tester, 900);
    final volume = h.app.editor.book!.volumes.first;
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
    await finishIo(tester);
    await tester.tap(find.byKey(ValueKey('add-chapter-${volume.id}')));
    await finishIo(
      tester,
      until: () =>
          volume.chapters.length == 2 &&
          h.app.editor.chapter?.id == volume.chapters.last.id &&
          editorReady(tester),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(find.byKey(const ValueKey('settings-button')), findsNothing);
    final title = tester.widget<TextField>(
      find.byKey(const ValueKey('chapter-title')),
    );
    expect(title.focusNode!.hasFocus, isTrue);
    expect(h.app.editor.chapter!.id, volume.chapters.last.id);
    await finishWidget(tester, h);
  });

  testWidgets('窄目录展开时平台返回先关闭目录而不离开作品', (tester) async {
    final h = await _workspace(tester, 900);
    final chapterId = h.app.editor.chapter!.id;
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(h.app.editor.chapter!.id, chapterId);
    await finishWidget(tester, h);
  });

  for (final control in ['sidebar-toggle', 'tab-home', 'settings-button']) {
    testWidgets('真实标题组词点击 $control 不转移焦点或提交草稿', (tester) async {
      final h = await _workspace(tester, 1280);
      final index = h.app.paths.bookFile(h.app.editor.book!.id);
      final before = index.readAsBytesSync();
      await tester.tap(find.byKey(const ValueKey('chapter-title')));
      const composing = TextEditingValue(
        text: ' 侧栏组词 ',
        composing: TextRange(start: 1, end: 5),
        selection: TextSelection.collapsed(offset: 5),
      );
      tester.testTextInput.updateEditingValue(composing);
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(control)));
      await finishIo(tester);
      await tester.pumpAndSettle();
      expect(h.app.editor.title.value, composing);
      expect(index.readAsBytesSync(), before);
      expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '侧栏上屏',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );
      await tester.pump();
      await finishWidget(tester, h);
    });
  }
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
