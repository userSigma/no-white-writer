import 'dart:async';
import 'dart:ui' show ErrorCallback, PlatformDispatcher;

import 'package:flutter/foundation.dart';

import 'app_logger.dart';

/// 注册全局 Flutter 与平台异步未捕获错误钩子（PLAN.md §5.7）。
///
/// 返回清理函数，便于测试在结束后还原既有全局回调。
VoidCallback installGlobalErrorHandlers({
  AppLogger? logger,
  bool forwardToDefault = !kReleaseMode,
}) {
  final AppLogger target = logger ?? AppLogger.instance;
  final FlutterExceptionHandler? previousFlutter = FlutterError.onError;
  final ErrorCallback? previousPlatform = PlatformDispatcher.instance.onError;

  FlutterError.onError = (FlutterErrorDetails details) {
    final Map<String, Object?> context = <String, Object?>{
      if (details.library != null) 'library': details.library,
      if (details.context != null) 'context': details.context.toString(),
      'silent': details.silent,
    };
    target.recordError(
      'flutter.error',
      details.exception,
      details.stack,
      context,
      !details.silent,
    );
    if (forwardToDefault) {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    target.recordError('platform.error', error, stack, null, true);
    if (forwardToDefault && previousPlatform != null) {
      return previousPlatform(error, stack);
    }
    return true;
  };

  return () {
    FlutterError.onError = previousFlutter;
    PlatformDispatcher.instance.onError = previousPlatform;
  };
}

/// 在受保护的 Zone 中执行应用入口，捕获任何未处理异步异常并写入错误日志。
void runWithErrorLogging(Future<void> Function() body, {AppLogger? logger}) {
  final AppLogger target = logger ?? AppLogger.instance;
  runZonedGuarded<void>(
    () {
      unawaited(body());
    },
    (Object error, StackTrace stack) {
      target.recordError('zone.error', error, stack, null, true);
    },
  );
}
