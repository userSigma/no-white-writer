import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/i18n/builtin_packs.dart';
import 'package:no_white_writer/core/logging/app_logger.dart';
import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/storage/instance_lock.dart';
import 'package:no_white_writer/main.dart'
    show bootstrapWithPlatform, continueBootstrapWithPlatform;
import 'package:no_white_writer/ui/storage_permission_screen.dart';

import 'support/fake_platform.dart';

void main() {
  void simulateBackgroundAndResume(WidgetTester tester) {
    // Follows Flutter's AppLifecycleListener transition state machine so
    // onResume genuinely fires on every call (not dropped as resumed -> resumed).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  ({Directory root, Directory docs, FakePlatformServices platform})
  makeAndroidPlatform({bool granted = false}) {
    final Directory temp = Directory.systemTemp.createTempSync(
      'nww_perm_gate_',
    );
    final Directory root = Directory(pathJoin(temp.path, 'data'));
    final Directory docs = Directory(pathJoin(temp.path, 'docs'));
    addTearDown(() {
      if (temp.existsSync()) {
        temp.deleteSync(recursive: true);
      }
    });

    final FakePlatformServices platform =
        FakePlatformServices(root: root, documents: docs)
          ..isMobile = true
          ..requiresStoragePermission = true
          ..usesDirectExport = true
          ..supportsShareFile = true
          ..supportsRevealInFileManager = false
          ..usesInstanceLockFile = false
          ..supportsCustomTitleBar = false
          ..storagePermissionGranted = granted;

    return (root: root, docs: docs, platform: platform);
  }

  group('StoragePermissionScreen', () {
    testWidgets(
      'renders onboarding screen without calling onGranted or touching data dir when ungranted',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        int grantedCount = 0;

        await tester.pumpWidget(
          StoragePermissionScreen(
            platform: env.platform,
            onGranted: () => grantedCount++,
            locale: const Locale('zh', 'CN'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('storage-permission-screen')),
          findsOneWidget,
        );
        expect(find.text('需要文件访问权限'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('storage-permission-grant')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('storage-permission-recheck')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('storage-permission-exit')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('storage-permission-denied')),
          findsNothing,
        );
        expect(grantedCount, 0);
        expect(env.root.existsSync(), isFalse);
      },
    );

    testWidgets(
      'tapping grant calls requestStoragePermission and shows denied hint if still ungranted (API 30+)',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        int grantedCount = 0;

        await tester.pumpWidget(
          StoragePermissionScreen(
            platform: env.platform,
            onGranted: () => grantedCount++,
            locale: const Locale('zh', 'CN'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('storage-permission-grant')),
        );
        await tester.pumpAndSettle();

        expect(env.platform.requestStoragePermissionCalls, 1);
        expect(env.platform.hasStoragePermissionCalls, 1);
        expect(
          find.byKey(const ValueKey('storage-permission-denied')),
          findsOneWidget,
        );
        expect(grantedCount, 0);
      },
    );

    testWidgets(
      'resuming app after granting permission automatically calls onGranted exactly once',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        int grantedCount = 0;

        await tester.pumpWidget(
          StoragePermissionScreen(
            platform: env.platform,
            onGranted: () => grantedCount++,
            locale: const Locale('zh', 'CN'),
          ),
        );
        await tester.pumpAndSettle();

        // Returning while still ungranted rechecks once without calling onGranted.
        simulateBackgroundAndResume(tester);
        await tester.pumpAndSettle();

        expect(env.platform.hasStoragePermissionCalls, 1);
        expect(grantedCount, 0);

        // Simulate user granting permission in Android system settings and returning.
        env.platform.storagePermissionGranted = true;
        simulateBackgroundAndResume(tester);
        await tester.pumpAndSettle();

        expect(env.platform.hasStoragePermissionCalls, 2);
        expect(grantedCount, 1);

        // Another genuine background -> resume transition must NOT fire onGranted
        // again or make redundant permission checks once already granted.
        simulateBackgroundAndResume(tester);
        await tester.pumpAndSettle();

        expect(env.platform.hasStoragePermissionCalls, 2);
        expect(grantedCount, 1);
      },
    );

    testWidgets(
      'tapping grant immediately calls onGranted once when dialog grants permission (API 26-29)',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        env.platform.onRequestStoragePermission = () async {
          env.platform.storagePermissionGranted = true;
          return true;
        };
        int grantedCount = 0;

        await tester.pumpWidget(
          StoragePermissionScreen(
            platform: env.platform,
            onGranted: () => grantedCount++,
            locale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Storage Access Required'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('storage-permission-grant')),
        );
        await tester.pumpAndSettle();

        expect(env.platform.requestStoragePermissionCalls, 1);
        expect(env.platform.hasStoragePermissionCalls, 1);
        expect(grantedCount, 1);
        expect(
          find.byKey(const ValueKey('storage-permission-denied')),
          findsNothing,
        );

        // Subsequent background -> resume must not trigger a duplicate callback
        // or redundant permission check.
        simulateBackgroundAndResume(tester);
        await tester.pumpAndSettle();
        expect(env.platform.hasStoragePermissionCalls, 1);
        expect(grantedCount, 1);
      },
    );

    testWidgets(
      'tapping manual recheck shows denied hint when ungranted and triggers onGranted once granted',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        int grantedCount = 0;

        await tester.pumpWidget(
          StoragePermissionScreen(
            platform: env.platform,
            onGranted: () => grantedCount++,
            locale: const Locale('zh', 'CN'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('storage-permission-recheck')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('storage-permission-denied')),
          findsOneWidget,
        );
        expect(grantedCount, 0);

        env.platform.storagePermissionGranted = true;
        await tester.tap(
          find.byKey(const ValueKey('storage-permission-recheck')),
        );
        await tester.pumpAndSettle();

        expect(grantedCount, 1);
      },
    );

    testWidgets('tapping exit calls platform.quit()', (
      WidgetTester tester,
    ) async {
      final env = makeAndroidPlatform(granted: false);
      int grantedCount = 0;

      await tester.pumpWidget(
        StoragePermissionScreen(
          platform: env.platform,
          onGranted: () => grantedCount++,
          locale: const Locale('zh', 'CN'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('storage-permission-exit')));
      await tester.pumpAndSettle();

      expect(env.platform.quitCalled, isTrue);
      expect(grantedCount, 0);
    });

    testWidgets(
      'renders cleanly without overflow on compact portrait and landscape viewports',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;

        for (final Size size in const <Size>[Size(360, 640), Size(640, 360)]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            StoragePermissionScreen(
              platform: env.platform,
              onGranted: () {},
              locale: const Locale('zh', 'CN'),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey('storage-permission-screen')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('bootstrapWithPlatform & FUSE InstanceLock skip', () {
    testWidgets(
      'mounts StoragePermissionScreen and blocks onContinue until permission is granted',
      (WidgetTester tester) async {
        final env = makeAndroidPlatform(granted: false);
        Widget? mounted;
        int continueCalls = 0;

        await bootstrapWithPlatform(
          env.platform,
          mountApp: (Widget app) => mounted = app,
          onContinue: (_) async => continueCalls++,
        );

        expect(mounted, isA<StoragePermissionScreen>());
        expect(continueCalls, 0);
        expect(env.root.existsSync(), isFalse);

        await tester.pumpWidget(mounted!);
        await tester.pumpAndSettle();

        env.platform.storagePermissionGranted = true;
        simulateBackgroundAndResume(tester);
        await tester.pumpAndSettle();

        expect(continueCalls, 1);
      },
    );

    test(
      'immediately calls onContinue when requiresStoragePermission is false',
      () async {
        final env = makeAndroidPlatform(granted: false);
        env.platform.requiresStoragePermission = false;
        Widget? mounted;
        int continueCalls = 0;

        await bootstrapWithPlatform(
          env.platform,
          mountApp: (Widget app) => mounted = app,
          onContinue: (_) async => continueCalls++,
        );

        expect(mounted, isNull);
        expect(continueCalls, 1);
        expect(env.platform.hasStoragePermissionCalls, 0);
      },
    );

    test('skips InstanceLock on Android (usesInstanceLockFile == false) even if instance.lock is already locked', () async {
      final env = makeAndroidPlatform(granted: true);
      final String prevLogDir = AppLogger.instance.directoryPath;
      addTearDown(() {
        AppLogger.instance.resetForTest(
          prevLogDir.isEmpty ? null : Directory(prevLogDir),
        );
      });

      // Pre-create and hold a lock file at the exact instance.lock path to
      // ensure Android bootstrap neither acquires nor is blocked by it.
      await env.root.create(recursive: true);
      final File existingLockFile = File(
        pathJoin(env.root.path, 'instance.lock'),
      );
      final InstanceLock externalLock = InstanceLock(existingLockFile.path);
      expect(await externalLock.tryAcquire(), isTrue);
      addTearDown(externalLock.release);

      Widget? mounted;
      await continueBootstrapWithPlatform(
        env.platform,
        mountApp: (Widget app) => mounted = app,
      );

      expect(mounted, isA<NoWhiteWriterApp>());
      final NoWhiteWriterApp app = mounted! as NoWhiteWriterApp;
      expect(app.app.instanceLock.held, isFalse);
      expect(env.platform.lastTitle, isNot('不白写作已在运行'));
    });

    test('leaves existing instance.lock untouched and does not create one when usesInstanceLockFile is false', () async {
      final env = makeAndroidPlatform(granted: true);
      final String prevLogDir = AppLogger.instance.directoryPath;
      addTearDown(() {
        AppLogger.instance.resetForTest(
          prevLogDir.isEmpty ? null : Directory(prevLogDir),
        );
      });

      // Case 1: empty data root -> instance.lock is never created.
      Widget? mounted;
      await continueBootstrapWithPlatform(
        env.platform,
        mountApp: (Widget app) => mounted = app,
      );

      expect(mounted, isA<NoWhiteWriterApp>());
      final File lockFile = File(pathJoin(env.root.path, 'instance.lock'));
      expect(lockFile.existsSync(), isFalse);

      // Case 2: pre-existing instance.lock -> content remains untouched.
      lockFile.writeAsStringSync('sentinel-lock-content');
      Widget? secondMounted;
      await continueBootstrapWithPlatform(
        env.platform,
        mountApp: (Widget app) => secondMounted = app,
      );

      expect(secondMounted, isA<NoWhiteWriterApp>());
      expect(lockFile.readAsStringSync(), 'sentinel-lock-content');
    });

    test(
      'still enforces InstanceLock on desktop (usesInstanceLockFile == true)',
      () async {
        final env = makeAndroidPlatform(granted: true);
        env.platform.usesInstanceLockFile = true;
        final String prevLogDir = AppLogger.instance.directoryPath;
        addTearDown(() {
          AppLogger.instance.resetForTest(
            prevLogDir.isEmpty ? null : Directory(prevLogDir),
          );
        });

        // A competing instance is a separate process. The OS lock backing
        // InstanceLock is per-handle on Windows but per-process (fcntl) on
        // Linux/macOS, so an in-process lock on the same file never conflicts
        // there; model the lost race explicitly instead of relying on the OS.
        _RefusingInstanceLock? refusingLock;
        Widget? mounted;
        await continueBootstrapWithPlatform(
          env.platform,
          mountApp: (Widget app) => mounted = app,
          instanceLockFactory: (String filePath) =>
              refusingLock = _RefusingInstanceLock(filePath),
        );

        expect(refusingLock?.tryAcquireCalls, 1);
        expect(
          refusingLock?.filePath,
          pathJoin(env.root.path, 'instance.lock'),
        );
        expect(mounted, isNotNull);
        expect(mounted, isNot(isA<NoWhiteWriterApp>()));
        expect(env.platform.lastTitle, '不白写作已在运行');
      },
    );
  });

  group('i18n builtin packs parity', () {
    test(
      'zh-CN and en packs have identical keys including Android entries',
      () {
        final zh = builtinPackSources.firstWhere((p) => p.code == 'zh-CN');
        final en = builtinPackSources.firstWhere((p) => p.code == 'en');

        expect(
          zh.strings.keys.toSet(),
          equals(en.strings.keys.toSet()),
          reason: 'zh-CN and en builtin packs must define the exact same keys',
        );

        const List<String> requiredKeys = <String>[
          'permission.storage.title',
          'permission.storage.body',
          'permission.storage.pathHint',
          'permission.storage.grant',
          'permission.storage.recheck',
          'permission.storage.exit',
          'permission.storage.deniedHint',
          'mobile.backToShelf',
          'mobile.openCatalog',
          'mobile.toolbar.undo',
          'mobile.toolbar.redo',
          'mobile.toolbar.hideKeyboard',
          'export.share',
          'export.shareFailed',
          'settings.logsShare',
          'settings.logsEmpty',
          'dirPicker.title',
          'dirPicker.newFolder',
          'dirPicker.newFolderHint',
          'dirPicker.selectHere',
          'dirPicker.up',
          'dirPicker.empty',
          'dirPicker.invalidName',
          'dirPicker.createFailed',
        ];
        for (final String key in requiredKeys) {
          expect(zh.strings[key], isNotNull, reason: 'missing zh-CN key: $key');
          expect(en.strings[key], isNotNull, reason: 'missing en key: $key');
        }
      },
    );
  });
}

/// Simulates a competing instance already holding the OS lock: acquisition
/// fails without touching the file system, and each attempt is counted.
class _RefusingInstanceLock extends InstanceLock {
  _RefusingInstanceLock(super.filePath);

  int tryAcquireCalls = 0;

  @override
  Future<bool> tryAcquire() async {
    tryAcquireCalls++;
    return false;
  }
}
