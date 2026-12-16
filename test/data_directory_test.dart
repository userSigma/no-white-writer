import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/platform/platform_services_io.dart';
import 'package:no_white_writer/core/storage/app_paths.dart';
import 'package:no_white_writer/core/storage/data_directory_config.dart';
import 'package:no_white_writer/core/storage/data_directory_service.dart';

import 'support/fake_platform.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

Future<void> _openFilesSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('settings-button')));
  await finishIo(
    tester,
    until: () =>
        find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('settings-category-files')));
  await tester.pumpAndSettle();
}

void main() {
  group('默认数据目录与路径工具', () {
    test('AppPaths 默认数据目录指向 <系统文档文件夹>\\No White Writer，导出目录保持独立', () {
      final docs = Directory('C:/Users/Alice/Documents');
      final paths = AppPaths(
        dataRoot: Directory(pathJoin(docs.path, defaultDataFolderName)),
        documentsRoot: docs,
      );
      expect(paths.defaultDataRootPath, pathJoin(docs.path, 'No White Writer'));
      expect(paths.exportRoot(null), pathJoin(docs.path, '不白写作'));
    });

    test(
      'IoPlatformServices.defaultDataRoot 位于 documentsRoot 下的 No White Writer',
      () async {
        final platform = IoPlatformServices();
        final docs = await platform.documentsRoot();
        final def = await platform.defaultDataRoot();
        expect(def.path, pathJoin(docs.path, 'No White Writer'));
      },
    );

    test('路径规范化、相等比较与父子嵌套检测覆盖 Windows 与 POSIX 边界', () {
      expect(
        normalizeDirectoryPath(r'D:/Writing/Data///', windows: true),
        r'D:\Writing\Data',
      );
      expect(normalizeDirectoryPath(r'C:\', windows: true), r'C:\');
      expect(
        isSameDirectoryPath(
          r'C:\Users\Alice\Documents\No White Writer\',
          r'c:/users/alice/documents/no white writer',
          windows: true,
        ),
        isTrue,
      );
      expect(
        isNestedDirectoryPath(
          r'C:\Docs\No White Writer',
          r'C:\Docs\No White Writer\sub',
          windows: true,
        ),
        isTrue,
      );
      expect(
        isNestedDirectoryPath(
          r'C:\Docs\No White Writer',
          r'C:\Docs',
          windows: true,
        ),
        isTrue,
      );
      expect(
        isNestedDirectoryPath(
          r'C:\Docs\No White Writer',
          r'C:\Docs\No White Writer 2',
          windows: true,
        ),
        isFalse,
      );
      expect(
        isNestedDirectoryPath(
          '/home/alice/Documents/No White Writer',
          '/home/alice/Documents/No White Writer',
          windows: false,
        ),
        isFalse,
      );
    });
  });

  group('DataDirectoryStore 与 DataDirectoryService', () {
    late Directory temp;
    late Directory configRoot;
    late Directory defaultDir;
    late Directory activeDir;
    late DataDirectoryStore store;
    const service = DataDirectoryService();

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('nww_data_dir_');
      configRoot = Directory(pathJoin(temp.path, 'config'));
      defaultDir = Directory(
        pathJoin(pathJoin(temp.path, 'Documents'), 'No White Writer'),
      );
      activeDir = defaultDir;
      await AppPaths(
        dataRoot: activeDir,
        documentsRoot: Directory(pathJoin(temp.path, 'Documents')),
      ).ensureLayout();
      store = DataDirectoryStore(configRoot);
    });

    tearDown(() async {
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    test('指针文件缺失、写入、恢复默认和损坏容错', () async {
      expect(await store.loadCustomDirectory(), isNull);
      await store.saveCustomDirectory(r'D:\MyVault');
      expect(await store.loadCustomDirectory(), r'D:\MyVault');

      await store.saveCustomDirectory(null);
      expect(await store.loadCustomDirectory(), isNull);

      await store.configFile.writeAsString('{broken json');
      expect(await store.loadCustomDirectory(), isNull);
    });

    test('copyUserData 无损复制作品、设置、回收站与语言包，跳过锁和日志且不删除原文件', () async {
      final target = Directory(pathJoin(temp.path, 'custom-vault'));
      final bookFile = File(
        pathJoin(
          pathJoin(
            pathJoin(pathJoin(activeDir.path, 'books'), 'b1'),
            'volumes',
          ),
          'v1${Platform.pathSeparator}c1.txt',
        ),
      );
      await bookFile.parent.create(recursive: true);
      await bookFile.writeAsString('第一章正文', flush: true);
      await File(pathJoin(activeDir.path, 'library.json'))
          .writeAsString(jsonEncode({'schemaVersion': 1, 'books': []}));
      await File(pathJoin(activeDir.path, 'settings.json'))
          .writeAsString(jsonEncode({'themeMode': 'dark'}));
      await File(pathJoin(pathJoin(activeDir.path, 'trash'), 'old.txt'))
          .writeAsString('旧草稿');
      await File(pathJoin(pathJoin(activeDir.path, 'languages'), 'custom.json'))
          .writeAsString('{}');
      await File(pathJoin(activeDir.path, 'instance.lock'))
          .writeAsString('123');
      await File(pathJoin(pathJoin(activeDir.path, 'logs'), 'app.log'))
          .writeAsString('log line');

      final persisted = await service.applyChange(
        activeDir: activeDir,
        defaultDir: defaultDir,
        store: store,
        targetPath: target.path,
        copyExistingData: true,
      );
      expect(persisted, normalizeDirectoryPath(target.path));
      expect(await store.loadCustomDirectory(), persisted);

      expect(
        await File(
          pathJoin(
            pathJoin(pathJoin(pathJoin(target.path, 'books'), 'b1'), 'volumes'),
            'v1${Platform.pathSeparator}c1.txt',
          ),
        ).readAsString(),
        '第一章正文',
      );
      expect(
        await File(pathJoin(target.path, 'settings.json')).readAsString(),
        contains('dark'),
      );
      expect(
        await File(pathJoin(pathJoin(target.path, 'trash'), 'old.txt'))
            .readAsString(),
        '旧草稿',
      );
      expect(
        await File(pathJoin(pathJoin(target.path, 'languages'), 'custom.json'))
            .exists(),
        isTrue,
      );
      expect(
        await File(pathJoin(target.path, 'instance.lock')).exists(),
        isFalse,
      );
      expect(
        await File(pathJoin(pathJoin(target.path, 'logs'), 'app.log')).exists(),
        isFalse,
      );
      // 原目录文件完全保留。
      expect(await bookFile.readAsString(), '第一章正文');
    });

    test('拒绝将子目录或父目录设为自定义数据目录且不改写配置', () async {
      final sub = Directory(pathJoin(activeDir.path, 'nested'));
      await expectLater(
        service.applyChange(
          activeDir: activeDir,
          defaultDir: defaultDir,
          store: store,
          targetPath: sub.path,
          copyExistingData: false,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await store.loadCustomDirectory(), isNull);
    });

    test('选择与默认目录一致的路径时持久化为 null（跟随默认）', () async {
      await store.saveCustomDirectory(pathJoin(temp.path, 'other'));
      final persisted = await service.applyChange(
        activeDir: activeDir,
        defaultDir: defaultDir,
        store: store,
        targetPath: '${defaultDir.path}${Platform.pathSeparator}',
      );
      expect(persisted, isNull);
      expect(await store.loadCustomDirectory(), isNull);
    });
  });

  group('设置界面自定义数据目录交互', () {
    testWidgets('展示数据目录、支持复制与打开、更改时可复制数据并显示重启生效提示及恢复默认', (tester) async {
      String? clipboard;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;
      await tester.runAsync(() => h.app.library.createBook('迁移测试作品'));

      final targetDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('nww_custom_target_'),
      );
      addTearDown(() async {
        if (targetDir != null && targetDir.existsSync()) {
          targetDir.deleteSync(recursive: true);
        }
      });

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: shelfPage(app: h.app),
        ),
      );
      await finishIo(tester);
      await _openFilesSettings(tester);

      final dataBox = tester.widget<TextBox>(
        find.byKey(const ValueKey('settings-data-path')),
      );
      expect(dataBox.readOnly, isTrue);
      expect(dataBox.controller!.text, h.app.paths.dataRootPath);

      // 复制路径
      await tester.tap(find.byKey(const ValueKey('settings-copy-data-path')));
      await tester.pumpAndSettle();
      expect(clipboard, h.app.paths.dataRootPath);

      // 打开目录
      await tester.tap(find.byKey(const ValueKey('settings-open-data-path')));
      await finishIo(tester);
      expect(platform.revealedPaths, contains(h.app.paths.dataRootPath));

      await tester.tap(find.byKey(const ValueKey('settings-system-logs-dir')));
      await finishIo(tester);
      expect(platform.revealedPaths, contains(h.app.paths.logsDir));

      // 更改到新空目录 -> 弹出复制/仅切换确认框 -> 选择复制数据并切换
      platform.directoryToSelect = targetDir!.path;
      await tester.tap(find.byKey(const ValueKey('settings-change-data-path')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('data-dir-confirm-copy'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('data-dir-copy-and-switch')));
      await finishIo(
        tester,
        until: () =>
            find
                .byKey(const ValueKey('settings-data-pending'))
                .evaluate()
                .isNotEmpty ||
            find.byKey(const ValueKey('settings-notice')).evaluate().isNotEmpty,
      );
      expect(
        find.byKey(const ValueKey('data-dir-confirm-copy')),
        findsNothing,
        reason: '确认对话框应已关闭',
      );
      final noticeFinder = find.byKey(const ValueKey('settings-notice'));
      final noticeText = noticeFinder.evaluate().isEmpty
          ? '<none>'
          : tester
                .widget<Text>(
                  find
                      .descendant(of: noticeFinder, matching: find.byType(Text))
                      .first,
                )
                .data;

      final savedCustom = await tester.runAsync(
        () => DataDirectoryStore(h.configDir).loadCustomDirectory(),
      );
      expect(
        savedCustom,
        normalizeDirectoryPath(targetDir.path),
        reason: 'notice=$noticeText',
      );
      expect(
        tester
            .widget<TextBox>(find.byKey(const ValueKey('settings-data-path')))
            .controller!
            .text,
        normalizeDirectoryPath(targetDir.path),
      );
      expect(
        find.byKey(const ValueKey('settings-data-pending')),
        findsOneWidget,
      );
      expect(
        File(pathJoin(targetDir.path, 'library.json')).existsSync(),
        isTrue,
      );

      // 关闭并重开设置浮窗：仍显示待重启的目标路径与提示
      await tester.tap(find.byKey(const ValueKey('settings-close')));
      await finishIo(
        tester,
        until: () =>
            find.byKey(const ValueKey('settings-menu')).evaluate().isEmpty,
      );
      await _openFilesSettings(tester);
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('settings-data-pending'))
            .evaluate()
            .isNotEmpty,
      );
      expect(
        tester
            .widget<TextBox>(find.byKey(const ValueKey('settings-data-path')))
            .controller!
            .text,
        normalizeDirectoryPath(targetDir.path),
      );
      expect(
        find.byKey(const ValueKey('settings-data-pending')),
        findsOneWidget,
      );

      // 点击恢复默认：清除自定义指针并消除待重启提示
      await tester.tap(find.byKey(const ValueKey('settings-data-reset')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('settings-data-pending'))
            .evaluate()
            .isEmpty,
      );
      expect(
        await tester.runAsync(
          () => DataDirectoryStore(h.configDir).loadCustomDirectory(),
        ),
        isNull,
      );
      expect(
        tester
            .widget<TextBox>(find.byKey(const ValueKey('settings-data-path')))
            .controller!
            .text,
        h.app.paths.defaultDataRootPath,
      );
      expect(find.byKey(const ValueKey('settings-data-pending')), findsNothing);

      await finishWidget(tester, h);
    });

    testWidgets('切换到已有作品数据的目录时仅确认切换且绝不覆盖目标文件', (tester) async {
      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;
      await tester.runAsync(() => h.app.library.createBook('当前目录作品'));

      final existingTarget = await tester.runAsync(
        () => Directory.systemTemp.createTemp('nww_existing_target_'),
      );
      addTearDown(() async {
        if (existingTarget != null && existingTarget.existsSync()) {
          existingTarget.deleteSync(recursive: true);
        }
      });
      final markerJson =
          '{"schemaVersion":1,"books":[{"id":"keep-me","title":"保留作品"}]}';
      await tester.runAsync(
        () =>
            File(pathJoin(existingTarget!.path, 'library.json'))
                .writeAsString(markerJson),
      );

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: shelfPage(app: h.app),
        ),
      );
      await finishIo(tester);
      await _openFilesSettings(tester);

      platform.directoryToSelect = existingTarget!.path;
      await tester.tap(find.byKey(const ValueKey('settings-change-data-path')));
      await finishIo(
        tester,
        until: () => find
            .byKey(const ValueKey('data-dir-confirm-existing'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('data-dir-confirm-switch')));
      await finishIo(tester);

      expect(
        await tester.runAsync(
          () => DataDirectoryStore(h.configDir).loadCustomDirectory(),
        ),
        normalizeDirectoryPath(existingTarget.path),
      );
      expect(
        File(pathJoin(existingTarget.path, 'library.json')).readAsStringSync(),
        markerJson,
      );

      await finishWidget(tester, h);
    });

    testWidgets('选择子目录被拒绝并保留原配置', (tester) async {
      final h = await widgetHarness(tester);
      final platform = h.app.platform as FakePlatformServices;

      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: shelfPage(app: h.app),
        ),
      );
      await finishIo(tester);
      await _openFilesSettings(tester);

      platform.directoryToSelect = pathJoin(h.root.path, 'nested-child');
      await tester.tap(find.byKey(const ValueKey('settings-change-data-path')));
      await finishIo(tester);

      expect(
        await tester.runAsync(
          () => DataDirectoryStore(h.configDir).loadCustomDirectory(),
        ),
        isNull,
      );
      expect(find.textContaining('不能选择当前数据目录的子目录或父目录'), findsOneWidget);
      await finishWidget(tester, h);
    });
  });
}
