import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:no_white_writer/ui/settings_menu.dart';
import 'package:no_white_writer/core/update_checker.dart';
import 'package:no_white_writer/ui/settings/about_section.dart';
import 'package:pub_semver/pub_semver.dart';

import 'support/fake_platform.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

class _PendingBrowser extends FakePlatformServices {
  _PendingBrowser({required super.root, required super.documents});
  final pending = Completer<bool>();
  int calls = 0;
  @override
  Future<bool> openExternalUrl(Uri uri) {
    openedUrl = uri;
    calls++;
    return pending.future;
  }
}

void main() {
  aboutSectionTests();
  testWidgets('关于版本与 pubspec 构建版本同步并提供检查更新按钮', (tester) async {
    final h = await widgetHarness(tester);
    final manifest = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(manifest)!.group(1)!;
    final parts = version.split('+');
    PackageInfo.setMockInitialValues(
      appName: '不白写作',
      packageName: 'no_white_writer',
      version: parts.first,
      buildNumber: parts.length > 1 ? parts[1] : '',
      buildSignature: '',
    );
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await finishIo(
      tester,
      until: () =>
          find.byType(SettingsMenuButton).evaluate().isNotEmpty &&
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-category-about')));
    await tester.pumpAndSettle();
    expect(find.text('不白写作 $version'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-check-update')), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    await finishWidget(tester, h);
  });
}

void aboutSectionTests() {
  testWidgets('初始版本在途关闭后忽略结果', (tester) async {
    final h = await widgetHarness(tester);
    final pending = Completer<String>();
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () => pending.future,
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<Button>(find.byKey(const ValueKey('settings-check-update')))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete('0.2.0+1');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('浏览器启动在途防重入，关闭后忽略平台结果', (tester) async {
    final h = await widgetHarness(tester);
    final platform = _PendingBrowser(root: h.root, documents: h.root);
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: platform,
          loadVersion: () async => '0.2.0+1',
          checkForUpdate: (_) async => UpdateRelease(Version.parse('0.3.0')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-check-update')));
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('settings-open-release'));
    final callback = tester.widget<Button>(open).onPressed!;
    callback();
    callback();
    await tester.pump();
    expect(platform.calls, 1);
    expect(platform.openedUrl, GithubUpdateChecker.releasesPage);
    expect(tester.widget<Button>(open).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    platform.pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('连续读取版本失败后检查按钮仍可重试', (tester) async {
    final h = await widgetHarness(tester);
    var reads = 0;
    var calls = 0;
    final versions = <String>[];
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () async {
            if (++reads <= 2) throw StateError('version unavailable');
            return '0.2.0+1';
          },
          checkForUpdate: (version) async {
            versions.add(version);
            calls++;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final check = find.byKey(const ValueKey('settings-check-update'));
    expect(reads, 1);
    expect(find.text('读取版本失败，请重试。'), findsOneWidget);
    expect(find.text('检查更新失败，请检查网络后重试。'), findsNothing);
    expect(calls, 0);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('读取版本失败，请重试。'), findsOneWidget);
    expect(find.text('检查更新失败，请检查网络后重试。'), findsNothing);
    expect(calls, 0);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(reads, 3);
    expect(calls, 1);
    expect(versions, ['0.2.0+1']);
    expect(find.text('不白写作 0.2.0+1'), findsOneWidget);
    expect(find.text('当前已是最新版本'), findsOneWidget);
    expect(find.text('读取版本失败，请重试。'), findsNothing);
    expect(find.text('检查更新失败，请检查网络后重试。'), findsNothing);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(reads, 3);
    expect(calls, 2);
    expect(versions, ['0.2.0+1', '0.2.0+1']);
    expect(find.text('当前已是最新版本'), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('重读版本在途防重入，成功后保持检查在途直至远端完成', (tester) async {
    final h = await widgetHarness(tester);
    final version = Completer<String>();
    final release = Completer<UpdateRelease?>();
    var reads = 0;
    var calls = 0;
    final versions = <String>[];
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () {
            if (++reads == 1) throw StateError('version unavailable');
            return version.future;
          },
          checkForUpdate: (installedVersion) {
            versions.add(installedVersion);
            calls++;
            return release.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final check = find.byKey(const ValueKey('settings-check-update'));
    final callback = tester.widget<Button>(check).onPressed!;
    callback();
    callback();
    await tester.pump();
    expect(reads, 2);
    expect(calls, 0);
    expect(versions, isEmpty);
    expect(tester.widget<Button>(check).onPressed, isNull);
    expect(find.text('读取版本失败，请重试。'), findsNothing);
    expect(find.text('检查更新失败，请检查网络后重试。'), findsNothing);
    version.complete('0.2.0+1');
    await tester.pump();
    expect(find.text('不白写作 0.2.0+1'), findsOneWidget);
    expect(calls, 1);
    expect(versions, ['0.2.0+1']);
    expect(tester.widget<Button>(check).onPressed, isNull);
    callback();
    await tester.pump();
    expect(reads, 2);
    expect(calls, 1);
    expect(versions, ['0.2.0+1']);
    release.complete(UpdateRelease(Version.parse('0.3.0')));
    await tester.pumpAndSettle();
    expect(find.text('发现新版本 0.3.0'), findsOneWidget);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await finishWidget(tester, h);
  });

  testWidgets('重读版本在途关闭后忽略结果且不检查更新', (tester) async {
    final h = await widgetHarness(tester);
    final pending = Completer<String>();
    var reads = 0;
    var calls = 0;
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () {
            if (++reads == 1) throw StateError('version unavailable');
            return pending.future;
          },
          checkForUpdate: (_) async {
            calls++;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final check = find.byKey(const ValueKey('settings-check-update'));
    await tester.tap(check);
    await tester.pump();
    expect(reads, 2);
    expect(calls, 0);
    expect(tester.widget<Button>(check).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete('0.2.0+1');
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('检查更新仅点击触发，在途禁用并可反馈最新状态', (tester) async {
    final h = await widgetHarness(tester);
    final pending = Completer<UpdateRelease?>();
    var calls = 0;
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () async => '0.2.0+1',
          checkForUpdate: (version) {
            expect(version, '0.2.0+1');
            calls++;
            return pending.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 0);
    final check = find.byKey(const ValueKey('settings-check-update'));
    await tester.tap(check);
    await tester.pump();
    expect(calls, 1);
    expect(tester.widget<Button>(check).onPressed, isNull);
    pending.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('当前已是最新版本'), findsOneWidget);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await finishWidget(tester, h);
  });

  testWidgets('检查失败可重试，发现新版后仅打开官方发布页', (tester) async {
    final h = await widgetHarness(tester);
    final platform = h.app.platform as FakePlatformServices;
    var reads = 0;
    var calls = 0;
    final versions = <String>[];
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: platform,
          loadVersion: () async {
            reads++;
            return '0.2.0+1';
          },
          checkForUpdate: (version) async {
            versions.add(version);
            if (++calls == 1) throw const SocketException('offline');
            return UpdateRelease(Version.parse('0.4.1'));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final check = find.byKey(const ValueKey('settings-check-update'));
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(find.text('检查更新失败，请检查网络后重试。'), findsOneWidget);
    expect(find.text('读取版本失败，请重试。'), findsNothing);
    expect(find.text('当前已是最新版本'), findsNothing);
    expect(find.text('不白写作 0.2.0+1'), findsOneWidget);
    expect(reads, 1);
    expect(calls, 1);
    expect(versions, ['0.2.0+1']);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(find.text('发现新版本 0.4.1'), findsOneWidget);
    expect(find.text('检查更新失败，请检查网络后重试。'), findsNothing);
    expect(reads, 1);
    expect(calls, 2);
    expect(versions, ['0.2.0+1', '0.2.0+1']);
    expect(tester.widget<Button>(check).onPressed, isNotNull);
    platform.openUrlResult = false;
    final open = find.byKey(const ValueKey('settings-open-release'));
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(platform.openedUrl, GithubUpdateChecker.releasesPage);
    expect(find.text('打开下载页面失败，请重试。'), findsOneWidget);
    platform.openUrlError = StateError('browser missing');
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    platform.openUrlError = null;
    platform.openUrlResult = true;
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-open-release-error')),
      findsNothing,
    );
    await finishWidget(tester, h);
  });

  testWidgets('读取构建版本失败可重试，关闭后异步结果不会更新已销毁组件', (tester) async {
    final h = await widgetHarness(tester);
    var loads = 0;
    final pending = Completer<UpdateRelease?>();
    await tester.pumpWidget(
      FluentApp(
        home: AboutSection(
          platform: h.app.platform,
          loadVersion: () async {
            if (++loads == 1) throw StateError('plugin unavailable');
            return '0.2.0+1';
          },
          checkForUpdate: (_) => pending.future,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('读取版本失败，请重试。'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-check-update')));
    await tester.pump();
    expect(loads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });
}
