import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/storage/app_paths.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/core/storage/epub_builder.dart';
import 'package:no_white_writer/core/storage/export_service.dart';
import 'package:no_white_writer/core/storage/zip_writer.dart';

/// 轻量独立 ZIP 解析器：验证 EOCD、中央目录、本地文件头、CRC-32 与 DEFLATE 解压。
Map<String, ({int method, int flags, int extraLen, Uint8List bytes})> _parseZip(
  Uint8List archive,
) {
  final ByteData view = ByteData.sublistView(archive);
  final int eocdOffset = archive.length - 22;
  expect(view.getUint32(eocdOffset, Endian.little), 0x06054b50);
  final int entryCount = view.getUint16(eocdOffset + 10, Endian.little);
  final int centralSize = view.getUint32(eocdOffset + 12, Endian.little);
  final int centralOffset = view.getUint32(eocdOffset + 16, Endian.little);
  expect(centralOffset + centralSize, eocdOffset);

  final Map<String, ({int method, int flags, int extraLen, Uint8List bytes})>
  entries =
      <String, ({int method, int flags, int extraLen, Uint8List bytes})>{};
  int cursor = centralOffset;
  for (int i = 0; i < entryCount; i++) {
    expect(view.getUint32(cursor, Endian.little), 0x02014b50);
    final int flags = view.getUint16(cursor + 8, Endian.little);
    final int method = view.getUint16(cursor + 10, Endian.little);
    final int crc = view.getUint32(cursor + 16, Endian.little);
    final int compressedSize = view.getUint32(cursor + 20, Endian.little);
    final int uncompressedSize = view.getUint32(cursor + 24, Endian.little);
    final int nameLen = view.getUint16(cursor + 28, Endian.little);
    final int extraLen = view.getUint16(cursor + 30, Endian.little);
    final int commentLen = view.getUint16(cursor + 32, Endian.little);
    final int localOffset = view.getUint32(cursor + 42, Endian.little);
    final String name = utf8.decode(
      archive.sublist(cursor + 46, cursor + 46 + nameLen),
    );
    cursor += 46 + nameLen + extraLen + commentLen;

    expect(view.getUint32(localOffset, Endian.little), 0x04034b50);
    final int localNameLen = view.getUint16(localOffset + 26, Endian.little);
    final int localExtraLen = view.getUint16(localOffset + 28, Endian.little);
    final int dataStart = localOffset + 30 + localNameLen + localExtraLen;
    final Uint8List rawPayload = archive.sublist(
      dataStart,
      dataStart + compressedSize,
    );
    final Uint8List decoded = method == 0
        ? rawPayload
        : Uint8List.fromList(ZLibDecoder(raw: true).convert(rawPayload));
    expect(decoded.length, uncompressedSize, reason: name);
    expect(ZipWriter.crc32(decoded), crc, reason: name);
    entries[name] = (
      method: method,
      flags: flags,
      extraLen: localExtraLen,
      bytes: decoded,
    );
  }
  expect(cursor, eocdOffset);
  return entries;
}

class _FailEpubBytesWriter extends AtomicFileWriter {
  bool fail = true;

  @override
  Future<void> writeBytesAtomically(File target, List<int> bytes) async {
    if (fail && target.path.endsWith('.epub')) {
      await File('${target.path}.tmp').writeAsBytes(<int>[1, 2, 3]);
      throw const FileSystemException('模拟 EPUB 写入失败');
    }
    await super.writeBytesAtomically(target, bytes);
  }
}

