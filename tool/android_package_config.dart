import 'dart:io';

import 'installer_checksum.dart';
import 'installer_config.dart';

const List<String> androidReleaseAbis = <String>['arm64-v8a', 'armeabi-v7a'];
const String androidTargetPlatforms = 'android-arm,android-arm64';

class AndroidPackageOptions {
  const AndroidPackageOptions({
    this.skipBuild = false,
    this.requireReleaseSigning = false,
    this.help = false,
    this.sourceDir,
    this.outputDir,
  });

  final bool skipBuild;
  final bool requireReleaseSigning;
  final bool help;
  final String? sourceDir;
  final String? outputDir;

  static AndroidPackageOptions parse(List<String> arguments) {
    final values = <String, String>{};
    final flags = <String>{};
    for (var i = 0; i < arguments.length; i++) {
      final name = arguments[i];
      if (name == '--skip-build' ||
          name == '--require-release-signing' ||
          name == '--help') {
        if (!flags.add(name)) throw FormatException('Repeated option: $name');
      } else if (const ['--source-dir', '--output-dir'].contains(name)) {
        if (values.containsKey(name) ||
            i + 1 >= arguments.length ||
            arguments[i + 1].trim().isEmpty ||
            arguments[i + 1].startsWith('--')) {
          throw FormatException('Missing or repeated value for $name');
        }
        values[name] = arguments[++i];
      } else {
        throw FormatException('Unknown Android package argument: $name');
      }
    }
    return AndroidPackageOptions(
      skipBuild: flags.contains('--skip-build'),
      requireReleaseSigning: flags.contains('--require-release-signing'),
      help: flags.contains('--help'),
      sourceDir: values['--source-dir'],
      outputDir: values['--output-dir'],
    );
  }
}

String androidApkInputFilename(String abi) => 'app-$abi-release.apk';

String androidApkOutputFilename(InstallerVersion version, String abi) =>
    'no-white-writer-${version.base}-android-$abi.apk';

class AndroidPackageArtifact {
  const AndroidPackageArtifact({
    required this.abi,
    required this.apk,
    required this.checksumFile,
    required this.sha256,
    required this.sizeBytes,
  });

  final String abi;
  final File apk;
  final File checksumFile;
  final String sha256;
  final int sizeBytes;
}

void ensureAndroidOutputsAvailable(
  Directory output,
  InstallerVersion version, {
  List<String> abis = androidReleaseAbis,
}) {
  for (final abi in abis) {
    final outputName = androidApkOutputFilename(version, abi);
    for (final suffix in const ['', '.sha256']) {
      final path = '${output.path}/$outputName$suffix';
      if (FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw StateError('Refusing to overwrite output: $path');
      }
    }
  }
}

Map<String, String> _readKeyProperties(File file) {
  final values = <String, String>{};
  for (final rawLine in file.readAsLinesSync()) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#') || line.startsWith('!')) {
      continue;
    }
    final eqIndex = line.indexOf('=');
    final colonIndex = line.indexOf(':');
    final separator = switch ((eqIndex, colonIndex)) {
      (-1, -1) => -1,
      (-1, final c) => c,
      (final e, -1) => e,
      (final e, final c) => e < c ? e : c,
    };
    if (separator <= 0) continue;
    final key = line.substring(0, separator).trim();
    final value = line.substring(separator + 1).trim();
    if (key.isNotEmpty) {
      values[key] = value;
    }
  }
  return values;
}

File _resolveAndroidKeystoreFile(Directory projectRoot, String rawPath) {
  final direct = File(rawPath);
  if (direct.isAbsolute) {
    return direct;
  }
  final candidates = <File>[
    File('${projectRoot.path}/android/$rawPath'),
    File('${projectRoot.path}/android/app/$rawPath'),
    File('${projectRoot.path}/$rawPath'),
  ];
  for (final candidate in candidates) {
    if (FileSystemEntity.isFileSync(candidate.path)) {
      return candidate;
    }
  }
  return candidates.first;
}

