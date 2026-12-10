import 'dart:io';

import 'package:flutter/foundation.dart';

import '../platform/path_utils.dart';

enum LogLevel { info, warn, error }

/// 滚动日志（PLAN.md §5.7 / §7.7）：
/// - `app.log`（+ `app.log.1..4`）：全量运行事件时间线（单行、单文件 512 KB）。
/// - `error.log`（+ `error.log.1..4`）：独立错误与崩溃日志，保留完整多行堆栈与上下文。
///
/// 同步写 + `flush: true`：量小且退出/异常路径可靠；日志自身失败绝不向上抛。
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  static const int maxBytes = 512 * 1024;
  static const int maxFiles = 5;

  Directory? _dir;

  /// 最近一次未捕获异常的简要说明，供 UI 层展示非阻塞错误提示条。
  final ValueNotifier<String?> lastUncaughtError = ValueNotifier<String?>(null);

  String get directoryPath => _dir?.path ?? '';
  String get appLogPath => _dir == null ? '' : pathJoin(_dir!.path, 'app.log');
  String get errorLogPath =>
      _dir == null ? '' : pathJoin(_dir!.path, 'error.log');

  Future<void> init(Directory logDir) async {
    _dir = logDir;
    await logDir.create(recursive: true);
  }

  /// 仅用于测试重置目录绑定与状态。
  @visibleForTesting
  void resetForTest([Directory? logDir]) {
    _dir = logDir;
    lastUncaughtError.value = null;
  }

  void clearUncaughtNotice() {
    lastUncaughtError.value = null;
  }

  void info(String event, [Object? details]) =>
      _write(LogLevel.info, event, details);
  void warn(String event, [Object? details]) =>
      _write(LogLevel.warn, event, details);
  void error(String event, [Object? details]) {
    _write(LogLevel.error, event, details);
    _writeErrorBlock(event: event, message: _stringify(details));
  }

  /// 记录结构化异常与完整堆栈；同时写入 `app.log` 摘要与 `error.log` 详情。
  void recordError(
    String event,
    Object error, [
    StackTrace? stackTrace,
    Map<String, Object?>? context,
    bool notifyUi = false,
  ]) {
    final String summary = '${error.runtimeType}: $error';
    final Map<String, Object?> inline = <String, Object?>{
      'error': summary,
      ...?context,
    };
    _write(LogLevel.error, event, inline);
    _writeErrorBlock(
      event: event,
      message: summary,
      context: context,
      stackTrace: stackTrace,
    );
    if (notifyUi) {
      lastUncaughtError.value = summary;
    }
  }

  void _write(LogLevel level, String event, Object? details) {
    final Directory? dir = _dir;
    if (dir == null) return;
    try {
      final File file = File(pathJoin(dir.path, 'app.log'));
      _rotateIfNeeded(file, 'app.log');
      final String detail = _stringify(details)
          .replaceAll(RegExp(r'[\r\n]+'), ' / ');
      final String line =
          '${_timestamp(DateTime.now())} | '
          '${level.name.toUpperCase().padRight(5)} | $event'
          '${detail.isEmpty ? '' : ' | $detail'}\n';
      file.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } catch (_) {
      // 日志自身失败不向上抛：写日志绝不能影响主流程。
    }
  }

  void _writeErrorBlock({
    required String event,
    required String message,
    Map<String, Object?>? context,
    StackTrace? stackTrace,
  }) {
    final Directory? dir = _dir;
    if (dir == null) return;
    try {
      final File file = File(pathJoin(dir.path, 'error.log'));
      _rotateIfNeeded(file, 'error.log');
      final StringBuffer buf = StringBuffer()
        ..writeln('${_timestamp(DateTime.now())} | ERROR | $event | pid=$pid');
      if (message.isNotEmpty) {
        buf.writeln('  message: $message');
      }
      if (context != null && context.isNotEmpty) {
        for (final MapEntry<String, Object?> entry in context.entries) {
          buf.writeln('  ${entry.key}: ${entry.value}');
        }
      }
      final String trace = stackTrace?.toString().trimRight() ?? '';
      if (trace.isNotEmpty) {
        buf.writeln('  stack:');
        for (final String line in trace.split('\n')) {
          buf.writeln('    ${line.trimRight()}');
        }
      }
      buf.writeln();
      file.writeAsStringSync(
        buf.toString(),
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 日志自身失败不向上抛。
    }
  }

  String _stringify(Object? details) =>
      details is String ? details : (details?.toString() ?? '');

  void _rotateIfNeeded(File file, String baseName) {
    if (!file.existsSync()) return;
    if (file.lengthSync() < maxBytes) return;
    final Directory dir = file.parent;
    final File oldest = File(pathJoin(dir.path, '$baseName.${maxFiles - 1}'));
    if (oldest.existsSync()) oldest.deleteSync();
    for (int i = maxFiles - 2; i >= 1; i--) {
      final File from = File(pathJoin(dir.path, '$baseName.$i'));
      if (from.existsSync()) {
        from.renameSync(pathJoin(dir.path, '$baseName.${i + 1}'));
      }
    }
    file.renameSync(pathJoin(dir.path, '$baseName.1'));
  }

  static String _timestamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${three(t.millisecond)}';
  }
}
