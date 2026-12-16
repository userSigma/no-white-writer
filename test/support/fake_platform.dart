import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/platform/platform_services.dart';

/// 测试用平台替身：不碰 window_manager，只记录调用。
class FakePlatformServices implements PlatformServices {
  FakePlatformServices({
    required this.root,
    required this.documents,
    Directory? configDir,
    Directory? defaultDataDir,
    this.exportDir,
    this.dataRootOverride,
  }) : _configDir = configDir ?? Directory(pathJoin(root.path, '.config')),
       _defaultDataDir = defaultDataDir ?? root;

  final Directory root;
  final Directory documents;
  final Directory _configDir;
  final Directory _defaultDataDir;
  Directory? exportDir;

  @override
  String? dataRootOverride;

  @override
  bool isMobile = false;
  @override
  bool requiresStoragePermission = false;
  @override
  bool usesDirectExport = false;
  @override
  bool supportsShareFile = false;
  @override
  bool supportsRevealInFileManager = true;
  @override
  bool usesInstanceLockFile = true;

  bool storagePermissionGranted = true;
  bool storagePermissionRequestResult = true;
  int hasStoragePermissionCalls = 0;
  int requestStoragePermissionCalls = 0;
  Future<bool> Function()? onRequestStoragePermission;

  bool shareFileResult = true;
  final List<({String path, String? mimeType, String? subject})> sharedFiles =
      <({String path, String? mimeType, String? subject})>[];

  WindowGeometry? lastGeometry;
  String? lastTitle;
  Size? lastMinSize;
  bool fullScreen = false;
  bool revealed = false;
  final List<String> revealedPaths = <String>[];
  bool revealResult = true;
  bool quitCalled = false;
  @override
  bool supportsCustomTitleBar = true;
  @override
  final ValueNotifier<DesktopWindowState> windowState = ValueNotifier(
    const DesktopWindowState(),
  );
  int minimizeCalls = 0, maximizeCalls = 0, dragCalls = 0, closeCalls = 0;
  Future<void> Function()? onRequestClose;

  @override
  Future<void> minimizeWindow() async {
    minimizeCalls++;
  }

  @override
  Future<void> toggleWindowMaximized() async {
    maximizeCalls++;
    windowState.value = DesktopWindowState(
      maximized: !windowState.value.maximized,
    );
  }

  @override
  Future<void> startWindowDrag() async {
    dragCalls++;
  }

  @override
  Future<void> requestWindowClose() async {
    closeCalls++;
    await onRequestClose?.call();
  }

  String? directoryToSelect;
  Object? directoryError;
  String? directoryInitialPath;
  int selectDirectoryCalls = 0;
  Completer<String?>? directorySelection;

  @override
  Future<String?> selectDirectory({String? initialDirectory}) async {
    selectDirectoryCalls++;
    directoryInitialPath = initialDirectory;
    if (directoryError != null) throw directoryError!;
    return directorySelection == null
        ? directoryToSelect
        : await directorySelection!.future;
  }

  @override
  String get platformLabel => 'test';

  @override
  Future<void> initialize({
    WindowGeometry? geometry,
    bool maximized = false,
  }) async {
    lastGeometry = geometry;
  }

  @override
  Future<Directory> configRoot() async => _configDir;

  @override
  Future<Directory> defaultDataRoot() async => _defaultDataDir;

  @override
  Future<Directory> dataRoot() async => root;

  @override
  Future<bool> hasStoragePermission() async {
    hasStoragePermissionCalls++;
    return storagePermissionGranted;
  }

  @override
  Future<bool> requestStoragePermission() async {
    requestStoragePermissionCalls++;
    if (onRequestStoragePermission != null) {
      return onRequestStoragePermission!();
    }
    return storagePermissionRequestResult;
  }

  @override
  Future<Directory> documentsRoot() async => documents;

  @override
  Future<Directory> exportDefaultRoot() async =>
      exportDir ?? Directory(pathJoin(documents.path, '不白写作'));

  @override
  Future<bool> shareFile(
    String path, {
    String? mimeType,
    String? subject,
  }) async {
    sharedFiles.add((path: path, mimeType: mimeType, subject: subject));
    return shareFileResult;
  }

  @override
  Future<void> setWindowTitle(String title) async {
    lastTitle = title;
  }

  @override
  Future<void> setMinimumWindowSize(Size size) async {
    lastMinSize = size;
  }

  @override
  Future<WindowGeometry> currentGeometry() async =>
      lastGeometry ??
      const WindowGeometry(x: 0, y: 0, width: 1280, height: 820);

  @override
  Future<void> setFullScreen(bool on) async {
    fullScreen = on;
  }

  @override
  bool get supportsExitIntercept => false;

  @override
  Future<bool> revealInFileManager(String path) async {
    revealed = true;
    revealedPaths.add(path);
    return revealResult;
  }

  Uri? openedUrl;
  bool openUrlResult = true;
  Object? openUrlError;

  @override
  Future<bool> openExternalUrl(Uri uri) async {
    openedUrl = uri;
    if (openUrlError != null) throw openUrlError!;
    return openUrlResult;
  }

  @override
  Future<void> quit() async {
    quitCalled = true;
  }
}
