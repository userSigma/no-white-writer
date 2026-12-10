import 'package:package_info_plus/package_info_plus.dart';

/// Flutter embeds pubspec's version/build number in the installed package.
/// Do not duplicate the release number in source or translation strings.
Future<String> loadAppVersion() async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version}+${info.buildNumber}';
}
