import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../tool/android_package_config.dart';
import '../tool/installer_checksum.dart';
import '../tool/installer_config.dart';

Uint8List _validZipApkBytes(String tag) {
  final payload = tag.codeUnits;
  final bytes = Uint8List(4 + payload.length);
  bytes.setRange(0, 4, const [0x50, 0x4b, 0x03, 0x04]);
  bytes.setRange(4, bytes.length, payload);
  return bytes;
}

void main() {
  group('AndroidPackageOptions.parse', () {
    test('defaults to fresh build without requiring release signing', () {
      final options = AndroidPackageOptions.parse(const []);
      expect(options.skipBuild, isFalse);
      expect(options.requireReleaseSigning, isFalse);
      expect(options.help, isFalse);
      expect(options.sourceDir, isNull);
      expect(options.outputDir, isNull);
    });

    test('parses all valid flags and path values with spaces', () {
      final options = AndroidPackageOptions.parse(const [
        '--skip-build',
        '--require-release-signing',
        '--source-dir',
        'D:/flutter apks/release',
        '--output-dir',
        'D:/release packages',
      ]);
      expect(options.skipBuild, isTrue);
      expect(options.requireReleaseSigning, isTrue);
      expect(options.help, isFalse);
      expect(options.sourceDir, 'D:/flutter apks/release');
      expect(options.outputDir, 'D:/release packages');
      expect(AndroidPackageOptions.parse(const ['--help']).help, isTrue);
    });

    for (final args in const [
      ['--unknown'],
      ['--skip-build', '--skip-build'],
      ['--require-release-signing', '--require-release-signing'],
      ['--help', '--help'],
      ['--source-dir'],
      ['--output-dir'],
      ['--source-dir', ''],
      ['--output-dir', '   '],
      ['--source-dir', '--skip-build'],
      ['--output-dir', '--require-release-signing'],
      ['--source-dir', 'one', '--source-dir', 'two'],
      ['--output-dir', 'one', '--output-dir', 'two'],
    ]) {
      test('rejects invalid, repeated, or missing arguments: $args', () {
        expect(() => AndroidPackageOptions.parse(args), throwsFormatException);
      });
    }
  });

  group('APK filenames and staging', () {
    late Directory temp;
    late Directory sourceDir;
    late Directory outputDir;
    late InstallerVersion version;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('nww-android-pkg-');
      sourceDir = Directory('${temp.path}/flutter-apk')..createSync();
      outputDir = Directory('${temp.path}/packages');
      version = parseInstallerVersion('version: 0.3.6+1\n');
      File('${sourceDir.path}/app-arm64-v8a-release.apk')
          .writeAsBytesSync(_validZipApkBytes('arm64-payload'));
      File('${sourceDir.path}/app-armeabi-v7a-release.apk')
          .writeAsBytesSync(_validZipApkBytes('armeabi-v7a-payload'));
    });

    tearDown(() => temp.deleteSync(recursive: true));

    test(
      'stages both split-ABI APKs with exact names and SHA-256 files',
      () async {
        final artifacts = await stageAndroidApks(
          sourceDir: sourceDir,
          outputDir: outputDir,
          version: version,
        );

        expect(artifacts, hasLength(2));
        expect(artifacts.map((item) => item.abi).toList(), [
          'arm64-v8a',
          'armeabi-v7a',
        ]);

        final expectedFormat = RegExp(
          r'^[0-9a-f]{64}  no-white-writer-0\.3\.6-android-(arm64-v8a|armeabi-v7a)\.apk\n$',
        );

        for (final artifact in artifacts) {
          final expectedName =
              'no-white-writer-0.3.6-android-${artifact.abi}.apk';
          expect(artifact.apk.existsSync(), isTrue);
          expect(artifact.apk.uri.pathSegments.last, expectedName);
          expect(artifact.checksumFile.existsSync(), isTrue);
          expect(
            artifact.checksumFile.uri.pathSegments.last,
            '$expectedName.sha256',
          );
          expect(artifact.sizeBytes, artifact.apk.lengthSync());

          final actualHash = await installerSha256(artifact.apk);
          expect(artifact.sha256, actualHash);

          final checksumText = artifact.checksumFile.readAsStringSync();
          expect(expectedFormat.hasMatch(checksumText), isTrue);
          expect(checksumText, '$actualHash  $expectedName\n');
        }
      },
    );

    test(
      'refuses to overwrite existing APK file and leaves it untouched',
      () async {
        outputDir.createSync(recursive: true);
        final existingApk = File(
          '${outputDir.path}/no-white-writer-0.3.6-android-arm64-v8a.apk',
        )..writeAsStringSync('existing-apk-content');

        await expectLater(
          () => stageAndroidApks(
            sourceDir: sourceDir,
            outputDir: outputDir,
            version: version,
          ),
          throwsStateError,
        );

        expect(existingApk.readAsStringSync(), 'existing-apk-content');
        expect(
          File(
            '${outputDir.path}/no-white-writer-0.3.6-android-armeabi-v7a.apk',
          ).existsSync(),
          isFalse,
        );
      },
    );

    test('refuses to overwrite existing SHA-256 file and leaves it untouched', () async {
      outputDir.createSync(recursive: true);
      final existingHash = File(
        '${outputDir.path}/no-white-writer-0.3.6-android-armeabi-v7a.apk.sha256',
      )..writeAsStringSync('previous-checksum\n');

      await expectLater(
        () => stageAndroidApks(
          sourceDir: sourceDir,
          outputDir: outputDir,
          version: version,
        ),
        throwsStateError,
      );

      expect(existingHash.readAsStringSync(), 'previous-checksum\n');
      expect(
        File('${outputDir.path}/no-white-writer-0.3.6-android-arm64-v8a.apk')
            .existsSync(),
        isFalse,
      );
    });

    test('validates all inputs before writing so missing second ABI leaves outputDir clean', () async {
      File('${sourceDir.path}/app-armeabi-v7a-release.apk').deleteSync();

      await expectLater(
        () => stageAndroidApks(
          sourceDir: sourceDir,
          outputDir: outputDir,
          version: version,
        ),
        throwsStateError,
      );

      expect(outputDir.existsSync(), isFalse);
    });

    test('validates ZIP/APK magic header so corrupt second ABI leaves outputDir clean', () async {
      File('${sourceDir.path}/app-armeabi-v7a-release.apk')
          .writeAsStringSync('not a zip archive');

      await expectLater(
        () => stageAndroidApks(
          sourceDir: sourceDir,
          outputDir: outputDir,
          version: version,
        ),
        throwsStateError,
      );

      expect(outputDir.existsSync(), isFalse);
    });

    test('validateApkFile rejects 0-byte, truncated, and directory inputs', () {
      final empty = File('${temp.path}/empty.apk')..writeAsBytesSync(const []);
      expect(() => validateApkFile(empty), throwsStateError);

      final tiny = File('${temp.path}/tiny.apk')
        ..writeAsBytesSync([0x50, 0x4b]);
      expect(() => validateApkFile(tiny), throwsStateError);

      final dirPath = Directory('${temp.path}/not-a-file.apk')..createSync();
      expect(
        () => validateApkFile(File(dirPath.path)),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('not a regular file'),
          ),
        ),
      );
    });

    test('validateApkFile rejects symbolic links', () {
      final realApk = File('${sourceDir.path}/app-arm64-v8a-release.apk');
      final linkPath = '${temp.path}/linked.apk';
      try {
        Link(linkPath).createSync(realApk.path);
      } on FileSystemException catch (error) {
        markTestSkipped(
          'Symbolic links unavailable in test environment: $error',
        );
        return;
      }

      expect(
        () => validateApkFile(File(linkPath)),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('symbolic links'),
          ),
        ),
      );
    });

    test(
      'computes input and output filenames including prerelease versions',
      () {
        expect(
          androidApkInputFilename('arm64-v8a'),
          'app-arm64-v8a-release.apk',
        );
        expect(
          androidApkInputFilename('armeabi-v7a'),
          'app-armeabi-v7a-release.apk',
        );
        final prerelease = parseInstallerVersion('version: 1.2.3-beta.1+7');
        expect(
          androidApkOutputFilename(prerelease, 'arm64-v8a'),
          'no-white-writer-1.2.3-beta.1-android-arm64-v8a.apk',
        );
      },
    );

    test('ensureAndroidOutputsAvailable rejects directory collisions', () {
      Directory('${outputDir.path}/no-white-writer-0.3.6-android-arm64-v8a.apk')
          .createSync(recursive: true);

      expect(
        () => ensureAndroidOutputsAvailable(outputDir, version),
        throwsStateError,
      );
    });

    test('ensureAndroidOutputsAvailable rejects non-directory output path', () {
      final blockingFile = File('${temp.path}/output-is-a-file')
        ..writeAsStringSync('occupied');

      expect(
        () => ensureAndroidOutputsAvailable(
          Directory(blockingFile.path),
          version,
        ),
        throwsStateError,
      );
    });

    test('ensureAndroidOutputsAvailable rejects duplicate ABIs', () {
      expect(
        () => ensureAndroidOutputsAvailable(
          outputDir,
          version,
          abis: const ['arm64-v8a', 'arm64-v8a'],
        ),
        throwsArgumentError,
      );
    });
  });

  group('validateAndroidReleaseSigning', () {
    late Directory projectRoot;

    setUp(() {
      projectRoot = Directory.systemTemp.createTempSync('nww-android-sign-');
      Directory('${projectRoot.path}/android/app').createSync(recursive: true);
    });

    tearDown(() => projectRoot.deleteSync(recursive: true));

    test(
      'passes with complete environment variables and existing keystore',
      () {
        final keystore = File('${projectRoot.path}/release.jks')
          ..writeAsBytesSync([1, 2, 3, 4]);

        expect(
          () => validateAndroidReleaseSigning(
            projectRoot: projectRoot,
            environment: {
              'ANDROID_KEYSTORE_PATH': keystore.path,
              'ANDROID_KEYSTORE_PASSWORD': 'super-secret-store-pass',
              'ANDROID_KEY_ALIAS': 'upload-key',
              'ANDROID_KEY_PASSWORD': 'super-secret-key-pass',
            },
          ),
          returnsNormally,
        );
      },
    );

    test(
      'passes with android/key.properties and keystore relative to android/',
      () {
        File('${projectRoot.path}/android/release.jks')
            .writeAsBytesSync([1, 2, 3, 4]);
        File('${projectRoot.path}/android/key.properties').writeAsStringSync('''
# Release signing config
! Another comment
storeFile=release.jks
storePassword = my-store-pass
keyAlias=my-alias
keyPassword=my-key-pass
''');

        expect(
          () => validateAndroidReleaseSigning(
            projectRoot: projectRoot,
            environment: const {},
          ),
          returnsNormally,
        );
      },
    );

    test(
      'passes with android/key.properties and keystore relative to repo root',
      () {
        File('${projectRoot.path}/secrets/upload.jks')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3, 4]);
        File('${projectRoot.path}/android/key.properties').writeAsStringSync('''
storeFile=secrets/upload.jks
storePassword=my-store-pass
keyAlias=my-alias
keyPassword=my-key-pass
''');

        expect(
          () => validateAndroidReleaseSigning(
            projectRoot: projectRoot,
            environment: const {},
          ),
          returnsNormally,
        );
      },
    );

    test(
      'rejects keystore placed only in android/app/ to match Gradle resolution',
      () {
        File('${projectRoot.path}/android/app/app-upload.jks')
            .writeAsBytesSync([1, 2, 3, 4]);
        File('${projectRoot.path}/android/key.properties').writeAsStringSync('''
storeFile=app-upload.jks
storePassword=my-store-pass
keyAlias=my-alias
keyPassword=my-key-pass
''');

        expect(
          () => validateAndroidReleaseSigning(
            projectRoot: projectRoot,
            environment: const {},
          ),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              contains('does not exist'),
            ),
          ),
        );
      },
    );

    test('decodes Java Properties escapes, Windows paths, colons, whitespace delimiters, and line continuations', () {
      final keystore = File('${projectRoot.path}/sub dir/upload.jks')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3, 4]);
      final javaEscapedPath = keystore.absolute.path
          .replaceAll(r'\', r'\\')
          .replaceAll(':', r'\:');
      File('${projectRoot.path}/android/key.properties').writeAsStringSync(
        'storeFile: $javaEscapedPath\n'
        'storePassword = pass\\=with\\:escapes\\u0021\n'
        'keyAlias   my-alias\n'
        'keyPassword=split-\\\n'
        '  key-pass\n',
      );

      expect(
        () => validateAndroidReleaseSigning(
          projectRoot: projectRoot,
          environment: const {},
        ),
        returnsNormally,
      );
    });

    test('rejects malformed \\uXXXX escapes in android/key.properties without leaking values', () {
      const secretPassword = 'SECRET_MALFORMED_PASS_999';
      File('${projectRoot.path}/android/key.properties').writeAsStringSync(
        r'storeFile=C:\Users\userSigma\release.jks'
        '\n'
        'storePassword=$secretPassword\n'
        'keyAlias=my-alias\n'
        'keyPassword=my-key-pass\n',
      );

      expect(
        () => validateAndroidReleaseSigning(
          projectRoot: projectRoot,
          environment: const {},
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            allOf(contains(r'\uXXXX'), isNot(contains(secretPassword))),
          ),
        ),
      );
    });

    test(
      'environment variables take precedence over android/key.properties',
      () {
        final envKeystore = File('${projectRoot.path}/env-release.jks')
          ..writeAsBytesSync([1, 2, 3, 4]);
        File('${projectRoot.path}/android/key.properties').writeAsStringSync('''
storeFile=does-not-exist.jks
storePassword=prop-store-pass
keyAlias=prop-alias
keyPassword=prop-key-pass
''');

        expect(
          () => validateAndroidReleaseSigning(
            projectRoot: projectRoot,
            environment: {'ANDROID_KEYSTORE_PATH': envKeystore.path},
          ),
          returnsNormally,
        );
      },
    );

    test('fails without leaking secrets when a field is missing', () {
      final keystore = File('${projectRoot.path}/release.jks')
        ..writeAsBytesSync([1, 2, 3, 4]);
      const storeSecret = 'TOP_SECRET_STORE_PASSWORD_987';
      const aliasSecret = 'SECRET_KEY_ALIAS_654';

      expect(
        () => validateAndroidReleaseSigning(
          projectRoot: projectRoot,
          environment: {
            'ANDROID_KEYSTORE_PATH': keystore.path,
            'ANDROID_KEYSTORE_PASSWORD': storeSecret,
            'ANDROID_KEY_ALIAS': aliasSecret,
          },
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('ANDROID_KEY_PASSWORD'),
              isNot(contains(storeSecret)),
              isNot(contains(aliasSecret)),
            ),
          ),
        ),
      );
    });

    test('fails without leaking secrets when keystore file does not exist', () {
      const storeSecret = 'TOP_SECRET_STORE_PASSWORD_111';
      const keySecret = 'TOP_SECRET_KEY_PASSWORD_222';
      const aliasSecret = 'SECRET_KEY_ALIAS_333';

      expect(
        () => validateAndroidReleaseSigning(
          projectRoot: projectRoot,
          environment: {
            'ANDROID_KEYSTORE_PATH': 'missing-release.jks',
            'ANDROID_KEYSTORE_PASSWORD': storeSecret,
            'ANDROID_KEY_ALIAS': aliasSecret,
            'ANDROID_KEY_PASSWORD': keySecret,
          },
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('does not exist'),
              isNot(contains(storeSecret)),
              isNot(contains(keySecret)),
              isNot(contains(aliasSecret)),
            ),
          ),
        ),
      );
    });
  });

  group('CLI smoke tests', () {
    test(
      'dart run tool/build_android_apk.dart --help exits 0 with usage',
      () async {
        final result = await Process.run('dart', const [
          'run',
          'tool/build_android_apk.dart',
          '--help',
        ], runInShell: Platform.isWindows);

        expect(result.exitCode, 0, reason: '${result.stderr}');
        final output = result.stdout as String;
        expect(output, contains('--skip-build'));
        expect(output, contains('--require-release-signing'));
        expect(output, contains('--source-dir'));
        expect(output, contains('--output-dir'));
        expect(output, contains('--help'));
      },
    );

    test('dart run tool/build_android_apk.dart --skip-build stages both APKs and exits 0', () async {
      final temp = Directory.systemTemp.createTempSync('nww-android-cli-');
      addTearDown(() => temp.deleteSync(recursive: true));

      final sourceDir = Directory('${temp.path}/source')..createSync();
      final outputDir = Directory('${temp.path}/out');
      File('${sourceDir.path}/app-arm64-v8a-release.apk')
          .writeAsBytesSync(_validZipApkBytes('cli-arm64'));
      File('${sourceDir.path}/app-armeabi-v7a-release.apk')
          .writeAsBytesSync(_validZipApkBytes('cli-armeabi-v7a'));

      final version = parseInstallerVersion(
        File('pubspec.yaml').readAsStringSync(),
      );

      final result = await Process.run('dart', [
        'run',
        'tool/build_android_apk.dart',
        '--skip-build',
        '--source-dir',
        sourceDir.path,
        '--output-dir',
        outputDir.path,
      ], runInShell: Platform.isWindows);

      expect(result.exitCode, 0, reason: '${result.stderr}');
      for (final abi in androidReleaseAbis) {
        final apkName = androidApkOutputFilename(version, abi);
        final apkFile = File('${outputDir.path}/$apkName');
        final hashFile = File('${outputDir.path}/$apkName.sha256');
        expect(apkFile.existsSync(), isTrue);
        expect(hashFile.existsSync(), isTrue);
        final expectedHash = await installerSha256(apkFile);
        expect(hashFile.readAsStringSync(), '$expectedHash  $apkName\n');
      }
    });

    test(
      'rejects --source-dir without --skip-build with non-zero exit code',
      () async {
        final temp = Directory.systemTemp.createTempSync(
          'nww-android-cli-err-',
        );
        addTearDown(() => temp.deleteSync(recursive: true));

        final result = await Process.run('dart', [
          'run',
          'tool/build_android_apk.dart',
          '--source-dir',
          temp.path,
          '--output-dir',
          '${temp.path}/out',
        ], runInShell: Platform.isWindows);

        expect(result.exitCode, isNonZero);
        expect(result.stderr as String, contains('--source-dir'));
      },
    );

    test(
      'rejects --require-release-signing combined with --skip-build',
      () async {
        final temp = Directory.systemTemp.createTempSync(
          'nww-android-cli-combo-',
        );
        addTearDown(() => temp.deleteSync(recursive: true));

        final result = await Process.run('dart', [
          'run',
          'tool/build_android_apk.dart',
          '--require-release-signing',
          '--skip-build',
          '--output-dir',
          '${temp.path}/out',
        ], runInShell: Platform.isWindows);

        expect(result.exitCode, isNonZero);
        expect(result.stderr as String, contains('--require-release-signing'));
      },
    );

    test('fails fast when --require-release-signing is passed without signing credentials', () async {
      if (File('android/key.properties').existsSync()) {
        markTestSkipped('android/key.properties exists in local workspace');
        return;
      }
      final temp = Directory.systemTemp.createTempSync('nww-android-cli-sign-');
      addTearDown(() => temp.deleteSync(recursive: true));

      final result = await Process.run(
        'dart',
        [
          'run',
          'tool/build_android_apk.dart',
          '--require-release-signing',
          '--output-dir',
          '${temp.path}/out',
        ],
        environment: const {
          'ANDROID_KEYSTORE_PATH': '',
          'ANDROID_KEYSTORE_PASSWORD': '',
          'ANDROID_KEY_ALIAS': '',
          'ANDROID_KEY_PASSWORD': '',
        },
        runInShell: Platform.isWindows,
      );

      expect(result.exitCode, isNonZero);
      expect(result.stderr as String, contains('ANDROID_KEYSTORE_PATH'));
    });
  });
}
