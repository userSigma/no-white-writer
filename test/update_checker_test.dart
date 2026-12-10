import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:no_white_writer/core/app_version.dart';
import 'package:no_white_writer/core/update_checker.dart';

String release(String tag, {bool draft = false, bool prerelease = false}) =>
    jsonEncode({'tag_name': tag, 'draft': draft, 'prerelease': prerelease});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('应用元数据包含构建号，不把版本复制到翻译或常量', () async {
    PackageInfo.setMockInitialValues(
      appName: 'test',
      packageName: 'test',
      version: '2.13.4',
      buildNumber: '57',
      buildSignature: '',
    );
    expect(await loadAppVersion(), '2.13.4+57');
    PackageInfo.setMockInitialValues(
      appName: 'test',
      packageName: 'test',
      version: '3.0.0',
      buildNumber: '',
      buildSignature: '',
    );
    expect(await loadAppVersion(), '3.0.0');
  });

  test('显式查询官方 latest API，按数值版本比较而非字符串比较', () async {
    Uri? requested;
    final checker = GithubUpdateChecker(
      fetch: (uri) async {
        requested = uri;
        return release('v0.10.0');
      },
    );
    final update = await checker.check('0.9.0+1');
    expect(update!.version.toString(), '0.10.0');
    expect(
      requested,
      Uri.parse(
        'https://api.github.com/repos/userSigma/no-white-writer/releases/latest',
      ),
    );
    expect(
      GithubUpdateChecker.releasesPage.toString(),
      'https://github.com/userSigma/no-white-writer/releases/latest',
    );
  });

  for (final versions in [
    ['0.4.1+5', '0.4.1+1'],
    ['0.4.1', '0.5.0'],
    ['0.4.1', '0.4.1'],
  ]) {
    test('相同或较旧的正式版不提示升级 $versions', () async {
      final checker = GithubUpdateChecker(
        fetch: (_) async => release(versions[0]),
      );
      expect(await checker.check(versions[1]), isNull);
    });
  }

  test('当前为预发布版本时提示同版本正式版', () async {
    final checker = GithubUpdateChecker(fetch: (_) async => release('1.0.0'));
    expect((await checker.check('1.0.0-beta.1'))!.version.toString(), '1.0.0');
  });

  for (final body in [
    'not json',
    '{}',
    '[]',
    release('bad'),
    release('v1.0.0', draft: true),
    release('v1.0.0', prerelease: true),
    release('v1.0.0-beta.1'),
  ]) {
    test('错误响应、草稿及预发布结果保留为错误而非“最新” $body', () async {
      final checker = GithubUpdateChecker(fetch: (_) async => body);
      await expectLater(checker.check('0.2.0+1'), throwsFormatException);
    });
  }

  for (final error in [
    const SocketException('offline'),
    TimeoutException('timeout'),
    const HttpException('Release request failed (403)'),
  ]) {
    test('网络错误向调用方反馈以允许重试 $error', () async {
      final checker = GithubUpdateChecker(fetch: (_) async => throw error);
      await expectLater(checker.check('0.2.0'), throwsA(same(error)));
    });
  }
}
