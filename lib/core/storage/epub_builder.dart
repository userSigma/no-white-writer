import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'zip_writer.dart';

/// EPUB 导出章节数据。
class EpubChapter {
  const EpubChapter({required this.title, required this.text});

  final String title;
  final String text;
}

/// EPUB 导出卷数据。
class EpubVolume {
  const EpubVolume({required this.title, required this.chapters});

  final String title;
  final List<EpubChapter> chapters;
}

/// EPUB 3.0（兼含 EPUB 2 NCX 目录）纯 Dart 打包器。
class EpubBuilder {
  const EpubBuilder({this.zip = const ZipWriter()});

  final ZipWriter zip;

  static const String _mimetypeContent = 'application/epub+zip';

  static const String _containerXml =
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<container version="1.0" '
      'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
      '  <rootfiles>\n'
      '    <rootfile full-path="OEBPS/content.opf" '
      'media-type="application/oebps-package+xml"/>\n'
      '  </rootfiles>\n'
      '</container>\n';

  static const String _stylesheet = '''
@charset "UTF-8";
body {
  margin: 1.2em 1em;
  line-height: 1.85;
  font-family: serif;
}
h1.volume-title {
  margin: 2.5em 0 1em;
  font-size: 1.5em;
  text-align: center;
  page-break-after: avoid;
}
h1.chapter-title {
  margin: 0.8em 0 1.4em;
  font-size: 1.3em;
  page-break-after: avoid;
}
p {
  margin: 0 0 0.85em 0;
  text-indent: 0;
}
nav#toc ol {
  padding-left: 1.4em;
}
nav#toc li {
  margin: 0.35em 0;
}
''';

  /// 整书 EPUB：按卷分页，卷下挂所属章，兼容空卷。
  Uint8List buildBook({
    required String title,
    required List<EpubVolume> volumes,
    String description = '',
    String language = 'zh-CN',
    String? identifier,
    DateTime? modified,
  }) {
    if (volumes.isEmpty) {
      throw ArgumentError.value(volumes, 'volumes', '整书 EPUB 至少需要一个卷');
    }
    final String safeTitle = _fallbackTitle(title, '未命名作品');
    final String lang = _normalizeLanguage(language);
    final List<_SpineItem> spine = <_SpineItem>[];
    final List<_TocNode> toc = <_TocNode>[];
    int chapterIndex = 0;

    for (int v = 0; v < volumes.length; v++) {
      final EpubVolume volume = volumes[v];
      final String volumeTitle = _fallbackTitle(volume.title, '未命名卷');
      final String volumeId = 'vol_${_pad4(v + 1)}';
      final String volumeHref = '$volumeId.xhtml';
      spine.add(
        _SpineItem(
          id: volumeId,
          href: volumeHref,
          xhtml: _volumeXhtml(volumeTitle, lang),
        ),
      );
      final List<_TocNode> children = <_TocNode>[];
      for (final EpubChapter chapter in volume.chapters) {
        chapterIndex++;
        final String chapterTitle = _fallbackTitle(chapter.title, '未命名章节');
        final String chapterId = 'ch_${_pad4(chapterIndex)}';
        final String chapterHref = '$chapterId.xhtml';
        spine.add(
          _SpineItem(
            id: chapterId,
            href: chapterHref,
            xhtml: _chapterXhtml(chapterTitle, chapter.text, lang),
          ),
        );
        children.add(_TocNode(title: chapterTitle, href: chapterHref));
      }
      toc.add(
        _TocNode(title: volumeTitle, href: volumeHref, children: children),
      );
    }

    return _package(
      title: safeTitle,
      description: description,
      language: lang,
      identifier: identifier,
      modified: modified,
      spine: spine,
      toc: toc,
      ncxDepth: 2,
    );
  }

