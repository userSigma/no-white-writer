import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/state/editor_controller.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

TextEditingController titleOf(EditorController editor) => editor.title;

class _ControlledWriter extends AtomicFileWriter {
  bool failIndex = false;
  bool holdIndex = false;
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();

  @override
  Future<void> writeAtomically(File target, String content) async {
    if (target.path.endsWith('book.json')) {
      if (failIndex) {
        throw const FileSystemException('simulated index write failure');
      }
      if (holdIndex) {
        if (!entered.isCompleted) entered.complete();
        await release.future;
      }
    }
    await super.writeAtomically(target, content);
  }
}

Future<(BookSummary, BookIndex, Volume, ChapterMeta)> openFirst(
  AppHarness h,
) async {
  final BookSummary summary = await h.app.library.createBook(
    '测试作品',
    notes: '备注',
  );
  final BookIndex book = await h.app.library.openBook(summary);
  final Volume volume = book.volumes.first;
  final ChapterMeta chapter = volume.chapters.first;
  await h.app.editor.open(inBook: book, inVolume: volume, inChapter: chapter);
  return (summary, book, volume, chapter);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('排版设置立即更新当前正文并通过原保存链落盘，重开不重复缩进', () async {
    final h = await createHarness();
    addTearDown(h.dispose);
    final (_, book, volume, chapter) = await openFirst(h);
    final editor = h.app.editor;
    editor.text.value = const TextEditingValue(
      text: '甲\n乙',
      selection: TextSelection.collapsed(offset: 3),
    );
    expect(await editor.flush(), isTrue);
    h.app.settings.setAutoIndent(true);
    h.app.settings.setBlankLineBetween(true);
    expect(editor.text.text, '　　甲\n\n　　乙');
    expect(editor.isDirty, isTrue);
    expect(await editor.flush(), isTrue);
    expect(
      await h.app.chapterStore.readText(book.id, volume.id, chapter.id),
      '　　甲\n\n　　乙',
    );
    expect(
      await editor.open(inBook: book, inVolume: volume, inChapter: chapter),
      isTrue,
    );
    expect(editor.text.text, '　　甲\n\n　　乙');
    expect(editor.isDirty, isFalse);
    h.app.settings.setAutoIndent(false);
    h.app.settings.setBlankLineBetween(false);
    expect(editor.text.text, '甲\n乙');
    expect(await editor.flush(), isTrue);
    expect(
      await h.app.chapterStore.readText(book.id, volume.id, chapter.id),
      '甲\n乙',
    );
  });

  test('撤回到成功保存的正文会立即恢复干净状态', () async {
    final AppHarness h = await createHarness();
    addTearDown(h.dispose);
    await openFirst(h);
    h.app.editor.text.text = '草稿';
    expect(h.app.editor.isDirty, isTrue);
    h.app.editor.text.text = '';
    expect(h.app.editor.isDirty, isFalse);
  });

  test('正文读取失败时阻止保存且不覆盖原字节', () async {
    final AppHarness h = await createHarness();
    addTearDown(h.dispose);
    final BookSummary summary = await h.app.library.createBook('读取失败');
    final BookIndex book = await h.app.library.openBook(summary);
    final Volume volume = book.volumes.first;
    final ChapterMeta chapter = volume.chapters.first;
    final File file = h.app.chapterStore.fileOf(book.id, volume.id, chapter.id);
    final List<int> original = <int>[0xFF, 0xFE, 0xFA];
    await file.writeAsBytes(original);

    expect(
      await h.app.editor.open(
        inBook: book,
        inVolume: volume,
        inChapter: chapter,
      ),
      isFalse,
    );
    expect(h.app.editor.state, SaveState.blocked);
    expect(h.app.editor.text.text, isEmpty);
    expect(await h.app.editor.flush(), isFalse);
    await h.app.editor.saveNow(force: true);
    expect(await file.readAsBytes(), original);
  });

  test('标题与正文统一保存，标题不进入 txt 或字数', () async {
    final AppHarness h = await createHarness();
    addTearDown(h.dispose);
    final (summary, book, volume, chapter) = await openFirst(h);
    final EditorController editor = h.app.editor;
    titleOf(editor).text = '新章节名';
    editor.text.text = '正文';
    expect(editor.isDirty, isTrue);
    expect(await editor.flush(), isTrue);
    final BookIndex saved = await h.app.bookStore.load(summary);
    expect(saved.allChapters.first.title, '新章节名');
    expect(saved.allChapters.first.wordCount, 2);
    expect(saved.notes, '备注');
    expect(
      await h.app.chapterStore.readText(book.id, volume.id, chapter.id),
      '正文',
    );
    expect(editor.isDirty, isFalse);
  });

  test('索引失败保留标题正文草稿，flush 失败且可重试', () async {
    final _ControlledWriter writer = _ControlledWriter();
    final AppHarness h = await createHarness(writer: writer);
    addTearDown(h.dispose);
    await openFirst(h);
    titleOf(h.app.editor).text = '尚未保存的标题';
    h.app.editor.text.text = '尚未保存的正文';
    writer.failIndex = true;
    expect(await h.app.editor.flush(), isFalse);
    expect(h.app.editor.state, SaveState.failed);
    expect(titleOf(h.app.editor).text, '尚未保存的标题');
    expect(h.app.editor.text.text, '尚未保存的正文');
    expect(h.app.editor.isDirty, isTrue);
    writer.failIndex = false;
    expect(await h.app.editor.flush(), isTrue);
    expect(h.app.editor.isDirty, isFalse);
  });

  test('flush 等待在途保存并保存期间继续输入的最新快照', () async {
    final _ControlledWriter writer = _ControlledWriter();
    final AppHarness h = await createHarness(writer: writer);
    addTearDown(h.dispose);
    final (summary, book, volume, chapter) = await openFirst(h);
    titleOf(h.app.editor).text = '第一版';
    h.app.editor.text.text = '甲';
    writer.holdIndex = true;
    final Future<void> pending = h.app.editor.saveNow();
    await writer.entered.future;
    titleOf(h.app.editor).text = '第二版';
    h.app.editor.text.text = '乙';
    final Future<bool> flush = h.app.editor.flush();
    writer.holdIndex = false;
    writer.release.complete();
    await pending;
    expect(await flush, isTrue);
    expect(
      (await h.app.bookStore.load(summary)).allChapters.first.title,
      '第二版',
    );
    expect(
      await h.app.chapterStore.readText(book.id, volume.id, chapter.id),
      '乙',
    );
  });

  test('标题 IME 组合态跳过普通保存，关窗强制落盘', () async {
    final AppHarness h = await createHarness();
    addTearDown(h.dispose);
    final (summary, _, _, _) = await openFirst(h);
    titleOf(h.app.editor).value = const TextEditingValue(
      text: '正在组词',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );
    await h.app.editor.saveNow();
    expect((await h.app.bookStore.load(summary)).allChapters.first.title, '');
    expect(h.app.editor.isDirty, isTrue);
    expect(await h.app.editor.flushForExit(), isTrue);
    expect(
      (await h.app.bookStore.load(summary)).allChapters.first.title,
      '正在组词',
    );
  });

  test('切章保存旧草稿，解除绑定后不能再写旧文件', () async {
    final AppHarness h = await createHarness();
    addTearDown(h.dispose);
    final (summary, book, volume, first) = await openFirst(h);
    final ChapterMeta next = await h.app.library.structure.appendChapter(
      book,
      volume,
    );
    titleOf(h.app.editor).text = '第一章草稿标题';
    h.app.editor.text.text = '第一章草稿正文';
    await h.app.editor.open(inBook: book, inVolume: volume, inChapter: next);
    expect(
      await h.app.chapterStore.readText(book.id, volume.id, first.id),
      '第一章草稿正文',
    );
    expect(
      (await h.app.bookStore.load(summary)).chapterById(first.id)!.title,
      '第一章草稿标题',
    );
    expect(h.app.editor.text.text, '');
    expect(await h.app.editor.close(), isTrue);
    await h.app.library.structure.deleteChapter(book, volume, next);
    await h.app.editor.saveNow(force: true);
    expect(
      h.app.chapterStore.fileOf(book.id, volume.id, next.id).existsSync(),
      isFalse,
    );
    expect(h.app.editor.hasChapter, isFalse);
  });

  testWidgets('编辑器停止输入 5 秒后自动落盘', (WidgetTester tester) async {
    final AppHarness h = await widgetHarness(tester);
    final BookSummary summary = (await tester.runAsync(
      () => h.app.library.createBook('自动保存书'),
    ))!;
    final BookIndex book = (await tester.runAsync(
      () => h.app.library.openBook(summary),
    ))!;
    final Volume volume = book.volumes.first;
    final ChapterMeta chapter = volume.chapters.first;

    await tester.pumpWidget(
      FluentApp(
        home: editorPage(
          app: h.app,
          book: book,
          volume: volume,
          chapter: chapter,
        ),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    expect(h.app.editor.state, SaveState.clean);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('chapter-body')))
          .readOnly,
      isFalse,
    );

    await tester.enterText(
      find.byKey(const ValueKey('chapter-body')),
      '　　第一段测试文本。',
    );
    await tester.pump(const Duration(seconds: 2));
    expect(h.app.editor.isDirty, isTrue);

    await tester.pump(const Duration(seconds: 5));
    for (int i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      final SaveState s = h.app.editor.state;
      if (!h.app.editor.isDirty &&
          s != SaveState.saving &&
          s != SaveState.dirty) {
        break;
      }
    }

    final String? saved = await tester.runAsync<String?>(
      () => h.app.chapterStore.readText(book.id, volume.id, chapter.id),
    );
    expect(saved, '　　第一段测试文本。');
    expect(h.app.editor.isDirty, isFalse);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });
}
