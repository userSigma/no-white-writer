import 'dart:convert';
import 'dart:io';

import '../platform/path_utils.dart';
import 'app_paths.dart';
import 'atomic_file_writer.dart';
import 'bytes.dart';
import 'epub_builder.dart';

/// 支持的导出文件格式。
enum ExportFormat {
  txt('txt'),
  epub('epub');

  const ExportFormat(this.extension);

  /// 不含前导点号的文件扩展名（`txt` / `epub`）。
  final String extension;
}

/// 导出规格：支持纯文本（UTF-8 无 BOM）与 EPUB 3 电子书。
/// 常规导出直接落盘到用户所选目录根目录；全部写入走临时文件 + rename。
class ExportService {
  ExportService(this._paths, this._writer, {this.epub = const EpubBuilder()});

  final AppPaths _paths;
  final AtomicFileWriter _writer;
  final EpubBuilder epub;

  /// 单章：`<目标目录>\<章名>.<txt|epub>`
  Future<File> exportChapter({
    required String bookTitle,
    required String volumeTitle,
    required String chapterTitle,
    required String text,
    ExportFormat format = ExportFormat.txt,
    String language = 'zh-CN',
    String? outputDir,
  }) async {
    final Directory dir = await _outputDir(outputDir);
    final String stem = await _uniqueStem(dir, chapterTitle, format);
    final File file = File(pathJoin(dir.path, '$stem.${format.extension}'));
    switch (format) {
      case ExportFormat.txt:
        await _writeExportText(file, _withFinalNewline(text));
      case ExportFormat.epub:
        final List<int> bytes = epub.buildChapter(
          bookTitle: bookTitle,
          volumeTitle: volumeTitle,
          chapterTitle: chapterTitle,
          text: text,
          language: language,
        );
        await _writeExportBytes(file, bytes);
    }
    return file;
  }

  /// 整卷：`<目标目录>\<卷名>.<txt|epub>`
  Future<File> exportVolume({
    required String bookTitle,
    required String volumeTitle,
    required List<({String title, String text})> chapters,
    ExportFormat format = ExportFormat.txt,
    String language = 'zh-CN',
    String? outputDir,
  }) async {
    final Directory dir = await _outputDir(outputDir);
    final String stem = await _uniqueStem(dir, volumeTitle, format);
    final File file = File(pathJoin(dir.path, '$stem.${format.extension}'));
    switch (format) {
      case ExportFormat.txt:
        await _writeExportText(file, composeVolume(volumeTitle, chapters));
      case ExportFormat.epub:
        final List<int> bytes = epub.buildVolume(
          bookTitle: bookTitle,
          volumeTitle: volumeTitle,
          chapters: <EpubChapter>[
            for (final ({String title, String text}) chapter in chapters)
              EpubChapter(title: chapter.title, text: chapter.text),
          ],
          language: language,
        );
        await _writeExportBytes(file, bytes);
    }
    return file;
  }

  /// 整书：`<目标目录>\<书名>.<txt|epub>`
  Future<File> exportBook({
    required String bookTitle,
    required List<
      ({String volumeTitle, List<({String title, String text})> chapters})
    >
    volumes,
    String description = '',
    ExportFormat format = ExportFormat.txt,
    String language = 'zh-CN',
    String? outputDir,
  }) async {
    final Directory dir = await _outputDir(outputDir);
    final String stem = await _uniqueStem(dir, bookTitle, format);
    final File file = File(pathJoin(dir.path, '$stem.${format.extension}'));
    switch (format) {
      case ExportFormat.txt:
        await _writeExportText(file, composeBook(volumes));
      case ExportFormat.epub:
        final List<int> bytes = epub.buildBook(
          title: bookTitle,
          description: description,
          volumes: <EpubVolume>[
            for (final ({
                  String volumeTitle,
                  List<({String title, String text})> chapters,
                })
                volume
                in volumes)
              EpubVolume(
                title: volume.volumeTitle,
                chapters: <EpubChapter>[
                  for (final ({String title, String text}) chapter
                      in volume.chapters)
                    EpubChapter(title: chapter.title, text: chapter.text),
                ],
              ),
          ],
          language: language,
        );
        await _writeExportBytes(file, bytes);
    }
    return file;
  }

