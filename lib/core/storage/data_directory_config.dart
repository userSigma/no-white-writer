import 'dart:convert';
import 'dart:io';

import '../logging/app_logger.dart';
import '../platform/path_utils.dart';
import 'atomic_file_writer.dart';

/// 默认数据目录文件夹名：`<系统文档文件夹>\No White Writer`。
const String defaultDataFolderName = 'No White Writer';

/// 启动期定位自定义数据目录的轻量配置文件名（存放于固定用户配置目录）。
const String storageLocationFileName = 'storage_location.json';

/// 规范化目录路径：去首尾空白、统一分隔符并移除多余末尾分隔符（保留根路径）。
String normalizeDirectoryPath(String rawPath, {bool? windows}) {
  final bool isWin = windows ?? Platform.isWindows;
  String normalized = rawPath.trim();
  if (normalized.isEmpty) return '';
  final String sep = isWin ? r'\' : '/';
  if (isWin) {
    normalized = normalized.replaceAll('/', r'\');
  }
  while (normalized.length > 1 && normalized.endsWith(sep)) {
    // Windows 盘符根（如 C:\）保留末尾反斜杠。
    if (isWin && normalized.length == 3 && normalized[1] == ':') {
      break;
    }
    // Windows UNC 前缀（\\）不截断。
    if (isWin && normalized == r'\\') {
      break;
    }
    normalized = normalized.substring(0, normalized.length - 1);
  }
  return normalized;
}

/// 比较两个目录路径是否指向同一位置（Windows 默认忽略大小写）。
bool isSameDirectoryPath(
  String a,
  String b, {
  bool? caseInsensitive,
  bool? windows,
}) {
  final bool isWin = windows ?? Platform.isWindows;
  final bool ignoreCase = caseInsensitive ?? isWin;
  String left = normalizeDirectoryPath(a, windows: isWin);
  String right = normalizeDirectoryPath(b, windows: isWin);
  if (ignoreCase) {
    left = left.toLowerCase();
    right = right.toLowerCase();
  }
  return left.isNotEmpty && left == right;
}

/// 判断两个目录是否存在严格父子嵌套关系（相等返回 false）。
bool isNestedDirectoryPath(
  String a,
  String b, {
  bool? caseInsensitive,
  bool? windows,
}) {
  final bool isWin = windows ?? Platform.isWindows;
  final bool ignoreCase = caseInsensitive ?? isWin;
  final String sep = isWin ? r'\' : '/';
  String left = normalizeDirectoryPath(a, windows: isWin);
  String right = normalizeDirectoryPath(b, windows: isWin);
  if (left.isEmpty || right.isEmpty) return false;
  if (ignoreCase) {
    left = left.toLowerCase();
    right = right.toLowerCase();
  }
  if (left == right) return false;
  bool isChildOf(String child, String parent) {
    final String prefix = parent.endsWith(sep) ? parent : '$parent$sep';
    return child.startsWith(prefix);
  }

  return isChildOf(left, right) || isChildOf(right, left);
}

/// 读写固定位置的数据目录指针文件 `storage_location.json`。
///
/// 指针文件位于系统应用配置目录，不随自定义数据目录移动，保证重启后能定位用户选择的目录。
class DataDirectoryStore {
  DataDirectoryStore(
    this.configRoot, [
    this._writer = const AtomicFileWriter(),
  ]);

  final Directory configRoot;
  final AtomicFileWriter _writer;

  File get configFile =>
      File(pathJoin(configRoot.path, storageLocationFileName));

  Future<String?> loadCustomDirectory() async {
    final File file = configFile;
    if (!file.existsSync()) return null;
    try {
      final Object? decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('storage_location.json 顶层不是对象');
      }
      final Object? raw = decoded['dataDirectory'];
      if (raw == null) return null;
      if (raw is! String) {
        throw const FormatException('dataDirectory 不是字符串');
      }
      final String trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    } catch (error) {
      AppLogger.instance.error('dataDir.config.load.failed', <String, Object?>{
        'path': file.path,
        'error': '$error',
      });
      return null;
    }
  }

  Future<void> saveCustomDirectory(String? directoryPath) async {
    final String trimmed = (directoryPath ?? '').trim();
    final String? value = trimmed.isEmpty ? null : trimmed;
    await configRoot.create(recursive: true);
    final String raw = const JsonEncoder.withIndent('  ')
        .convert(<String, Object?>{'schemaVersion': 1, 'dataDirectory': value});
    await _writer.writeAtomically(configFile, raw);
  }
}
