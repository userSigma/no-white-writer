import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/logging/app_logger.dart';
import 'package:no_white_writer/core/logging/error_reporting.dart';

import 'support/fake_platform.dart';
import 'support/widget_harness.dart';

void main() {
  test('AppLogger.recordError 同时写入 app.log 摘要与 error.log 完整堆栈', () async {
    final Directory temp = await Directory.systemTemp.createTemp('nww_errlog_');
    final Directory prevDir = AppLogger.instance.directoryPath.isEmpty
        ? temp
        : Directory(AppLogger.instance.directoryPath);
    final bool hadPrev = AppLogger.instance.directoryPath.isNotEmpty;
    addTearDown(() async {
      AppLogger.instance.resetForTest(hadPrev ? prevDir : null);
      if (temp.existsSync()) await temp.delete(recursive: true);
    });

    await AppLogger.instance.init(temp);
    final StackTrace stack = StackTrace.fromString(
      '#0 main (package:no_white_writer/main.dart:10:5)\n'
      '#1 _start (dart:isolate:99:3)',
    );
    AppLogger.instance.recordError(
      'test.boom',
      StateError('测试异常'),
      stack,
      <String, Object?>{'bookId': 'book-42'},
      true,
    );

    final File appLog = File(AppLogger.instance.appLogPath);
    final File errorLog = File(AppLogger.instance.errorLogPath);
    expect(appLog.existsSync(), isTrue);
    expect(errorLog.existsSync(), isTrue);

    final String appText = appLog.readAsStringSync();
    expect(appText, contains('ERROR | test.boom'));
    expect(appText, contains('Bad state: 测试异常'));

    final String errText = errorLog.readAsStringSync();
    expect(errText, contains('ERROR | test.boom'));
    expect(errText, contains('message: StateError: Bad state: 测试异常'));
    expect(errText, contains('bookId: book-42'));
    expect(errText, contains('package:no_white_writer/main.dart:10:5'));
    expect(AppLogger.instance.lastUncaughtError.value, contains('测试异常'));
  });

  test(
    'installGlobalErrorHandlers 捕获 FlutterError 与 PlatformDispatcher 异常',
    () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'nww_hooks_',
      );
      final Directory prevDir = AppLogger.instance.directoryPath.isEmpty
          ? temp
          : Directory(AppLogger.instance.directoryPath);
      final bool hadPrev = AppLogger.instance.directoryPath.isNotEmpty;
      final VoidCallback restore = installGlobalErrorHandlers(
        forwardToDefault: false,
      );
      addTearDown(() async {
        restore();
        AppLogger.instance.resetForTest(hadPrev ? prevDir : null);
        if (temp.existsSync()) await temp.delete(recursive: true);
      });

      await AppLogger.instance.init(temp);
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: ArgumentError('布局错误'),
          stack: StackTrace.current,
          library: 'widgets library',
        ),
      );
      final bool handled = PlatformDispatcher.instance.onError!(
        const FormatException('异步解析错误'),
        StackTrace.current,
      );
      expect(handled, isTrue);

      final String errText = File(AppLogger.instance.errorLogPath)
          .readAsStringSync();
      expect(errText, contains('flutter.error'));
      expect(errText, contains('布局错误'));
      expect(errText, contains('widgets library'));
      expect(errText, contains('platform.error'));
      expect(errText, contains('异步解析错误'));
    },
  );

  testWidgets('未捕获异常在主界面弹出非阻塞错误日志提示，可打开日志目录并关闭', (tester) async {
    final h = await widgetHarness(tester);
    final Directory logsDir = Directory(h.app.paths.logsDir);
    await tester.runAsync(() => AppLogger.instance.init(logsDir));
    addTearDown(() => AppLogger.instance.resetForTest());

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-error-notice')), findsNothing);
    AppLogger.instance.recordError(
      'runtime.boom',
      StateError('未捕获故障'),
      StackTrace.current,
      null,
      true,
    );
    await tester.pumpAndSettle();

    final errorDialog = find.byKey(const ValueKey('app-error-notice'));
    expect(errorDialog, findsOneWidget);
    expect(tester.widget<ContentDialog>(errorDialog), isA<ContentDialog>());
    expect(find.text('出现异常，已记录错误日志'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('app-error-open-logs')));
    await tester.pump();
    final platform = h.app.platform as FakePlatformServices;
    expect(platform.revealedPaths, contains(h.app.paths.logsDir));

    await tester.tap(find.byKey(const ValueKey('app-error-dismiss')));
    await tester.pumpAndSettle();
    expect(errorDialog, findsNothing);
    await finishWidget(tester, h);
  });
}
