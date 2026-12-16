import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/platform/platform_services.dart';
import 'package:no_white_writer/core/platform/platform_services_io.dart';
import 'package:no_white_writer/core/storage/app_paths.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/core/storage/library_store.dart';
import 'package:no_white_writer/state/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('窗口命令走原生关闭而非销毁，外部窗口状态同步', () async {
    const channel = MethodChannel('window_manager');
    final calls = <String>[];
    var maximized = false;
    var fullScreen = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'isMaximized':
              return maximized;
            case 'isFullScreen':
              return fullScreen;
            case 'maximize':
              maximized = true;
            case 'unmaximize':
              maximized = false;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final platform = IoPlatformServices();
    await platform.minimizeWindow();
    await platform.startWindowDrag();
    await platform.toggleWindowMaximized();
    expect(platform.windowState.value.maximized, isTrue);
    await platform.toggleWindowMaximized();
    expect(platform.windowState.value.maximized, isFalse);
    maximized = true;
    platform.onWindowMaximize();
    await Future<void>.delayed(Duration.zero);
    expect(platform.windowState.value.maximized, isTrue);
    fullScreen = true;
    platform.onWindowEnterFullScreen();
    await Future<void>.delayed(Duration.zero);
    expect(platform.windowState.value.fullScreen, isTrue);
    final maximizeCount = calls
        .where((c) => c == 'maximize' || c == 'unmaximize')
        .length;
    await platform.toggleWindowMaximized();
    expect(
      calls.where((c) => c == 'maximize' || c == 'unmaximize').length,
      maximizeCount,
    );
    await platform.requestWindowClose();
    expect(calls, containsAll(['minimize', 'startDragging', 'close']));
    expect(calls, isNot(contains('destroy')));
  });

  test('桌面显示前隐藏原生标题栏且不移除原生缩放框架', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('window_manager');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'isMaximized' ||
              call.method == 'isFullScreen' ||
              call.method == 'isMinimized') {
            return false;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await IoPlatformServices().initialize();
    final hidden = calls
        .where((call) => call.method == 'setTitleBarStyle')
        .toList();
    expect(hidden, hasLength(1));
    expect(hidden.single.arguments, {
      'titleBarStyle': 'hidden',
      'windowButtonVisibility': false,
    });
    expect(
      calls.indexOf(hidden.single),
      lessThan(calls.indexWhere((call) => call.method == 'show')),
    );
    expect(calls.where((call) => call.method == 'setAsFrameless'), isEmpty);
  });

  test('最大化启动时先设边界再最大化并显示，从不误触发还原且状态同步为最大化', () async {
    final calls = <MethodCall>[];
    var maximizeCalls = 0;
    const channel = MethodChannel('window_manager');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'maximize':
              maximizeCalls++;
              return null;
            case 'isMaximized':
              // 模拟 Win32 SC_MAXIMIZE 异步投递队列：首次查询仍可能短暂返回 false。
              return false;
            case 'isFullScreen':
            case 'isMinimized':
              return false;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final platform = IoPlatformServices();
    await platform.initialize(
      geometry: const WindowGeometry(
        x: 100,
        y: 80,
        width: 1024,
        height: 700,
        maximized: true,
      ),
      maximized: true,
    );
    final methods = calls.map((c) => c.method).toList();
    expect(maximizeCalls, 1);
    expect(methods, isNot(contains('unmaximize')));
    expect(methods, isNot(contains('restore')));
    expect(methods.indexOf('setBounds'), lessThan(methods.indexOf('maximize')));
    expect(methods.indexOf('maximize'), lessThan(methods.indexOf('show')));
    expect(platform.windowState.value.maximized, isTrue);
  });

  test('最大化状态下保存窗口几何时保留非最大化时的还原尺寸与位置', () async {
    final dir = await Directory.systemTemp.createTemp('nww_win_geom_');
    addTearDown(() => dir.delete(recursive: true));
    final paths = AppPaths(dataRoot: dir, documentsRoot: dir);
    await paths.ensureLayout();
    final store = SettingsStore(paths, const AtomicFileWriter());
    final controller = SettingsController(store: store, initial: AppSettings());

    controller.rememberGeometry(120, 90, 1080, 720, maximized: false);
    controller.rememberGeometry(-8, -8, 1936, 1056, maximized: true);

    expect(controller.settings.windowMaximized, isTrue);
    expect(controller.settings.windowX, 120);
    expect(controller.settings.windowY, 90);
    expect(controller.settings.windowWidth, 1080);
    expect(controller.settings.windowHeight, 720);
  });
}
