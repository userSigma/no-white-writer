import 'package:flutter/services.dart';

/// Android 原生平台通道封装（MethodChannel: `io.github.usersigma.nowhitewriter/platform`）。
///
/// 仅负责与 `MainActivity.kt` 通信、参数校验与异常兜底，不持有业务状态。
class AndroidPlatformBridge {
  const AndroidPlatformBridge({this._channel = defaultChannel});

  static const String channelName =
      'io.github.usersigma.nowhitewriter/platform';
  static const MethodChannel defaultChannel = MethodChannel(channelName);

  final MethodChannel _channel;

  Future<bool> hasStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasStoragePermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String?> getPublicDocumentsPath() async {
    try {
      final String? raw = await _channel.invokeMethod<String>(
        'getPublicDocumentsPath',
      );
      final String trimmed = (raw ?? '').trim();
      return trimmed.isEmpty ? null : trimmed;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> getPublicDownloadsPath() async {
    try {
      final String? raw = await _channel.invokeMethod<String>(
        'getPublicDownloadsPath',
      );
      final String trimmed = (raw ?? '').trim();
      return trimmed.isEmpty ? null : trimmed;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> shareFile(
    String path, {
    String? mimeType,
    String? subject,
  }) async {
    final String trimmedPath = path.trim();
    if (trimmedPath.isEmpty) return false;
    final String resolvedMimeType =
        (mimeType != null && mimeType.trim().isNotEmpty)
        ? mimeType.trim()
        : inferMimeType(trimmedPath);
    try {
      return await _channel.invokeMethod<bool>('shareFile', <String, Object?>{
            'path': trimmedPath,
            'mimeType': resolvedMimeType,
            'subject': subject,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> openExternalUrl(Uri uri) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openExternalUrl',
            <String, Object?>{'url': uri.toString()},
          ) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static String inferMimeType(String path) {
    final String lower = path.trim().toLowerCase();
    if (lower.endsWith('.epub')) return 'application/epub+zip';
    if (lower.endsWith('.txt') || lower.endsWith('.log')) return 'text/plain';
    if (lower.endsWith('.json')) return 'application/json';
    return '*/*';
  }
}
