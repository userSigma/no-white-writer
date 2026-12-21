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
  final seenAbis = <String>{};
  for (final abi in abis) {
    if (!seenAbis.add(abi)) {
      throw ArgumentError.value(abis, 'abis', 'Duplicate Android ABI: $abi');
    }
  }
  final outputType = FileSystemEntity.typeSync(output.path, followLinks: false);
  if (outputType != FileSystemEntityType.notFound &&
      outputType != FileSystemEntityType.directory) {
    throw StateError(
      'Output path already exists and is not a directory: ${output.path}',
    );
  }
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

bool _isPropertiesWhitespace(int codeUnit) =>
    codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0c;

String _trimLeadingPropertiesWhitespace(String text) {
  var start = 0;
  while (start < text.length &&
      _isPropertiesWhitespace(text.codeUnitAt(start))) {
    start++;
  }
  return text.substring(start);
}

bool _hasOddTrailingBackslashes(String line) {
  var count = 0;
  for (var i = line.length - 1; i >= 0 && line.codeUnitAt(i) == 0x5c; i--) {
    count++;
  }
  return count.isOdd;
}

String _unescapePropertyString(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (ch != r'\') {
      buffer.write(ch);
      continue;
    }
    if (i + 1 >= input.length) {
      break;
    }
    final next = input[++i];
    switch (next) {
      case 't':
        buffer.write('\t');
      case 'n':
        buffer.write('\n');
      case 'r':
        buffer.write('\r');
      case 'f':
        buffer.write('\f');
      case 'u':
        if (i + 4 >= input.length) {
          throw const FormatException(
            r'Malformed \uXXXX escape in android/key.properties.',
          );
        }
        final hex = input.substring(i + 1, i + 5);
        final codeUnit = int.tryParse(hex, radix: 16);
        if (codeUnit == null || !RegExp(r'^[0-9a-fA-F]{4}$').hasMatch(hex)) {
          throw const FormatException(
            r'Malformed \uXXXX escape in android/key.properties.',
          );
        }
        buffer.writeCharCode(codeUnit);
        i += 4;
      default:
        buffer.write(next);
    }
  }
  return buffer.toString();
}

Map<String, String> _readKeyProperties(File file) {
  final values = <String, String>{};
  final physicalLines = file.readAsStringSync().split(RegExp(r'\r\n|\n|\r'));

  for (var i = 0; i < physicalLines.length; i++) {
    var line = _trimLeadingPropertiesWhitespace(physicalLines[i]);
    if (line.isEmpty || line.startsWith('#') || line.startsWith('!')) {
      continue;
    }
    final logical = StringBuffer();
    while (_hasOddTrailingBackslashes(line)) {
      logical.write(line.substring(0, line.length - 1));
      if (i + 1 >= physicalLines.length) {
        line = '';
        break;
      }
      line = _trimLeadingPropertiesWhitespace(physicalLines[++i]);
    }
    logical.write(line);
    final entry = logical.toString();
    if (entry.isEmpty) continue;

    var keyEnd = 0;
    var escaped = false;
    while (keyEnd < entry.length) {
      final codeUnit = entry.codeUnitAt(keyEnd);
      if (!escaped &&
          (codeUnit == 0x3d || // =
              codeUnit == 0x3a || // :
              _isPropertiesWhitespace(codeUnit))) {
        break;
      }
      escaped = !escaped && codeUnit == 0x5c;
      keyEnd++;
    }

    var valueStart = keyEnd;
    while (valueStart < entry.length &&
        _isPropertiesWhitespace(entry.codeUnitAt(valueStart))) {
      valueStart++;
    }
    if (valueStart < entry.length &&
        (entry.codeUnitAt(valueStart) == 0x3d ||
            entry.codeUnitAt(valueStart) == 0x3a)) {
      valueStart++;
      while (valueStart < entry.length &&
          _isPropertiesWhitespace(entry.codeUnitAt(valueStart))) {
        valueStart++;
      }
    }

    final key = _unescapePropertyString(entry.substring(0, keyEnd));
    final value = _unescapePropertyString(entry.substring(valueStart));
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
  final underAndroid = File('${projectRoot.path}/android/$rawPath');
  if (FileSystemEntity.isFileSync(underAndroid.path)) {
    return underAndroid;
  }
  final underRepoRoot = File('${projectRoot.path}/$rawPath');
  if (FileSystemEntity.isFileSync(underRepoRoot.path)) {
    return underRepoRoot;
  }
  return underAndroid;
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
  final type = FileSystemEntity.typeSync(file.path, followLinks: false);
  switch (type) {
    case FileSystemEntityType.notFound:
      throw StateError('Missing Android APK input: ${file.path}');
    case FileSystemEntityType.link:
      throw StateError(
        'Android APK inputs must not be symbolic links: ${file.path}',
      );
    case FileSystemEntityType.file:
      break;
    default:
      throw StateError('Android APK input is not a regular file: ${file.path}');
  }
  final handle = file.openSync();
  try {
    if (handle.lengthSync() < 4) {
      throw StateError('Empty or truncated Android APK input: ${file.path}');
    }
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
