import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 单个 ZIP 归档条目。
class ZipEntry {
  const ZipEntry({
    required this.name,
    required this.bytes,
    this.compress = true,
  });

  /// 归档内相对路径（使用 `/` 分隔，不含前导斜杠或 `..`）。
  final String name;
  final List<int> bytes;

  /// `true` 使用 DEFLATE（method 8），`false` 使用 STORE（method 0）。
  final bool compress;
}

/// 纯 Dart 标准 ZIP 写入器，零三方依赖；满足 EPUB OCF 对 `mimetype` 无压缩、
/// 无 extra field 且位于首条目的规范要求。
class ZipWriter {
  const ZipWriter();

  static const int _localFileHeaderSignature = 0x04034b50;
  static const int _centralDirectoryHeaderSignature = 0x02014b50;
  static const int _endOfCentralDirectorySignature = 0x06054b50;
  static const int _versionMadeBy = 20;
  static const int _versionNeeded = 20;
  static const int _utf8Flag = 0x0800;
  static const int _methodStore = 0;
  static const int _methodDeflate = 8;

  static final List<int> _crc32Table = List<int>.generate(256, (int i) {
    int c = i;
    for (int k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
    }
    return c & 0xFFFFFFFF;
  }, growable: false);

  /// 标准 IEEE 802.3 CRC-32 校验值（无符号 32 位）。
  static int crc32(List<int> data) {
    int crc = 0xFFFFFFFF;
    for (int i = 0; i < data.length; i++) {
      crc = _crc32Table[(crc ^ data[i]) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  /// 将条目顺序打包为完整 ZIP 字节序列。
  Uint8List encode(List<ZipEntry> entries, {DateTime? modified}) {
    if (entries.length > 0xFFFF) {
      throw RangeError('ZIP 条目数量超过标准格式上限');
    }
    final DateTime utc = (modified ?? DateTime.now()).toUtc();
    final ({int time, int date}) stamp = _dosTimestamp(utc);
    final ZLibEncoder deflater = ZLibEncoder(raw: true);

    final BytesBuilder out = BytesBuilder(copy: false);
    final List<_CentralRecord> records = <_CentralRecord>[];
    final Set<String> seenNames = <String>{};

    for (final ZipEntry entry in entries) {
      _validateName(entry.name);
      if (!seenNames.add(entry.name)) {
        throw ArgumentError.value(entry.name, 'name', 'ZIP 条目路径重复');
      }
      final List<int> nameBytes = utf8.encode(entry.name);
      if (nameBytes.length > 0xFFFF) {
        throw RangeError('ZIP 条目名长度超过上限');
      }
      final bool hasNonAscii = nameBytes.any((int b) => b >= 0x80);
      final int flags = hasNonAscii ? _utf8Flag : 0;
      final int method = entry.compress ? _methodDeflate : _methodStore;
      final List<int> uncompressed = entry.bytes;
      final List<int> payload = entry.compress
          ? deflater.convert(uncompressed)
          : uncompressed;
      if (uncompressed.length > 0xFFFFFFFF || payload.length > 0xFFFFFFFF) {
        throw RangeError('ZIP 单条目大小超过标准格式上限');
      }
      final int localOffset = out.length;
      if (localOffset > 0xFFFFFFFF) {
        throw RangeError('ZIP 归档大小超过标准格式上限');
      }
      final int crc = crc32(uncompressed);

      final ByteData local = ByteData(30)
        ..setUint32(0, _localFileHeaderSignature, Endian.little)
        ..setUint16(4, _versionNeeded, Endian.little)
        ..setUint16(6, flags, Endian.little)
        ..setUint16(8, method, Endian.little)
        ..setUint16(10, stamp.time, Endian.little)
        ..setUint16(12, stamp.date, Endian.little)
        ..setUint32(14, crc, Endian.little)
        ..setUint32(18, payload.length, Endian.little)
        ..setUint32(22, uncompressed.length, Endian.little)
        ..setUint16(26, nameBytes.length, Endian.little)
        ..setUint16(28, 0, Endian.little);
      out
        ..add(local.buffer.asUint8List())
        ..add(nameBytes)
        ..add(payload);

      records.add(
        _CentralRecord(
          nameBytes: nameBytes,
          flags: flags,
          method: method,
          crc: crc,
          compressedSize: payload.length,
          uncompressedSize: uncompressed.length,
          localHeaderOffset: localOffset,
        ),
      );
    }

    final int centralOffset = out.length;
    if (centralOffset > 0xFFFFFFFF) {
      throw RangeError('ZIP 中央目录偏移超过标准格式上限');
    }

    for (final _CentralRecord record in records) {
      final ByteData central = ByteData(46)
        ..setUint32(0, _centralDirectoryHeaderSignature, Endian.little)
        ..setUint16(4, _versionMadeBy, Endian.little)
        ..setUint16(6, _versionNeeded, Endian.little)
        ..setUint16(8, record.flags, Endian.little)
        ..setUint16(10, record.method, Endian.little)
        ..setUint16(12, stamp.time, Endian.little)
        ..setUint16(14, stamp.date, Endian.little)
        ..setUint32(16, record.crc, Endian.little)
        ..setUint32(20, record.compressedSize, Endian.little)
        ..setUint32(24, record.uncompressedSize, Endian.little)
        ..setUint16(28, record.nameBytes.length, Endian.little)
        ..setUint16(30, 0, Endian.little)
        ..setUint16(32, 0, Endian.little)
        ..setUint16(34, 0, Endian.little)
        ..setUint16(36, 0, Endian.little)
        ..setUint32(38, 0, Endian.little)
        ..setUint32(42, record.localHeaderOffset, Endian.little);
      out
        ..add(central.buffer.asUint8List())
        ..add(record.nameBytes);
    }

    final int centralSize = out.length - centralOffset;
    if (centralSize > 0xFFFFFFFF) {
      throw RangeError('ZIP 中央目录大小超过标准格式上限');
    }

    final ByteData eocd = ByteData(22)
      ..setUint32(0, _endOfCentralDirectorySignature, Endian.little)
      ..setUint16(4, 0, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, records.length, Endian.little)
      ..setUint16(10, records.length, Endian.little)
      ..setUint32(12, centralSize, Endian.little)
      ..setUint32(16, centralOffset, Endian.little)
      ..setUint16(20, 0, Endian.little);
    out.add(eocd.buffer.asUint8List());
    return out.takeBytes();
  }

  static void _validateName(String name) {
    if (name.isEmpty ||
        name.startsWith('/') ||
        name.endsWith('/') ||
        name.contains('\\')) {
      throw ArgumentError.value(name, 'name', 'ZIP 条目路径非法');
    }
    for (final String segment in name.split('/')) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        throw ArgumentError.value(name, 'name', 'ZIP 条目路径包含非法段');
      }
    }
  }

  static ({int time, int date}) _dosTimestamp(DateTime utc) {
    final int year = utc.year.clamp(1980, 2107);
    final int time =
        ((utc.hour & 0x1F) << 11) |
        ((utc.minute & 0x3F) << 5) |
        ((utc.second ~/ 2) & 0x1F);
    final int date =
        (((year - 1980) & 0x7F) << 9) |
        ((utc.month & 0x0F) << 5) |
        (utc.day & 0x1F);
    return (time: time, date: date);
  }
}

class _CentralRecord {
  const _CentralRecord({
    required this.nameBytes,
    required this.flags,
    required this.method,
    required this.crc,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
  });

  final List<int> nameBytes;
  final int flags;
  final int method;
  final int crc;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
}
