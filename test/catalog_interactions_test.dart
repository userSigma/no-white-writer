import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:no_white_writer/core/chapter_display.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/state/workspace_controller.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';
import 'support/pointer.dart';

class _HeldWriter extends AtomicFileWriter {
  Completer<void>? hold;
  int heldWrites = 0;

  @override
  Future<void> writeAtomically(File file, String content) async {
    if (hold != null && file.path.endsWith('book.json')) {
      heldWrites++;
      await hold!.future;
    }
    await super.writeAtomically(file, content);
  }
}

void main() {
  testWidgets('内联提交握手复用同一个在途请求，不重复写盘', (tester) async {
    final writer = _HeldWriter();
    final h = await widgetHarness(tester, writer: writer);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('重复提交');
      return h.app.library.openBook(summary);
    }))!;
    final workspace = WorkspaceController(
      book: book,
      library: h.app.library,
      editor: h.app.editor,
    );
    final draft = ChapterPaneDraft();
    addTearDown(workspace.dispose);
    addTearDown(draft.dispose);
    final volume = book.volumes.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: ChapterPane(workspace: workspace, expanded: {}, draft: draft),
      ),
    );
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(ValueKey('volume-name-${volume.id}')),
      '只写一次',
    );
    final hold = writer.hold = Completer<void>();
    final first = draft.flush();
    bool? saved;
    first.then((value) => saved = value);
    try {
      await finishIo(tester, until: () => writer.heldWrites > 0);
      expect(writer.heldWrites, 1);
      expect(draft.flush(), same(first));
      expect(draft.flush(), same(first));
      expect(workspace.busy, isTrue);
      expect(volume.title, '未命名卷');
    } finally {
      hold.complete();
    }
    await finishIo(tester, until: () => saved != null);
    expect(saved, isTrue);
    expect(writer.heldWrites, 1);
    expect(volume.title, '只写一次');
    writer.hold = null;
    await finishWidget(tester, h);
  });

  testWidgets('更换草稿握手对象后，新对象仍提交原内联草稿，旧对象解绑', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('草稿生命周期');
      return h.app.library.openBook(summary);
    }))!;
    final workspace = WorkspaceController(
      book: book,
      library: h.app.library,
      editor: h.app.editor,
    );
    final first = ChapterPaneDraft(), second = ChapterPaneDraft();
    addTearDown(workspace.dispose);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final volume = book.volumes.first;
    Widget pane(ChapterPaneDraft draft) => FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      home: ChapterPane(workspace: workspace, expanded: {}, draft: draft),
    );
    await tester.pumpWidget(pane(first));
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    final input = find.byKey(ValueKey('volume-name-${volume.id}'));
    await tester.enterText(input, '更换后保留的稿');
    await tester.pumpWidget(pane(second));
    bool? oldSaved;
    first.flush().then((value) => oldSaved = value);
    await finishIo(tester, until: () => oldSaved != null);
    expect(oldSaved, isTrue);
    expect(volume.title, '未命名卷', reason: '旧握手必须解绑，不能提交仍挂载的草稿');
    bool? saved;
    second.flush().then((value) => saved = value);
    await finishIo(tester, until: () => saved != null);
    expect(saved, isTrue);
    expect(volume.title, '更换后保留的稿');
    expect(input, findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('拖动中来源已失效时不接受落点，取消后释放拖动锁', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('落点校验');
      final book = await h.app.library.openBook(summary);
      await h.app.library.structure.appendVolume(book, title: '空目标');
      return book;
    }))!;
    final workspace = WorkspaceController(
      book: book,
      library: h.app.library,
      editor: h.app.editor,
    );
    addTearDown(workspace.dispose);
    final source = book.volumes.first, target = book.volumes.last;
    final chapter = source.chapters.single;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: ChapterPane(workspace: workspace, expanded: {source.id}),
      ),
    );
    bool? entered;
    workspace.enterMove(false).then((value) => entered = value);
    await finishIo(tester, until: () => entered != null);
    expect(entered, isTrue);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('chapter-grip-${chapter.id}'))),
    );
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    expect(workspace.dragging, isTrue);
    source.chapters.remove(chapter);
    try {
      final drop = find.byKey(ValueKey('chapter-drop-volume-${target.id}'));
      await gesture.moveTo(tester.getCenter(drop));
      await tester.pump();
      final decoration =
          tester.widget<Container>(drop).decoration! as BoxDecoration;
      expect(decoration.border, isNull, reason: '同书ID不足以证明拖动来源仍然存在');
    } finally {
      source.chapters.add(chapter);
      await gesture.cancel();
      await tester.pumpAndSettle();
    }
    expect(workspace.dragging, isFalse);
    await finishWidget(tester, h);
  });

  testWidgets(
    'right-click target marker preserves selection and clears on Escape or outside tap',
    (tester) async {
      final h = await widgetHarness(tester);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('章节右键目标');
        final book = await h.app.library.openBook(summary);
        final volume = book.volumes.first;
        await h.app.library.structure.appendChapter(
          book,
          volume,
          title: '非当前章',
        );
        await h.app.library.setVolumeExpanded(book, volume.id, true);
        return book;
      }))!;
      final workspace = WorkspaceController(
        book: book,
        library: h.app.library,
        editor: h.app.editor,
      );
      addTearDown(workspace.dispose);
      final volume = book.volumes.first;
      final current = volume.chapters.first;
      final target = volume.chapters.last;
      expect(
        await tester.runAsync(
          () => workspace.initialize(preferredChapter: current),
        ),
        isTrue,
      );
      await tester.pumpWidget(
        FluentApp(
          theme: buildFluentTheme(AppThemeData.light),
          home: ChapterPane(workspace: workspace, expanded: {volume.id}),
        ),
      );
      await tester.pumpAndSettle();
      expect(workspace.chapter?.id, current.id);

      Finder rowFor(ChapterMeta chapter) =>
          find.byKey(ValueKey('chapter-row-${chapter.id}'));
      Color markerColor(ChapterMeta chapter) => tester
          .widget<ColoredBox>(
            find.byKey(ValueKey('chapter-context-marker-${chapter.id}')),
          )
          .color;
      Future<void> secondaryClick(Finder row) async {
        final gesture = await tester.startGesture(
          tester.getCenter(row),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await gesture.up();
        await tester.pumpAndSettle();
      }

      final targetRow = rowFor(target);
      final activeRow = rowFor(current);
      final accent = accentTextColor(tester.element(targetRow));
      expect(markerColor(target), Colors.transparent);

      await secondaryClick(targetRow);
      expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
      expect(markerColor(target), accent);
      expect(workspace.chapter?.id, current.id);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(markerColor(target), Colors.transparent);
      expect(workspace.chapter?.id, current.id);

      await secondaryClick(activeRow);
      expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
      expect(markerColor(current), accent);
      expect(workspace.chapter?.id, current.id);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('context-menu')), findsNothing);
      expect(markerColor(current), Colors.transparent);
      expect(workspace.chapter?.id, current.id);
      await finishWidget(tester, h);
    },
  );

  testWidgets('+ 直接创建一次，空原标题保持可编辑，折叠偏好不被新建改变', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('目录');
      return h.app.library.openBook(s);
    }))!;
    final volume = book.volumes.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    expect(
      find.byKey(ValueKey('chapter-row-${volume.chapters.first.id}')),
      findsNothing,
    );
    await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
    await tester.pumpAndSettle();
    final plus = find.byKey(ValueKey('add-chapter-${volume.id}'));
    expect(plus, findsOneWidget);
    await tapWithMouse(tester, plus);
    await tapWithMouse(tester, plus);
    await finishIo(
      tester,
      until: () => book.allChapters.length == 2 && editorReady(tester),
    );
    expect(book.allChapters.length, 2);
    expect(h.app.editor.title.text, '');
    expect(
      h.app.editor.title.selection,
      const TextSelection.collapsed(offset: 0),
    );
    expect(find.byKey(const ValueKey('name-input')), findsNothing);
    expect(h.app.library.expandedVolumesOf(book), {volume.id});
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  for (final double width in <double>[900, 1280]) {
    testWidgets('${width.toInt()}宽度共用卷章增改排删且删除后不复活', (tester) async {
      final h = await widgetHarness(tester, width: width);
      final BookSummary summary = (await tester.runAsync(
        () => h.app.library.createBook('管理验收'),
      ))!;
      final BookIndex book = (await tester.runAsync(
        () => h.app.library.openBook(summary),
      ))!;
      final ChapterMeta first = book.allChapters.first;
      await tester.pumpWidget(
        FluentApp(
          home: editorPage(app: h.app, book: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));
      final Finder paneFrame = find.byKey(const ValueKey('chapter-pane-frame'));

      Future<void> openPane() async {
        if (width < 1200 && paneFrame.evaluate().isEmpty) {
          await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
          await tester.pumpAndSettle();
        }
      }

      Future<void> closePane() async {
        if (width < 1000 && paneFrame.evaluate().isNotEmpty) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
      }

      Future<void> tapVisible(Finder finder) async {
        await tapWithMouse(tester, finder);
        // 当前章删除会显示持续动画的 ProgressRing；不能等待所有动画停止。
        await tester.pump(const Duration(milliseconds: 250));
      }

      Future<void> nameDialog(String name) async {
        await tester.enterText(find.byType(TextBox).last, name);
        await tester.tap(find.text('确定'));
        await tester.pump();
      }

      Future<void> flushEdits() async {
        bool done = false;
        () async {
          await h.app.editor.flush();
          done = true;
        }();
        await finishIo(tester, until: () => done);
        expect(done, isTrue);
      }

      await openPane();
      await tapVisible(find.byKey(const ValueKey('book-menu-button')));
      await tester.tap(find.text('新建卷').last);
      await tester.pump(const Duration(milliseconds: 250));
      await nameDialog('第二卷');
      await finishIo(
        tester,
        until: () => book.volumes.length == 2 && editorReady(tester),
      );
      final Volume second = book.volumes.last;
      final Finder volumeMenu = find.byKey(
        ValueKey('volume-menu-${second.id}'),
      );
      await tapVisible(volumeMenu);
      await tapVisible(find.text('移动'));
      await finishIo(
        tester,
        until: () =>
            find
                .byKey(ValueKey('volume-grip-${second.id}'))
                .evaluate()
                .isNotEmpty &&
            editorReady(tester),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tapVisible(volumeMenu);
      await tapVisible(find.text('在本卷新建章'));
      await finishIo(
        tester,
        until: () =>
            h.app.editor.chapter?.id != first.id &&
            !h.app.editor.structuralBusy &&
            editorReady(tester),
      );
      final ChapterMeta created = h.app.editor.chapter!;
      expect(created.title, isEmpty);
      expect(displayChapterTitle(book, second, created), '第二章');
      expect(h.app.library.expandedVolumesOf(book), isEmpty);
      await tapVisible(find.byKey(ValueKey('toggle-volume-${second.id}')));
      await tester.pumpAndSettle();
      if (width < 1000) await closePane();
      await tester.enterText(
        find.byKey(const ValueKey('chapter-body')),
        '测试正文',
      );
      await flushEdits();
      await openPane();
      final Finder chapterMenu = find.byKey(
        ValueKey('chapter-menu-${created.id}'),
      );
      await tapVisible(chapterMenu);
      expect(find.text('移动'), findsOneWidget);
      await tapVisible(find.text('重命名章'));
      await nameDialog('改名后的第二章');
      await finishIo(
        tester,
        until: () => created.title == '改名后的第二章' && editorReady(tester),
      );
      await tapVisible(chapterMenu);
      await tapVisible(find.text('删除章'));
      await tapVisible(find.widgetWithText(FilledButton, '删除'));
      await finishIo(
        tester,
        until: () =>
            h.app.editor.chapter?.id == first.id && editorReady(tester),
      );
      expect(
        h.app.chapterStore.fileOf(book.id, second.id, created.id).existsSync(),
        isFalse,
      );
      await tapVisible(volumeMenu);
      await tapVisible(find.text('删除卷'));
      await tapVisible(find.widgetWithText(FilledButton, '删除'));
      await finishIo(
        tester,
        until: () => book.volumes.length == 1 && editorReady(tester),
      );
      await tapVisible(
        find.byKey(ValueKey('volume-menu-${book.volumes.first.id}')),
      );
      await tapVisible(find.text('删除卷'));
      await tapVisible(find.widgetWithText(FilledButton, '删除'));
      await finishIo(
        tester,
        until: () =>
            book.volumes.isEmpty && find.text('还没有章节').evaluate().isNotEmpty,
      );
      if (width < 1000) await closePane();
      expect(find.text('还没有章节'), findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-body')), findsNothing);
      await flushEdits();
      expect(book.volumes, isEmpty);
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('卷展开状态跨返回书架记忆，侧栏显示作品统计', (tester) async {
    final h = await widgetHarness(tester);
    final BookSummary summary = (await tester.runAsync(
      () => h.app.library.createBook('记忆卷'),
    ))!;
    await tester.pumpWidget(FluentApp(home: workspaceShell(app: h.app)));
    await tester.tap(find.text(summary.title).first);
    await finishIo(tester, until: () => editorReady(tester));
    final String volumeId = h.app.editor.volume!.id;

    // 展开态跨返回书架记忆。
    await tester.tap(find.byKey(ValueKey('toggle-volume-$volumeId')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('chapter-row-${h.app.editor.chapter!.id}')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );
    await tester.tap(find.text(summary.title).last);
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.library.expandedVolumesOf(h.app.editor.book!), {volumeId});
    expect(
      find.byKey(ValueKey('chapter-row-${h.app.editor.chapter!.id}')),
      findsOneWidget,
    );

    // 折叠态跨返回书架记忆，并验证侧栏作品统计。
    await tester.tap(find.byKey(ValueKey('toggle-volume-$volumeId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );
    expect(find.byType(EditorPage), findsNothing);
    await tester.tap(find.text(summary.title).last);
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.library.expandedVolumesOf(h.app.editor.book!), isEmpty);
    expect(
      find.byKey(ValueKey('chapter-row-${h.app.editor.chapter!.id}')),
      findsNothing,
    );
    expect(find.text('1 卷 · 1 章 · 0 字'), findsOneWidget);
    await finishWidget(tester, h);
  });
}
