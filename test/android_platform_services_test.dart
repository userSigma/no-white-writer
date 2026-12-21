import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/platform/android_platform_bridge.dart';
import 'package:no_white_writer/core/platform/platform_services_io.dart';
import 'package:no_white_writer/core/platform/platform_services_stub.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel testChannel = MethodChannel(
    'io.github.usersigma.nowhitewriter/platform.test',
  );

  void mockChannel(Future<Object?>? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, handler);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, null),
    );
  }

  group('AndroidPlatformBridge', () {
    test('uses the canonical Android platform channel name', () {
      expect(
        AndroidPlatformBridge.channelName,
        'io.github.usersigma.nowhitewriter/platform',
      );
      expect(
        AndroidPlatformBridge.defaultChannel.name,
        'io.github.usersigma.nowhitewriter/platform',
      );
    });

    test('invokes hasStoragePermission and requestStoragePermission', () async {
      final List<String> methods = <String>[];
      mockChannel((MethodCall call) async {
        methods.add(call.method);
        switch (call.method) {
          case 'hasStoragePermission':
            return true;
          case 'requestStoragePermission':
            return true;
        }
        return null;
      });

      const bridge = AndroidPlatformBridge(channel: testChannel);
      expect(await bridge.hasStoragePermission(), isTrue);
      expect(await bridge.requestStoragePermission(), isTrue);
      expect(methods, <String>[
        'hasStoragePermission',
        'requestStoragePermission',
      ]);
    });

    test(
      'trims public Documents and Downloads paths and treats blank as null',
      () async {
        mockChannel((MethodCall call) async {
          switch (call.method) {
            case 'getPublicDocumentsPath':
              return '  /storage/emulated/0/Documents  ';
            case 'getPublicDownloadsPath':
              return '   ';
          }
          return null;
        });

        const bridge = AndroidPlatformBridge(channel: testChannel);
        expect(
          await bridge.getPublicDocumentsPath(),
          '/storage/emulated/0/Documents',
        );
        expect(await bridge.getPublicDownloadsPath(), isNull);
      },
    );

    test(
      'returns safe fallbacks on PlatformException and MissingPluginException',
      () async {
        mockChannel((MethodCall call) async {
          if (call.method == 'hasStoragePermission' ||
              call.method == 'getPublicDocumentsPath' ||
              call.method == 'shareFile') {
            throw PlatformException(code: 'ERR', message: 'boom');
          }
          throw MissingPluginException('not registered');
        });

        const bridge = AndroidPlatformBridge(channel: testChannel);
        expect(await bridge.hasStoragePermission(), isFalse);
        expect(await bridge.requestStoragePermission(), isFalse);
        expect(await bridge.getPublicDocumentsPath(), isNull);
        expect(await bridge.getPublicDownloadsPath(), isNull);
        expect(
          await bridge.shareFile('/storage/emulated/0/Download/a.txt'),
          isFalse,
        );
        expect(
          await bridge.openExternalUrl(Uri.parse('https://example.com/docs')),
          isFalse,
        );
      },
    );

    test(
      'shareFile rejects empty or whitespace path without invoking channel',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        mockChannel((MethodCall call) async {
          calls.add(call);
          return true;
        });

        const bridge = AndroidPlatformBridge(channel: testChannel);
        expect(await bridge.shareFile(''), isFalse);
        expect(await bridge.shareFile('   '), isFalse);
        expect(calls, isEmpty);
      },
    );

    test(
      'shareFile infers MIME types for epub, txt, log, json, and unknown',
      () async {
        final List<Map<Object?, Object?>> payloads = <Map<Object?, Object?>>[];
        mockChannel((MethodCall call) async {
          expect(call.method, 'shareFile');
          payloads.add(Map<Object?, Object?>.from(call.arguments as Map));
          return true;
        });

        const bridge = AndroidPlatformBridge(channel: testChannel);
        expect(
          await bridge.shareFile('/tmp/novel.epub', subject: '小说导出'),
          isTrue,
        );
        expect(await bridge.shareFile('/tmp/chapter.TXT'), isTrue);
        expect(await bridge.shareFile('/tmp/app.log'), isTrue);
        expect(await bridge.shareFile('/tmp/backup.json'), isTrue);
        expect(await bridge.shareFile('/tmp/archive.bin'), isTrue);
        expect(
          await bridge.shareFile(
            '/tmp/custom.bin',
            mimeType: 'application/octet-stream',
          ),
          isTrue,
        );

        expect(payloads, <Map<Object?, Object?>>[
          <Object?, Object?>{
            'path': '/tmp/novel.epub',
            'mimeType': 'application/epub+zip',
            'subject': '小说导出',
          },
          <Object?, Object?>{
            'path': '/tmp/chapter.TXT',
            'mimeType': 'text/plain',
            'subject': null,
          },
          <Object?, Object?>{
            'path': '/tmp/app.log',
            'mimeType': 'text/plain',
            'subject': null,
          },
          <Object?, Object?>{
            'path': '/tmp/backup.json',
            'mimeType': 'application/json',
            'subject': null,
          },
          <Object?, Object?>{
            'path': '/tmp/archive.bin',
            'mimeType': '*/*',
            'subject': null,
          },
          <Object?, Object?>{
            'path': '/tmp/custom.bin',
            'mimeType': 'application/octet-stream',
            'subject': null,
          },
        ]);
      },
    );

    test('openExternalUrl rejects non-HTTPS and hostless URIs before invoking channel', () async {
      final List<MethodCall> calls = <MethodCall>[];
      mockChannel((MethodCall call) async {
        calls.add(call);
        return true;
      });

      const bridge = AndroidPlatformBridge(channel: testChannel);
      expect(
        await bridge.openExternalUrl(Uri.parse('http://example.com')),
        isFalse,
      );
      expect(
        await bridge.openExternalUrl(
          Uri.parse('file:///storage/emulated/0/a.txt'),
        ),
        isFalse,
      );
      expect(
        await bridge.openExternalUrl(Uri.parse('javascript:alert(1)')),
        isFalse,
      );
      expect(
        await bridge.openExternalUrl(Uri.parse('https:///no-host')),
        isFalse,
      );
      expect(calls, isEmpty);

      expect(
        await bridge.openExternalUrl(Uri.parse('https://github.com/userSigma')),
        isTrue,
      );
      expect(calls, hasLength(1));
      expect(calls.single.method, 'openExternalUrl');
      expect(calls.single.arguments, <String, Object?>{
        'url': 'https://github.com/userSigma',
      });
    });
  });

  group('IoPlatformServices (Android mode)', () {
    test(
      'exposes Android capability flags and disables desktop-only features',
      () {
        final platform = IoPlatformServices(
          androidBridge: const AndroidPlatformBridge(channel: testChannel),
          isAndroidOverride: true,
        );

        expect(platform.platformLabel, 'android');
        expect(platform.isMobile, isTrue);
        expect(platform.requiresStoragePermission, isTrue);
        expect(platform.usesDirectExport, isTrue);
        expect(platform.supportsShareFile, isTrue);
        expect(platform.supportsRevealInFileManager, isFalse);
        expect(platform.usesInstanceLockFile, isFalse);
        expect(platform.supportsCustomTitleBar, isFalse);
        expect(platform.supportsExitIntercept, isFalse);
      },
    );

    test('resolves Android public Documents, defaultDataRoot, and exportDefaultRoot', () async {
      mockChannel((MethodCall call) async {
        switch (call.method) {
          case 'getPublicDocumentsPath':
            return '/storage/emulated/0/Documents';
          case 'getPublicDownloadsPath':
            return '/storage/emulated/0/Download';
        }
        return null;
      });

      final platform = IoPlatformServices(
        androidBridge: const AndroidPlatformBridge(channel: testChannel),
        isAndroidOverride: true,
      );

      expect(
        (await platform.documentsRoot()).path,
        '/storage/emulated/0/Documents',
      );
      expect(
        (await platform.defaultDataRoot()).path,
        '/storage/emulated/0/Documents/No White Writer',
      );
      expect(
        (await platform.exportDefaultRoot()).path,
        '/storage/emulated/0/Download/不白写作',
      );
    });

    test(
      'falls back to canonical Android storage paths when bridge returns null',
      () async {
        mockChannel((MethodCall call) async => null);

        final platform = IoPlatformServices(
          androidBridge: const AndroidPlatformBridge(channel: testChannel),
          isAndroidOverride: true,
        );

        expect(
          (await platform.documentsRoot()).path,
          '/storage/emulated/0/Documents',
        );
        expect(
          (await platform.defaultDataRoot()).path,
          '/storage/emulated/0/Documents/No White Writer',
        );
        expect(
          (await platform.exportDefaultRoot()).path,
          '/storage/emulated/0/Download/不白写作',
        );
      },
    );

    test(
      'delegates permission, shareFile, and openExternalUrl to Android bridge',
      () async {
        final List<MethodCall> calls = <MethodCall>[];
        mockChannel((MethodCall call) async {
          calls.add(call);
          switch (call.method) {
            case 'hasStoragePermission':
              return false;
            case 'requestStoragePermission':
              return true;
            case 'shareFile':
              return true;
            case 'openExternalUrl':
              return true;
          }
          return null;
        });

        final platform = IoPlatformServices(
          androidBridge: const AndroidPlatformBridge(channel: testChannel),
          isAndroidOverride: true,
        );

        expect(await platform.hasStoragePermission(), isFalse);
        expect(await platform.requestStoragePermission(), isTrue);
        expect(
          await platform.shareFile(
            '/storage/emulated/0/Download/不白写作/novel.epub',
            subject: 'novel.epub',
          ),
          isTrue,
        );
        expect(
          await platform.openExternalUrl(
            Uri.parse('http://insecure.example.com'),
          ),
          isFalse,
        );
        expect(
          await platform.openExternalUrl(
            Uri.parse('https://example.com/release'),
          ),
          isTrue,
        );
        expect(
          await platform.revealInFileManager('/storage/emulated/0'),
          isFalse,
        );

        expect(calls.map((MethodCall c) => c.method).toList(), <String>[
          'hasStoragePermission',
          'requestStoragePermission',
          'shareFile',
          'openExternalUrl',
        ]);
        expect(calls[2].arguments, <String, Object?>{
          'path': '/storage/emulated/0/Download/不白写作/novel.epub',
          'mimeType': 'application/epub+zip',
          'subject': 'novel.epub',
        });
      },
    );
  });

  group('Desktop & Stub defaults', () {
    test(
      'IoPlatformServices preserves desktop capabilities on desktop hosts',
      () async {
        if (!(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
          return;
        }
        final platform = IoPlatformServices();
        expect(platform.isMobile, isFalse);
        expect(platform.requiresStoragePermission, isFalse);
        expect(platform.usesDirectExport, isFalse);
        expect(platform.supportsShareFile, isFalse);
        expect(platform.supportsRevealInFileManager, isTrue);
        expect(platform.usesInstanceLockFile, isTrue);
        expect(await platform.hasStoragePermission(), isTrue);
        expect(await platform.requestStoragePermission(), isTrue);
        expect(await platform.shareFile('C:/tmp/a.txt'), isFalse);
      },
    );

    test('StubPlatformServices returns safe non-mobile defaults', () async {
      final stub = StubPlatformServices();
      expect(stub.isMobile, isFalse);
      expect(stub.requiresStoragePermission, isFalse);
      expect(stub.usesDirectExport, isFalse);
      expect(stub.supportsShareFile, isFalse);
      expect(stub.supportsRevealInFileManager, isFalse);
      expect(stub.usesInstanceLockFile, isFalse);
      expect(await stub.hasStoragePermission(), isTrue);
      expect(await stub.requestStoragePermission(), isTrue);
      expect((await stub.exportDefaultRoot()).path, Directory.current.path);
      expect(await stub.shareFile('/tmp/a.txt'), isFalse);
    });
  });
}
