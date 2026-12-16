import 'dart:io';

import 'android_package_config.dart';
import 'installer_config.dart';

const _usage =
    '''
Build and package No White Writer Android split-ABI release APKs.

  dart run tool/build_android_apk.dart [options]

  --skip-build               Reuse prebuilt split-ABI release APKs.
  --require-release-signing  Fail fast unless release signing credentials exist,
                             and enforce ANDROID_REQUIRE_RELEASE_SIGNING=true
                             (cannot be combined with --skip-build).
  --source-dir PATH          Prebuilt APK folder (requires --skip-build);
                             defaults to build/app/outputs/flutter-apk.
  --output-dir PATH          Output folder; defaults to build/packages.
  --help                     Show this help without building or changing files.

Without --skip-build, flutter build apk --release --split-per-abi
--target-platform $androidTargetPlatforms runs first.
Existing APK and SHA-256 files are never overwritten.
''';

Future<void> main(List<String> arguments) async {
  try {
    final options = AndroidPackageOptions.parse(arguments);
    if (options.help) {
      stdout.write(_usage);
      return;
    }
    if (!options.skipBuild && options.sourceDir != null) {
      throw const FormatException(
        '--source-dir requires --skip-build; fresh builds use build/app/outputs/flutter-apk.',
      );
    }
    if (options.requireReleaseSigning && options.skipBuild) {
      throw const FormatException(
        '--require-release-signing cannot be combined with --skip-build; '
        'omit --skip-build to verify signed release builds.',
      );
    }
    final root = File.fromUri(Platform.script).parent.parent.absolute;
    final version = parseInstallerVersion(
      File('${root.path}/pubspec.yaml').readAsStringSync(),
    );
    final output = Directory(options.outputDir ?? '${root.path}/build/packages')
        .absolute;
    final source = Directory(
      options.sourceDir ?? '${root.path}/build/app/outputs/flutter-apk',
    ).absolute;

    ensureAndroidOutputsAvailable(output, version);
    if (options.requireReleaseSigning) {
      validateAndroidReleaseSigning(projectRoot: root);
    }

    stdout.writeln('Product: ${version.full}');
    stdout.writeln('ABIs: ${androidReleaseAbis.join(', ')}');

    if (!options.skipBuild) {
      await _run(
        'flutter',
        const [
          'build',
          'apk',
          '--release',
          '--split-per-abi',
          '--target-platform',
          androidTargetPlatforms,
        ],
        root,
        shell: true,
        environment: options.requireReleaseSigning
            ? const <String, String>{'ANDROID_REQUIRE_RELEASE_SIGNING': 'true'}
            : null,
      );
    }

    final artifacts = await stageAndroidApks(
      sourceDir: source,
      outputDir: output,
      version: version,
    );
    for (final artifact in artifacts) {
      stdout.writeln(
        'APK (${artifact.abi}): ${artifact.apk.path} (${artifact.sizeBytes} bytes)',
      );
      stdout.writeln('SHA-256 (${artifact.abi}): ${artifact.sha256}');
    }
  } catch (error) {
    stderr.writeln('Android APK build failed: $error');
    exitCode = error is ProcessException && error.errorCode > 0
        ? error.errorCode
        : 1;
  }
}

Future<void> _run(
  String executable,
  List<String> arguments,
  Directory root, {
  bool shell = false,
  Map<String, String>? environment,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: root.path,
    environment: environment,
    runInShell: shell && Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await process.exitCode;
  if (code != 0) {
    throw ProcessException(
      executable,
      arguments,
      'Process returned $code.',
      code,
    );
  }
}