void validateAndroidReleaseSigning({
  required Directory projectRoot,
  Map<String, String>? environment,
}) {
  final env = environment ?? Platform.environment;
  final propertiesFile = File('${projectRoot.path}/android/key.properties');
  final properties = FileSystemEntity.isFileSync(propertiesFile.path)
      ? _readKeyProperties(propertiesFile)
      : const <String, String>{};

  String? resolveValue(String envName, String propertyName) {
    final fromEnv = env[envName]?.trim();
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;
    final fromProp = properties[propertyName]?.trim();
    if (fromProp != null && fromProp.isNotEmpty) return fromProp;
    return null;
  }

  final storePath = resolveValue('ANDROID_KEYSTORE_PATH', 'storeFile');
  final storePassword = resolveValue(
    'ANDROID_KEYSTORE_PASSWORD',
    'storePassword',
  );
  final keyAlias = resolveValue('ANDROID_KEY_ALIAS', 'keyAlias');
  final keyPassword = resolveValue('ANDROID_KEY_PASSWORD', 'keyPassword');

  final missing = <String>[
    if (storePath == null) 'ANDROID_KEYSTORE_PATH (storeFile)',
    if (storePassword == null) 'ANDROID_KEYSTORE_PASSWORD (storePassword)',
    if (keyAlias == null) 'ANDROID_KEY_ALIAS (keyAlias)',
    if (keyPassword == null) 'ANDROID_KEY_PASSWORD (keyPassword)',
  ];
  if (missing.isNotEmpty) {
    throw StateError(
      'Android release signing credentials are missing: '
      '${missing.join(', ')}. '
      'Provide environment variables or android/key.properties.',
    );
  }

  final keystoreFile = _resolveAndroidKeystoreFile(projectRoot, storePath!);
  if (!FileSystemEntity.isFileSync(keystoreFile.path)) {
    throw StateError(
      'Android release keystore file does not exist: '
      '${keystoreFile.absolute.path}',
    );
  }
}

void validateApkFile(File file) {
  if (!FileSystemEntity.isFileSync(file.path)) {
    throw StateError('Missing Android APK input: ${file.path}');
  }
  if (file.lengthSync() < 4) {
    throw StateError('Empty or truncated Android APK input: ${file.path}');
  }
  final handle = file.openSync();
  try {
    final header = handle.readSync(4);
    if (header.length != 4 ||
        header[0] != 0x50 ||
        header[1] != 0x4b ||
        header[2] != 0x03 ||
        header[3] != 0x04) {
      throw StateError('Not a valid ZIP/APK archive: ${file.path}');
    }
  } finally {
    handle.closeSync();
  }
}

Future<List<AndroidPackageArtifact>> stageAndroidApks({
  required Directory sourceDir,
  required Directory outputDir,
  required InstallerVersion version,
  List<String> abis = androidReleaseAbis,
}) async {
  ensureAndroidOutputsAvailable(outputDir, version, abis: abis);

  final inputs = <String, File>{};
  for (final abi in abis) {
    final input = File('${sourceDir.path}/${androidApkInputFilename(abi)}');
    validateApkFile(input);
    inputs[abi] = input;
  }

  outputDir.createSync(recursive: true);

  final artifacts = <AndroidPackageArtifact>[];
  for (final abi in abis) {
    final outputName = androidApkOutputFilename(version, abi);
    final outputApk = File('${outputDir.path}/$outputName');
    inputs[abi]!.copySync(outputApk.path);
    final hash = await installerSha256(outputApk);
    final checksumFile = File('${outputApk.path}.sha256')
      ..writeAsStringSync('$hash  $outputName\n');
    artifacts.add(
      AndroidPackageArtifact(
        abi: abi,
        apk: outputApk,
        checksumFile: checksumFile,
        sha256: hash,
        sizeBytes: outputApk.lengthSync(),
      ),
    );
  }
  return artifacts;
}