  /// 整卷 EPUB：包含卷页与卷内全部章节。
  Uint8List buildVolume({
    required String bookTitle,
    required String volumeTitle,
    required List<EpubChapter> chapters,
    String language = 'zh-CN',
    String? identifier,
    DateTime? modified,
  }) {
    if (chapters.isEmpty) {
      throw ArgumentError.value(chapters, 'chapters', '整卷 EPUB 至少需要一个章节');
    }
    final String safeVolume = _fallbackTitle(volumeTitle, '未命名卷');
    final String trimmedBook = _sanitizeXmlText(bookTitle).trim();
    final String packageTitle = trimmedBook.isEmpty
        ? safeVolume
        : '$trimmedBook · $safeVolume';
    final String lang = _normalizeLanguage(language);

    final List<_SpineItem> spine = <_SpineItem>[
      _SpineItem(
        id: 'vol_0001',
        href: 'vol_0001.xhtml',
        xhtml: _volumeXhtml(safeVolume, lang),
      ),
    ];
    final List<_TocNode> children = <_TocNode>[];
    for (int i = 0; i < chapters.length; i++) {
      final EpubChapter chapter = chapters[i];
      final String chapterTitle = _fallbackTitle(chapter.title, '未命名章节');
      final String chapterId = 'ch_${_pad4(i + 1)}';
      final String chapterHref = '$chapterId.xhtml';
      spine.add(
        _SpineItem(
          id: chapterId,
          href: chapterHref,
          xhtml: _chapterXhtml(chapterTitle, chapter.text, lang),
        ),
      );
      children.add(_TocNode(title: chapterTitle, href: chapterHref));
    }

    return _package(
      title: packageTitle,
      description: '',
      language: lang,
      identifier: identifier,
      modified: modified,
      spine: spine,
      toc: <_TocNode>[
        _TocNode(title: safeVolume, href: 'vol_0001.xhtml', children: children),
      ],
      ncxDepth: 2,
    );
  }

  /// 单章 EPUB：正文直接作为首章，目录单条目直达。
  Uint8List buildChapter({
    required String bookTitle,
    required String volumeTitle,
    required String chapterTitle,
    required String text,
    String language = 'zh-CN',
    String? identifier,
    DateTime? modified,
  }) {
    final String safeChapter = _fallbackTitle(chapterTitle, '未命名章节');
    final String lang = _normalizeLanguage(language);
    final List<_SpineItem> spine = <_SpineItem>[
      _SpineItem(
        id: 'ch_0001',
        href: 'ch_0001.xhtml',
        xhtml: _chapterXhtml(safeChapter, text, lang),
      ),
    ];
    final List<_TocNode> toc = <_TocNode>[
      _TocNode(title: safeChapter, href: 'ch_0001.xhtml'),
    ];
    return _package(
      title: safeChapter,
      description: '',
      language: lang,
      identifier: identifier,
      modified: modified,
      spine: spine,
      toc: toc,
      ncxDepth: 1,
    );
  }

  Uint8List _package({
    required String title,
    required String description,
    required String language,
    required String? identifier,
    required DateTime? modified,
    required List<_SpineItem> spine,
    required List<_TocNode> toc,
    required int ncxDepth,
  }) {
    final DateTime utc = (modified ?? DateTime.now()).toUtc();
    final String uid =
        (identifier != null && _sanitizeXmlText(identifier).trim().isNotEmpty)
        ? _sanitizeXmlText(identifier).trim()
        : _generateUuidUrn();
    final String modifiedStamp = _formatIsoUtc(utc);

    final String opf = _contentOpf(
      uid: uid,
      title: title,
      description: _sanitizeXmlText(description).trim(),
      language: language,
      modifiedStamp: modifiedStamp,
      spine: spine,
    );
    final String nav = _navXhtml(title: title, language: language, toc: toc);
    final String ncx = _tocNcx(
      uid: uid,
      title: title,
      depth: ncxDepth,
      toc: toc,
    );

    final List<ZipEntry> entries = <ZipEntry>[
      // EPUB OCF 规范要求 mimetype 必须是首个条目且不压缩（STORE）。
      ZipEntry(
        name: 'mimetype',
        bytes: ascii.encode(_mimetypeContent),
        compress: false,
      ),
      ZipEntry(
        name: 'META-INF/container.xml',
        bytes: utf8.encode(_containerXml),
      ),
      ZipEntry(name: 'OEBPS/content.opf', bytes: utf8.encode(opf)),
      ZipEntry(name: 'OEBPS/nav.xhtml', bytes: utf8.encode(nav)),
      ZipEntry(name: 'OEBPS/toc.ncx', bytes: utf8.encode(ncx)),
      ZipEntry(name: 'OEBPS/style.css', bytes: utf8.encode(_stylesheet)),
      for (final _SpineItem item in spine)
        ZipEntry(name: 'OEBPS/${item.href}', bytes: utf8.encode(item.xhtml)),
    ];
    return zip.encode(entries, modified: utc);
  }