void main() {
  group('ZipWriter', () {
    test('CRC-32 匹配标准 IEEE 802.3 测试向量', () {
      expect(ZipWriter.crc32(const <int>[]), 0x00000000);
      expect(ZipWriter.crc32(ascii.encode('123456789')), 0xCBF43926);
    });

    test('支持 STORE/DEFLATE、UTF-8 文件名标志并拒绝非法或重复条目', () {
      const ZipWriter writer = ZipWriter();
      final Uint8List archive = writer.encode(<ZipEntry>[
        ZipEntry(
          name: 'plain.txt',
          bytes: utf8.encode('hello'),
          compress: false,
        ),
        ZipEntry(name: '目录/正文.txt', bytes: utf8.encode('中文正文内容' * 20)),
      ], modified: DateTime.utc(2026, 12, 10, 12, 30, 0));

      final entries = _parseZip(archive);
      expect(entries.keys.toList(), <String>['plain.txt', '目录/正文.txt']);
      expect(entries['plain.txt']!.method, 0);
      expect(entries['plain.txt']!.flags, 0);
      expect(utf8.decode(entries['plain.txt']!.bytes), 'hello');
      expect(entries['目录/正文.txt']!.method, 8);
      expect(entries['目录/正文.txt']!.flags, 0x0800);
      expect(utf8.decode(entries['目录/正文.txt']!.bytes), '中文正文内容' * 20);

      expect(
        () => writer.encode(<ZipEntry>[
          ZipEntry(name: '../escape.txt', bytes: const <int>[]),
        ]),
        throwsArgumentError,
      );
      expect(
        () => writer.encode(<ZipEntry>[
          ZipEntry(name: 'dup.txt', bytes: const <int>[]),
          ZipEntry(name: 'dup.txt', bytes: const <int>[]),
        ]),
        throwsArgumentError,
      );
    });
  });

  group('EpubBuilder', () {
    const EpubBuilder builder = EpubBuilder();

    test('整书 EPUB 符合 OCF mimetype 规范、保留空卷并正确转义 XML', () {
      final Uint8List epub = builder.buildBook(
        title: '风起 <长夜> & 归途',
        description: '备注 "引号" & <尖括号>',
        language: 'zh-CN',
        identifier: 'urn:uuid:11111111-2222-4333-8444-555555555555',
        modified: DateTime.utc(2026, 12, 10, 8, 9, 10),
        volumes: const <EpubVolume>[
          EpubVolume(
            title: '第一卷 <序>',
            chapters: <EpubChapter>[
              EpubChapter(
                title: '第一章 雨夜',
                text: '　　第一段 <a&b>。\n\n　　第二段\x00含非法控制符\x0B。',
              ),
              EpubChapter(title: '第二章 空章', text: ''),
            ],
          ),
          EpubVolume(title: '第二卷 空卷', chapters: <EpubChapter>[]),
        ],
      );

      // OCF 规范：offset 30 为 "mimetype"，offset 38 为未压缩的 "application/epub+zip"。
      expect(ascii.decode(epub.sublist(30, 38)), 'mimetype');
      expect(ascii.decode(epub.sublist(38, 58)), 'application/epub+zip');

      final entries = _parseZip(epub);
      expect(entries.keys.first, 'mimetype');
      expect(entries['mimetype']!.method, 0);
      expect(entries['mimetype']!.extraLen, 0);
      expect(utf8.decode(entries['mimetype']!.bytes), 'application/epub+zip');

      final String container = utf8.decode(
        entries['META-INF/container.xml']!.bytes,
      );
      expect(container, contains('full-path="OEBPS/content.opf"'));

      final String opf = utf8.decode(entries['OEBPS/content.opf']!.bytes);
      expect(opf, contains('version="3.0"'));
      expect(
        opf,
        contains(
          '<dc:identifier id="bookid">'
          'urn:uuid:11111111-2222-4333-8444-555555555555</dc:identifier>',
        ),
      );
      expect(opf, contains('<dc:title>风起 &lt;长夜&gt; &amp; 归途</dc:title>'));
      expect(
        opf,
        contains('<dc:description>备注 "引号" &amp; &lt;尖括号&gt;</dc:description>'),
      );
      expect(
        opf,
        contains(
          '<meta property="dcterms:modified">2026-12-10T08:09:10Z</meta>',
        ),
      );
      expect(opf, contains('properties="nav"'));
      expect(opf, contains('<itemref idref="vol_0001"/>'));
      expect(opf, contains('<itemref idref="ch_0001"/>'));
      expect(opf, contains('<itemref idref="ch_0002"/>'));
      expect(opf, contains('<itemref idref="vol_0002"/>'));

      final String nav = utf8.decode(entries['OEBPS/nav.xhtml']!.bytes);
      expect(nav, contains('epub:type="toc"'));
      expect(nav, contains('<h1>目录</h1>'));
      expect(nav, contains('<a href="vol_0001.xhtml">第一卷 &lt;序&gt;</a>'));
      expect(nav, contains('<a href="ch_0001.xhtml">第一章 雨夜</a>'));
      expect(nav, contains('<li><a href="vol_0002.xhtml">第二卷 空卷</a></li>'));
      // 空卷不得输出空 <ol></ol>。
      expect(nav, isNot(contains('<ol>\n      </ol>')));

      final String ncx = utf8.decode(entries['OEBPS/toc.ncx']!.bytes);
      expect(
        ncx,
        contains('content="urn:uuid:11111111-2222-4333-8444-555555555555"'),
      );
      expect(ncx, contains('playOrder="1"'));
      expect(ncx, contains('playOrder="4"'));

      final String ch1 = utf8.decode(entries['OEBPS/ch_0001.xhtml']!.bytes);
      expect(ch1, contains('<h1 class="chapter-title">第一章 雨夜</h1>'));
      expect(ch1, contains('<p>　　第一段 &lt;a&amp;b&gt;。</p>'));
      expect(ch1, contains('<p>　　第二段含非法控制符。</p>'));
      expect(ch1.contains('\x00'), isFalse);
      expect(ch1.contains('\x0B'), isFalse);

      final String ch2 = utf8.decode(entries['OEBPS/ch_0002.xhtml']!.bytes);
      expect(ch2, contains('<h1 class="chapter-title">第二章 空章</h1>'));
      expect(ch2, isNot(contains('<p>')));
    });

    test('单章与整卷 EPUB 生成完整目录与英文标题', () {
      final Uint8List chapterEpub = builder.buildChapter(
        bookTitle: 'Test Book',
        volumeTitle: 'Volume 1',
        chapterTitle: 'Chapter 1',
        text: 'Line one.\nLine two.',
        language: 'en',
        modified: DateTime.utc(2026, 12, 10, 0, 0, 0),
      );
      final chEntries = _parseZip(chapterEpub);
      expect(
        utf8.decode(chEntries['OEBPS/nav.xhtml']!.bytes),
        contains('<h1>Contents</h1>'),
      );
      expect(
        utf8.decode(chEntries['OEBPS/ch_0001.xhtml']!.bytes),
        contains('<p>Line one.</p>'),
      );
      expect(
        utf8.decode(chEntries['OEBPS/toc.ncx']!.bytes),
        contains('name="dtb:depth" content="1"'),
      );

      final Uint8List volumeEpub = builder.buildVolume(
        bookTitle: '长篇',
        volumeTitle: '卷一',
        chapters: const <EpubChapter>[
          EpubChapter(title: '甲', text: '正文甲'),
          EpubChapter(title: '乙', text: '正文乙'),
        ],
        modified: DateTime.utc(2026, 12, 10, 0, 0, 0),
      );
      final volEntries = _parseZip(volumeEpub);
      expect(
        utf8.decode(volEntries['OEBPS/content.opf']!.bytes),
        contains('<dc:title>长篇 · 卷一</dc:title>'),
      );
      expect(volEntries.containsKey('OEBPS/vol_0001.xhtml'), isTrue);
      expect(volEntries.containsKey('OEBPS/ch_0001.xhtml'), isTrue);
      expect(volEntries.containsKey('OEBPS/ch_0002.xhtml'), isTrue);
    });
  });

  group('ExportService TXT/EPUB 同目录与原子写保护', () {
    late Directory temp;
    late AppPaths paths;
    late String out;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('nww_epub_service_');
      paths = AppPaths(
        dataRoot: Directory('${temp.path}/data'),
        documentsRoot: Directory('${temp.path}/docs'),
      );
      await paths.ensureLayout();
      out = '${temp.path}/chosen';
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('同名 TXT 与 EPUB 在同一目录共存，重复 EPUB 自动加 (2) 且不覆盖', () async {
      final ExportService service = ExportService(
        paths,
        const AtomicFileWriter(),
      );
      final File txt = await service.exportChapter(
        bookTitle: '测试书',
        volumeTitle: '第一卷',
        chapterTitle: '第一章',
        text: '正文内容',
        format: ExportFormat.txt,
        outputDir: out,
      );
      final File epub1 = await service.exportChapter(
        bookTitle: '测试书',
        volumeTitle: '第一卷',
        chapterTitle: '第一章',
        text: '正文内容',
        format: ExportFormat.epub,
        outputDir: out,
      );
      final File epub2 = await service.exportChapter(
        bookTitle: '测试书',
        volumeTitle: '第一卷',
        chapterTitle: '第一章',
        text: '更新后的正文',
        format: ExportFormat.epub,
        outputDir: out,
      );

      expect(txt.parent.path, Directory(out).path);
      expect(txt.uri.pathSegments.last, '第一章.txt');
      expect(epub1.parent.path, Directory(out).path);
      expect(epub1.uri.pathSegments.last, '第一章.epub');
      expect(epub2.uri.pathSegments.last, '第一章 (2).epub');

      final parsed1 = _parseZip(await epub1.readAsBytes());
      final parsed2 = _parseZip(await epub2.readAsBytes());
      expect(
        utf8.decode(parsed1['OEBPS/ch_0001.xhtml']!.bytes),
        contains('正文内容'),
      );
      expect(
        utf8.decode(parsed2['OEBPS/ch_0001.xhtml']!.bytes),
        contains('更新后的正文'),
      );
    });

    test('EPUB 写失败清理本次临时文件且不破坏已有导出，恢复后可重试成功', () async {
      final _FailEpubBytesWriter writer = _FailEpubBytesWriter();
      final ExportService service = ExportService(paths, writer);
      final File existing = File('$out/测试书.epub');
      await existing.parent.create(recursive: true);
      await existing.writeAsBytes(<int>[9, 8, 7, 6]);

      await expectLater(
        service.exportBook(
          bookTitle: '测试书',
          volumes:
              const <
                ({
                  String volumeTitle,
                  List<({String title, String text})> chapters,
                })
              >[
                (
                  volumeTitle: '第一卷',
                  chapters: <({String title, String text})>[
                    (title: '第一章', text: '正文'),
                  ],
                ),
              ],
          format: ExportFormat.epub,
          outputDir: out,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await existing.readAsBytes(), <int>[9, 8, 7, 6]);
      expect(
        Directory(out).listSync().map((e) => e.uri.pathSegments.last).toList(),
        <String>['测试书.epub'],
      );

      writer.fail = false;
      final File retried = await service.exportBook(
        bookTitle: '测试书',
        volumes:
            const <
              ({
                String volumeTitle,
                List<({String title, String text})> chapters,
              })
            >[
              (
                volumeTitle: '第一卷',
                chapters: <({String title, String text})>[
                  (title: '第一章', text: '正文'),
                ],
              ),
            ],
        format: ExportFormat.epub,
        outputDir: out,
      );
      expect(retried.uri.pathSegments.last, '测试书 (2).epub');
      final parsed = _parseZip(await retried.readAsBytes());
      expect(utf8.decode(parsed['OEBPS/ch_0001.xhtml']!.bytes), contains('正文'));
    });
  });
}
