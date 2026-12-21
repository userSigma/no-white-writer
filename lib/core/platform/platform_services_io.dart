import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, PlatformDispatcher, Rect, Size;

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../storage/data_directory_config.dart';
import 'android_platform_bridge.dart';
import 'path_utils.dart';
import 'platform_services.dart';

/// 桌面与移动端实现（PLAN.md §5.5）。窗口 API 只在 `_isDesktop` 分支调用，
/// 移动端构建时不会执行任何 window_manager 逻辑。
class IoPlatformServices with WindowListener implements PlatformServices {
  IoPlatformServices({
    this._androidBridge = const AndroidPlatformBridge(),
    @visibleForTesting this._isAndroidOverride,
  });

  static const String appFolderName = defaultDataFolderName;
  static const String exportFolderName = '不白写作';
  static const String _androidFallbackDocumentsPath =
      '/storage/emulated/0/Documents';
  static const String _androidFallbackDownloadsPath =
      '/storage/emulated/0/Download';
  static const Size minWindowSize = Size(800, 600);
  static const Size defaultWindowSize = Size(800, 600);

  final AndroidPlatformBridge _androidBridge;
  final bool? _isAndroidOverride;

  bool get _isAndroid => _isAndroidOverride ?? Platform.isAndroid;

  bool get _isDesktop => _isAndroidOverride == true
      ? false
      : (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  @override
  bool get isMobile => _isAndroid || (!_isDesktop && Platform.isIOS);

  @override
  bool get requiresStoragePermission => _isAndroid;

  @override
  bool get usesDirectExport => _isAndroid;

  @override
  bool get supportsShareFile => _isAndroid;

  @override
  bool get supportsRevealInFileManager => _isDesktop;

  @override
  bool get usesInstanceLockFile => _isDesktop;

  String _joinPlatformPath(String base, String name) {
    if (_isAndroid) {
      if (base.endsWith('/')) return '$base$name';
      return '$base/$name';
    }
    return pathJoin(base, name);
  }

  final _windowState = ValueNotifier(const DesktopWindowState());
  bool _listening = false;

  @override
  bool get supportsCustomTitleBar => _isDesktop;
  @override
  ValueListenable<DesktopWindowState> get windowState => _windowState;

  Future<void> _syncWindowState() async {
    _windowState.value = DesktopWindowState(
      maximized: await windowManager.isMaximized(),
      fullScreen: await windowManager.isFullScreen(),
    );
  }

  @override
  void onWindowMaximize() => _syncWindowState();
  @override
  void onWindowUnmaximize() => _syncWindowState();
  @override
  void onWindowRestore() => _syncWindowState();
  @override
  void onWindowEnterFullScreen() => _syncWindowState();
  @override
  void onWindowLeaveFullScreen() => _syncWindowState();

  @override
  Future<void> minimizeWindow() async {
    if (_isDesktop) await windowManager.minimize();
  }

  @override
  Future<void> toggleWindowMaximized() async {
    if (!_isDesktop || await windowManager.isFullScreen()) return;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    await _syncWindowState();
  }

  @override
  Future<void> startWindowDrag() async {
    if (_isDesktop) await windowManager.startDragging();
  }

  @override
  Future<void> requestWindowClose() async {
    if (_isDesktop) await windowManager.close();
  }

  @override
  String get platformLabel =>
      _isAndroidOverride == true ? 'android' : Platform.operatingSystem;

  @override
  Future<void> initialize({
    WindowGeometry? geometry,
    bool maximized = false,
  }) async {
    if (!_isDesktop) return;
    await windowManager.ensureInitialized();
    if (!_listening) {
      windowManager.addListener(this);
      _listening = true;
    }
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.setMinimumSize(minWindowSize);
    final ({Size work, Offset origin}) area = await _workArea();
    final Size target = _initialSize(geometry, area.work);
    final ({double x, double y}) position = _initialPosition(
      geometry,
      area,
      target,
    );
    await windowManager.setBounds(
      Rect.fromLTWH(position.x, position.y, target.width, target.height),
    );
    final bool shouldMaximize = maximized || (geometry?.maximized ?? false);
    if (shouldMaximize) {
      await windowManager.maximize();
    }
    await windowManager.show();
    await windowManager.focus();
    await _syncWindowState();
    if (shouldMaximize && !_windowState.value.maximized) {
      _windowState.value = DesktopWindowState(
        maximized: true,
        fullScreen: _windowState.value.fullScreen,
      );
    }
  }

  /// 主显示器工作区（逻辑像素，已排除任务栏）与原点。R18 的收敛基准。
  Future<({Size work, Offset origin})> _workArea() async {
    try {
      final Display display = await screenRetriever.getPrimaryDisplay();
      final Size work = display.visibleSize ?? display.size;
      final Offset origin = display.visiblePosition ?? Offset.zero;
      if (work.width > 0 && work.height > 0) {
        return (work: work, origin: origin);
      }
    } catch (_) {
      // 平台插件不可用（如 Linux 某些会话）时退回窗口尺寸推算。
    }
    try {
      final views = PlatformDispatcher.instance.views;
      if (views.isNotEmpty) {
        final view = views.first;
        final double dpr = view.devicePixelRatio;
        if (dpr > 0) {
          return (
            work: Size(
              view.physicalSize.width / dpr,
              view.physicalSize.height / dpr,
            ),
            origin: Offset.zero,
          );
        }
      }
    } catch (_) {
      // 拿不到就用兜底值。
    }
    return (work: const Size(1920, 1080), origin: Offset.zero);
  }

  /// R18：默认尺寸按工作区 ×0.9 收敛，且不低于 800×600。
  Size _initialSize(WindowGeometry? saved, Size screen) {
    final double maxW = math.max(minWindowSize.width, screen.width * 0.9);
    final double maxH = math.max(minWindowSize.height, screen.height * 0.9);
    if (saved != null &&
        saved.width >= minWindowSize.width &&
        saved.height >= minWindowSize.height &&
        saved.width <= screen.width &&
        saved.height <= screen.height) {
      return Size(saved.width, saved.height);
    }
    return Size(
      math.min(defaultWindowSize.width, maxW),
      math.min(defaultWindowSize.height, maxH),
    );
  }

  ({double x, double y}) _initialPosition(
    WindowGeometry? saved,
    ({Size work, Offset origin}) area,
    Size target,
  ) {
    if (saved != null) {
      final bool onScreen =
          saved.x <= area.origin.dx + area.work.width - 200 &&
          saved.y <= area.origin.dy + area.work.height - 200 &&
          saved.x + saved.width >= area.origin.dx + 200 &&
          saved.y >= area.origin.dy - 40;
      if (onScreen) return (x: saved.x, y: saved.y);
    }
    return (
      x: math.max(
        area.origin.dx,
        area.origin.dx + (area.work.width - target.width) / 2,
      ),
      y: math.max(
        area.origin.dy,
        area.origin.dy + (area.work.height - target.height) / 2,
      ),
    );
  }

  @override
  String? get dataRootOverride {
    final String? override = Platform.environment['NWW_DATA_ROOT'];
    if (override != null && override.trim().isNotEmpty) {
      return override.trim();
    }
    return null;
  }

  @override
  Future<bool> hasStoragePermission() async {
    if (!_isAndroid) return true;
    return _androidBridge.hasStoragePermission();
  }

  @override
  Future<bool> requestStoragePermission() async {
    if (!_isAndroid) return true;
    return _androidBridge.requestStoragePermission();
  }

  @override
  Future<Directory> configRoot() async {
    if (_isDesktop && Platform.isWindows) {
      final String? appData = Platform.environment['APPDATA'];
      final String base = (appData != null && appData.isNotEmpty)
          ? appData
          : pathJoin(
              pathJoin(
                Platform.environment['USERPROFILE'] ?? Directory.current.path,
                'AppData',
              ),
              'Roaming',
            );
      return Directory(pathJoin(base, appFolderName));
    }
    if (_isDesktop && Platform.isMacOS) {
      final String home =
          Platform.environment['HOME'] ?? Directory.current.path;
      return Directory(
        pathJoin(
          pathJoin(home, 'Library'),
          'Application Support/$appFolderName',
        ),
      );
    }
    if (_isDesktop && Platform.isLinux) {
      final String? xdg = Platform.environment['XDG_CONFIG_HOME'];
      final String home =
          Platform.environment['HOME'] ?? Directory.current.path;
      final String base = (xdg != null && xdg.isNotEmpty)
          ? xdg
          : pathJoin(home, '.config');
      return Directory(pathJoin(base, appFolderName));
    }
    return getApplicationSupportDirectory();
  }

  @override
  Future<Directory> defaultDataRoot() async =>
      Directory(_joinPlatformPath((await documentsRoot()).path, appFolderName));

  @override
  Future<Directory> dataRoot() async {
    // 便携/调试覆盖：NWW_DATA_ROOT 指定数据根（正式使用不设置，走配置或系统文档目录）。
    final String? override = dataRootOverride;
    if (override != null) {
      return Directory(override);
    }
    final String? custom = await DataDirectoryStore(await configRoot())
        .loadCustomDirectory();
    if (custom != null) {
      return Directory(custom);
    }
    return defaultDataRoot();
  }

  @override
  Future<Directory> documentsRoot() async {
    if (_isAndroid) {
      final String path =
          await _androidBridge.getPublicDocumentsPath() ??
          _androidFallbackDocumentsPath;
      return Directory(path);
    }
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      // 插件未注册（例如纯单元测试环境）或系统查询失败时回退到用户主目录下的 Documents。
      if (Platform.isWindows) {
        final String? home = Platform.environment['USERPROFILE'];
        if (home != null && home.isNotEmpty) {
          return Directory(pathJoin(home, 'Documents'));
        }
      } else if (Platform.isMacOS || Platform.isLinux) {
        final String? home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          return Directory(pathJoin(home, 'Documents'));
        }
      }
      return Directory(pathJoin(Directory.current.path, 'Documents'));
    }
  }

  @override
  Future<Directory> exportDefaultRoot() async {
    if (_isAndroid) {
      final String downloads =
          await _androidBridge.getPublicDownloadsPath() ??
          _androidFallbackDownloadsPath;
      return Directory(_joinPlatformPath(downloads, exportFolderName));
    }
    return Directory(pathJoin((await documentsRoot()).path, exportFolderName));
  }

  @override
  Future<bool> shareFile(
    String path, {
    String? mimeType,
    String? subject,
  }) async {
    if (!_isAndroid) return false;
    return _androidBridge.shareFile(path, mimeType: mimeType, subject: subject);
  }

  @override
  Future<void> setWindowTitle(String title) async {
    if (!_isDesktop) return;
    await windowManager.setTitle(title);
  }

  @override
  Future<void> setMinimumWindowSize(Size size) async {
    if (!_isDesktop) return;
    await windowManager.setMinimumSize(size);
  }

  @override
  Future<WindowGeometry> currentGeometry() async {
    if (!_isDesktop) {
      return const WindowGeometry(x: 0, y: 0, width: 1280, height: 820);
    }
    final Rect bounds = await windowManager.getBounds();
    final bool maximized = await windowManager.isMaximized();
    return WindowGeometry(
      x: bounds.left,
      y: bounds.top,
      width: bounds.width,
      height: bounds.height,
      maximized: maximized,
    );
  }

  @override
  Future<void> setFullScreen(bool on) async {
    if (!_isDesktop) return;
    await windowManager.setFullScreen(on);
  }

  @override
  bool get supportsExitIntercept => _isDesktop;

  @override
  Future<String?> selectDirectory({String? initialDirectory}) =>
      file_selector.getDirectoryPath(initialDirectory: initialDirectory);

  @override
  Future<bool> revealInFileManager(String path) async {
    if (!_isDesktop) return false;
    try {
      if (Platform.isWindows) {
        await Process.run('explorer', <String>[path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', <String>[path]);
      } else {
        await Process.run('xdg-open', <String>[path]);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openExternalUrl(Uri uri) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) return false;
    if (_isAndroid) {
      return _androidBridge.openExternalUrl(uri);
    }
    if (!_isDesktop) return false;
    try {
      final ProcessResult result;
      if (Platform.isWindows) {
        result = await Process.run('rundll32.exe', <String>[
          'url.dll,FileProtocolHandler',
          uri.toString(),
        ]);
      } else if (Platform.isMacOS) {
        result = await Process.run('open', <String>[uri.toString()]);
      } else {
        result = await Process.run('xdg-open', <String>[uri.toString()]);
      }
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> quit() async {
    if (_isDesktop) {
      await windowManager.destroy();
    } else {
      exit(0);
    }
  }
}

PlatformServices createPlatformServices() => IoPlatformServices();