  String _contentOpf({
    required String uid,
    required String title,
    required String description,
    required String language,
    required String modifiedStamp,
    required List<_SpineItem> spine,
  }) {
    final StringBuffer out = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
        'unique-identifier="bookid" xml:lang="${_escapeAttr(language)}">',
      )
      ..writeln('  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">')
      ..writeln(
        '    <dc:identifier id="bookid">${_escapeText(uid)}</dc:identifier>',
      )
      ..writeln('    <dc:title>${_escapeText(title)}</dc:title>')
      ..writeln('    <dc:language>${_escapeText(language)}</dc:language>');
    if (description.isNotEmpty) {
      out.writeln(
        '    <dc:description>${_escapeText(description)}</dc:description>',
      );
    }
    out
      ..writeln('    <meta property="dcterms:modified">$modifiedStamp</meta>')
      ..writeln('  </metadata>')
      ..writeln('  <manifest>')
      ..writeln(
        '    <item id="nav" href="nav.xhtml" '
        'media-type="application/xhtml+xml" properties="nav"/>',
      )
      ..writeln(
        '    <item id="ncx" href="toc.ncx" '
        'media-type="application/x-dtbncx+xml"/>',
      )
      ..writeln('    <item id="css" href="style.css" media-type="text/css"/>');
    for (final _SpineItem item in spine) {
      out.writeln(
        '    <item id="${item.id}" href="${item.href}" '
        'media-type="application/xhtml+xml"/>',
      );
    }
    out
      ..writeln('  </manifest>')
      ..writeln('  <spine toc="ncx">');
    for (final _SpineItem item in spine) {
      out.writeln('    <itemref idref="${item.id}"/>');
    }
    out
      ..writeln('  </spine>')
      ..writeln('</package>');
    return out.toString();
  }

  String _navXhtml({
    required String title,
    required String language,
    required List<_TocNode> toc,
  }) {
    final String heading = language.toLowerCase().startsWith('en')
        ? 'Contents'
        : '目录';
    final StringBuffer out = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<!DOCTYPE html>')
      ..writeln(
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xmlns:epub="http://www.idpf.org/2007/ops" '
        'xml:lang="${_escapeAttr(language)}">',
      )
      ..writeln('  <head>')
      ..writeln('    <meta charset="utf-8"/>')
      ..writeln('    <title>${_escapeText(title)}</title>')
      ..writeln('    <link rel="stylesheet" type="text/css" href="style.css"/>')
      ..writeln('  </head>')
      ..writeln('  <body>')
      ..writeln('    <nav epub:type="toc" id="toc">')
      ..writeln('      <h1>${_escapeText(heading)}</h1>')
      ..writeln('      <ol>');
    for (final _TocNode node in toc) {
      _writeNavNode(out, node, 8);
    }
    out
      ..writeln('      </ol>')
      ..writeln('    </nav>')
      ..writeln('  </body>')
      ..writeln('</html>');
    return out.toString();
  }

  void _writeNavNode(StringBuffer out, _TocNode node, int indent) {
    final String pad = ' ' * indent;
    if (node.children.isEmpty) {
      out.writeln(
        '$pad<li><a href="${node.href}">${_escapeText(node.title)}</a></li>',
      );
      return;
    }
    out
      ..writeln('$pad<li>')
      ..writeln('$pad  <a href="${node.href}">${_escapeText(node.title)}</a>')
      ..writeln('$pad  <ol>');
    for (final _TocNode child in node.children) {
      _writeNavNode(out, child, indent + 4);
    }
    out
      ..writeln('$pad  </ol>')
      ..writeln('$pad</li>');
  }

  String _tocNcx({
    required String uid,
    required String title,
    required int depth,
    required List<_TocNode> toc,
  }) {
    final StringBuffer out = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">',
      )
      ..writeln('  <head>')
      ..writeln('    <meta name="dtb:uid" content="${_escapeAttr(uid)}"/>')
      ..writeln('    <meta name="dtb:depth" content="$depth"/>')
      ..writeln('    <meta name="dtb:totalPageCount" content="0"/>')
      ..writeln('    <meta name="dtb:maxPageNumber" content="0"/>')
      ..writeln('  </head>')
      ..writeln('  <docTitle><text>${_escapeText(title)}</text></docTitle>')
      ..writeln('  <navMap>');
    int playOrder = 0;
    void writePoint(_TocNode node, int indent) {
      playOrder++;
      final String pad = ' ' * indent;
      out
        ..writeln(
          '$pad<navPoint id="navPoint-$playOrder" playOrder="$playOrder">',
        )
        ..writeln(
          '$pad  <navLabel><text>${_escapeText(node.title)}</text></navLabel>',
        )
        ..writeln('$pad  <content src="${node.href}"/>');
      for (final _TocNode child in node.children) {
        writePoint(child, indent + 2);
      }
      out.writeln('$pad</navPoint>');
    }

    for (final _TocNode node in toc) {
      writePoint(node, 4);
    }
    out
      ..writeln('  </navMap>')
      ..writeln('</ncx>');
    return out.toString();
  }

  String _volumeXhtml(String volumeTitle, String language) {
    final String escaped = _escapeText(volumeTitle);
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xml:lang="${_escapeAttr(language)}">\n'
        '  <head>\n'
        '    <meta charset="utf-8"/>\n'
        '    <title>$escaped</title>\n'
        '    <link rel="stylesheet" type="text/css" href="style.css"/>\n'
        '  </head>\n'
        '  <body>\n'
        '    <section>\n'
        '      <h1 class="volume-title">$escaped</h1>\n'
        '    </section>\n'
        '  </body>\n'
        '</html>\n';
  }

  String _chapterXhtml(String chapterTitle, String rawText, String language) {
    final String escapedTitle = _escapeText(chapterTitle);
    final String normalized = _sanitizeXmlText(rawText)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final StringBuffer body = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<!DOCTYPE html>')
      ..writeln(
        '<html xmlns="http://www.w3.org/1999/xhtml" '
        'xml:lang="${_escapeAttr(language)}">',
      )
      ..writeln('  <head>')
      ..writeln('    <meta charset="utf-8"/>')
      ..writeln('    <title>$escapedTitle</title>')
      ..writeln('    <link rel="stylesheet" type="text/css" href="style.css"/>')
      ..writeln('  </head>')
      ..writeln('  <body>')
      ..writeln('    <section>')
      ..writeln('      <h1 class="chapter-title">$escapedTitle</h1>');
    for (final String line in normalized.split('\n')) {
      if (line.isEmpty) continue;
      body.writeln('      <p>${_escapeText(line)}</p>');
    }
    body
      ..writeln('    </section>')
      ..writeln('  </body>')
      ..writeln('</html>');
    return body.toString();
  }

  static String _fallbackTitle(String raw, String fallback) {
    final String cleaned = _sanitizeXmlText(raw).trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _normalizeLanguage(String raw) {
    final String cleaned = _sanitizeXmlText(raw).trim();
    if (cleaned.isEmpty ||
        !RegExp(r'^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*$').hasMatch(cleaned)) {
      return 'zh-CN';
    }
    return cleaned;
  }

  /// 剔除 XML 1.0 非法控制字符，防止任意正文触发电子书阅读器解析错误。
  static String _sanitizeXmlText(String input) {
    final StringBuffer out = StringBuffer();
    for (final int rune in input.runes) {
      final bool valid =
          rune == 0x09 ||
          rune == 0x0A ||
          rune == 0x0D ||
          (rune >= 0x20 && rune <= 0xD7FF) ||
          (rune >= 0xE000 && rune <= 0xFFFD) ||
          (rune >= 0x10000 && rune <= 0x10FFFF);
      if (valid) out.writeCharCode(rune);
    }
    return out.toString();
  }

  static String _escapeText(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _escapeAttr(String value) =>
      _escapeText(value).replaceAll('"', '&quot;').replaceAll("'", '&#39;');

  static String _pad4(int value) => value.toString().padLeft(4, '0');

  static String _formatIsoUtc(DateTime utc) {
    String two(int n) => n.toString().padLeft(2, '0');
    final String year = utc.year.toString().padLeft(4, '0');
    return '$year-${two(utc.month)}-${two(utc.day)}'
        'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
  }

  static String _generateUuidUrn() {
    final Random rng = Random.secure();
    final List<int> b = List<int>.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0F) | 0x40; // UUID v4
    b[8] = (b[8] & 0x3F) | 0x80; // RFC 4122 variant
    String hex(int start, int end) => b
        .sublist(start, end)
        .map((int v) => v.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'urn:uuid:${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-'
        '${hex(8, 10)}-${hex(10, 16)}';
  }
}

class _SpineItem {
  const _SpineItem({required this.id, required this.href, required this.xhtml});

  final String id;
  final String href;
  final String xhtml;
}

class _TocNode {
  const _TocNode({
    required this.title,
    required this.href,
    this.children = const <_TocNode>[],
  });

  final String title;
  final String href;
  final List<_TocNode> children;
}