  /// 生成整卷/整书纯文本内容（供预览与测试复用）。
  String composeVolume(
    String volumeTitle,
    List<({String title, String text})> chapters,
  ) {
    final StringBuffer out = StringBuffer(_volumeHeader(volumeTitle));
    for (final ({String title, String text}) chapter in chapters) {
      out.write(_chapterHeader(chapter.title));
      out.write(_withFinalNewline(chapter.text));
    }
    return _withFinalNewline(out.toString());
  }

  String composeBook(
    List<({String volumeTitle, List<({String title, String text})> chapters})>
    volumes,
  ) {
    final StringBuffer out = StringBuffer();
    for (final ({
          String volumeTitle,
          List<({String title, String text})> chapters,
        })
        volume
        in volumes) {
      out.write(_volumeHeader(volume.volumeTitle));
      for (final ({String title, String text}) chapter in volume.chapters) {
        out.write(_chapterHeader(chapter.title));
        out.write(_withFinalNewline(chapter.text));
      }
    }
    return _withFinalNewline(out.toString());
  }

  String _volumeHeader(String title) => '──── 卷：$title ────\n\n';
  String _chapterHeader(String title) => '──── 章：$title ────\n\n';

  String _withFinalNewline(String text) =>
      text.endsWith('\n') ? text : '$text\n';

  Future<Directory> _outputDir(String? outputDir) async {
    final Directory dir = Directory(_paths.exportRoot(outputDir));
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> _writeExportText(File file, String text) => _writeExport(
    file,
    utf8.encode(text),
    () => _writer.writeAtomically(file, text),
  );

  Future<void> _writeExportBytes(File file, List<int> bytes) => _writeExport(
    file,
    bytes,
    () => _writer.writeBytesAtomically(file, bytes),
  );

  Future<void> _writeExport(
    File file,
    List<int> expected,
    Future<void> Function() write,
  ) async {
    final File temporary = File('${file.path}.tmp');
    for (final String path in <String>[file.path, temporary.path]) {
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException('导出目标已存在，未覆盖任何文件', path);
      }
    }
    try {
      try {
        await write();
      } catch (_) {
        // An error after rename is a committed export only if every byte is
        // exactly the requested output, never merely because it exists.
        if (!await _hasBytes(file, expected)) rethrow;
      }
      if (!await _hasBytes(file, expected)) {
        throw FileSystemException('导出文件未完整写入', file.path);
      }
    } finally {
      // Both names were absent before this exclusive export. Never remove an
      // older tmp, a link/directory, or a final file of uncertain ownership.
      if (await FileSystemEntity.type(temporary.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await temporary.delete();
      }
    }
  }

  Future<bool> _hasBytes(File file, List<int> expected) async {
    try {
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return false;
      }
      return bytesEqual(await file.readAsBytes(), expected);
    } on FileSystemException {
      return false;
    }
  }

  Future<String> _uniqueStem(
    Directory dir,
    String raw,
    ExportFormat format,
  ) async {
    final String ext = '.${format.extension}';
    final String tmpExt = '$ext.tmp';
    final Set<String> taken = <String>{};
    await for (final FileSystemEntity entity in dir.list(followLinks: false)) {
      final String name = fileNameOf(entity.path).toLowerCase();
      if (name.endsWith(tmpExt)) {
        taken.add(name.substring(0, name.length - tmpExt.length));
      } else if (name.endsWith(ext)) {
        taken.add(name.substring(0, name.length - ext.length));
      }
    }
    return uniqueFileName(sanitizeFileName(raw), taken);
  }
}
