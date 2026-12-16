import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/app_paths.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/core/storage/book_store.dart';
import 'package:no_white_writer/core/storage/chapter_store.dart';
import 'package:no_white_writer/core/storage/library_store.dart';
import 'package:no_white_writer/state/library_controller.dart';
import 'package:no_white_writer/state/settings_controller.dart';

class _FailLibraryWriter extends AtomicFileWriter {
  bool failLibrary = false;

  @override
  Future<void> writeAtomically(File target, String content) async {
    if (failLibrary && target.path.endsWith('library.json')) {
      throw const FileSystemException('simulated library write failure');
    }
    await super.writeAtomically(target, content);
  }
}

class _Harness {
  _Harness(this.root, this.library, this.chapters, this.books);

  final Directory root;
  final LibraryController library;
  final ChapterStore chapters;
  final BookStore books;

  Future<void> dispose() async {
    library.dispose();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  }
}

Future<_Harness> _build({
  AtomicFileWriter writer = const AtomicFileWriter(),
}) async {
  final Directory root = await Directory.systemTemp.createTemp('nww_library_');
  final AppPaths paths = AppPaths(
    dataRoot: root,
    documentsRoot: Directory('${root.path}/docs'),
  );
  await paths.ensureLayout();
  final ChapterStore chapters = ChapterStore(paths);
  final BookStore books = BookStore(paths, writer, chapters);
  final LibraryStore libraryStore = LibraryStore(paths, writer);
  final SettingsStore settingsStore = SettingsStore(paths, writer);
  final SettingsController settings = SettingsController(
    store: settingsStore,
    initial: await settingsStore.load(),
  );
  final LibraryController library = LibraryController(
    paths: paths,
    libraryStore: libraryStore,
    bookStore: books,
    chapterStore: chapters,
    settings: settings,
  );
  await library.load();
  return _Harness(root, library, chapters, books);
}

void main() {
  test('新建书：写入索引、book.json 与第一章空文件', () async {
    final _Harness h = await _build();
    addTearDown(h.dispose);

    final BookSummary summary = await h.library.createBook('  测试书  ');
    expect(summary.title, '测试书');
    expect(h.library.books, hasLength(1));

    final BookIndex book = await h.library.openBook(summary);
    expect(book.volumes, hasLength(1));
    expect(book.volumes.single.chapters, hasLength(1));

    final File txt = h.chapters.fileOf(
      book.id,
      book.volumes.single.id,
      book.volumes.single.chapters.single.id,
    );
    expect(txt.existsSync(), isTrue);
    expect(await txt.readAsString(), isEmpty);

    final File index = File('${h.root.path}/library.json');
    expect(index.existsSync(), isTrue);
    expect(await index.readAsString(), contains('测试书'));
  });

  test('删除章与书：正文进 trash、书架索引移除', () async {
    final _Harness h = await _build();
    addTearDown(h.dispose);

    final BookSummary summary = await h.library.createBook('会消失');
    final BookIndex book = await h.library.openBook(summary);
    final Volume volume = book.volumes.single;
    final ChapterMeta chapter = volume.chapters.single;
    final File txt = h.chapters.fileOf(book.id, volume.id, chapter.id);
    await h.chapters.writeText(book.id, volume.id, chapter.id, '要删除的正文');

    await h.library.structure.deleteChapter(book, volume, chapter);
    expect(txt.existsSync(), isFalse);
    final Directory trash = Directory('${h.root.path}/trash');
    expect(trash.listSync(recursive: true).whereType<File>(), isNotEmpty);

    await h.library.deleteBook(summary);
    expect(h.library.books, isEmpty);
    expect(
      Directory('${h.root.path}/books/${summary.id}').existsSync(),
      isFalse,
    );
  });

  test('新建书拒绝空名称，且连续新建多本同名书籍时书脊色随机不撞色', () async {
    final _Harness h = await _build();
    addTearDown(h.dispose);

    await expectLater(h.library.createBook(''), throwsArgumentError);
    await expectLater(h.library.createBook('   '), throwsArgumentError);
    expect(h.library.books, isEmpty);

    final List<int> buckets = <int>[];
    for (int i = 0; i < 8; i++) {
      final BookSummary summary = await h.library.createBook('同名新作');
      buckets.add(summary.coverSeed.abs() % 6);
    }
    for (int i = 1; i < buckets.length; i++) {
      expect(buckets[i], isNot(buckets[i - 1]));
    }
    expect(buckets.toSet().length, greaterThanOrEqualTo(2));
  });

  test('创建失败重试只产生一个可见作品，失败的新目录进入 trash', () async {
    final _FailLibraryWriter writer = _FailLibraryWriter();
    final _Harness h = await _build(writer: writer);
    addTearDown(h.dispose);
    writer.failLibrary = true;
    await expectLater(
      h.library.createBook('重试作品', notes: '草稿'),
      throwsA(isA<FileSystemException>()),
    );
    expect(h.library.books, isEmpty);
    expect(Directory('${h.root.path}/books').listSync(), isEmpty);
    expect(
      Directory('${h.root.path}/trash').listSync().whereType<Directory>(),
      hasLength(1),
    );
    writer.failLibrary = false;
    await h.library.createBook('重试作品', notes: '草稿');
    expect(h.library.books, hasLength(1));
  });

  test('作品信息保存失败还原书架摘要和内存作品，重试保留备注', () async {
    final _FailLibraryWriter writer = _FailLibraryWriter();
    final _Harness h = await _build(writer: writer);
    addTearDown(h.dispose);
    final BookSummary summary = await h.library.createBook('测试作品', notes: '备注');
    final BookIndex book = await h.library.openBook(summary);
    writer.failLibrary = true;
    await expectLater(
      h.library.updateBookDetails(book, '改名草稿', '备注草稿'),
      throwsA(isA<FileSystemException>()),
    );
    expect(book.title, '测试作品');
    expect(book.notes, '备注');
    expect(summary.title, '测试作品');
    writer.failLibrary = false;
    await h.library.updateBookDetails(book, '改名草稿', '备注草稿');
    expect((await h.books.load(summary)).notes, '备注草稿');
  });

  test('作品备注 JSON 缺省序列化为空串，往返保留换行且不迁移旧 ID 和书名', () {
    final BookIndex old = BookIndex.fromJson({'id': 'old', 'title': '旧作品'});
    expect(old.toJson()['notes'], '');
    final BookIndex book = BookIndex.fromJson({
      'id': 'new',
      'title': '新作品',
      'notes': '第一行\n第二行',
    });
    expect(BookIndex.fromJson(book.toJson()).toJson()['notes'], '第一行\n第二行');
    expect(book.id, 'new');
    expect(book.title, '新作品');
  });
}
