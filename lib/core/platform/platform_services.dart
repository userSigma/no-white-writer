import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import 'platform_services_stub.dart'
    if (dart.library.io) 'platform_services_io.dart'
    as impl;

/// 窗口几何（逻辑像素，PLAN.md §5.3）。
class WindowGeometry {
  const WindowGeometry({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = false,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final bool maximized;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'maximized': maximized,
  };
}

/// 原生窗口事件的只读快照；UI 不推测系统快捷键引起的状态变化。
class DesktopWindowState {
  const DesktopWindowState({this.maximized = false, this.fullScreen = false});
  final bool maximized;
  final bool fullScreen;
}

/// 平台能力抽象：唯一允许 import `window_manager` / 调 `Process.run` 的边界（PLAN.md §5.1）。
///
/// 与 PLAN §5.3 的差异（实现期修正）：`restoreGeometry()` / `saveGeometry()`
/// 合并为 `initialize(geometry)` + `currentGeometry()`，让 settings 的读写留在 state 层，
/// 平台层不碰 JSON。
abstract interface class PlatformServices {
  String get platformLabel;

  bool get isMobile;
  bool get requiresStoragePermission;
  bool get usesDirectExport;
  bool get supportsShareFile;
  bool get supportsRevealInFileManager;
  bool get usesInstanceLockFile;

  /// 桌面：初始化窗口管理器并应用几何；移动端：no-op。
  Future<void> initialize({WindowGeometry? geometry, bool maximized = false});

  /// 移动端外置存储读写权限查询；桌面端固定返回 true。
  Future<bool> hasStoragePermission();

  /// 移动端请求外置存储读写权限（API 30+ 跳转所有文件访问设置页）；桌面端固定返回 true。
  Future<bool> requestStoragePermission();

  /// 固定配置根：存放启动期数据目录指针 `storage_location.json`。
  /// Windows `%APPDATA%\No White Writer`，macOS `~/Library/Application Support/No White Writer`，
  /// Linux `${XDG_CONFIG_HOME:-~/.config}/No White Writer`，移动端 app 私有目录。
  Future<Directory> configRoot();

  /// 默认数据根：`<系统文档文件夹>\No White Writer`。
  Future<Directory> defaultDataRoot();

  /// 开发/测试覆盖环境变量 `NWW_DATA_ROOT`；正式运行为 null。
  String? get dataRootOverride;

  /// 当前生效的数据根：优先 `NWW_DATA_ROOT`，其次自定义数据目录配置，默认 `<系统文档文件夹>\No White Writer`。
  Future<Directory> dataRoot();

  /// 文档根：桌面系统文档目录（Windows Known Folder Documents / `~/Documents`），Android 公共 Documents 目录。
  Future<Directory> documentsRoot();

  /// 默认导出根目录：Android `<公共 Download>/不白写作`，桌面 `<documentsRoot>/不白写作`。
  Future<Directory> exportDefaultRoot();

  /// 通过系统分享面板分享文件（Android FileProvider）；桌面端返回 false。
  Future<bool> shareFile(String path, {String? mimeType, String? subject});

  Future<void> setWindowTitle(String title);

  bool get supportsCustomTitleBar;
  ValueListenable<DesktopWindowState> get windowState;
  Future<void> minimizeWindow();
  Future<void> toggleWindowMaximized();
  Future<void> startWindowDrag();

  /// 可取消的原生关闭请求，必须经过应用退出守卫；不是 quit/destroy。
  Future<void> requestWindowClose();

  Future<void> setMinimumWindowSize(Size size);

  Future<WindowGeometry> currentGeometry();

  Future<void> setFullScreen(bool on);

  bool get supportsExitIntercept;

  /// 打开原生目录选择器；用户取消时返回 null。
  Future<String?> selectDirectory({String? initialDirectory});

  Future<bool> revealInFileManager(String path);

  /// Open a web address in the system browser, without a shell command.
  Future<bool> openExternalUrl(Uri uri);

  Future<void> quit();
}

PlatformServices createPlatformServices() => impl.createPlatformServices();
