import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:pub_semver/pub_semver.dart';

class UpdateRelease {
  const UpdateRelease(this.version);
  final Version version;
}

/// Checks only on demand. Checking never downloads or installs an executable.
class GithubUpdateChecker {
  GithubUpdateChecker({Future<String> Function(Uri)? fetch})
    : _fetch = fetch ?? _fetchRelease;

  static final Uri latestReleaseApi = Uri.https(
    'api.github.com',
    '/repos/userSigma/no-white-writer/releases/latest',
  );
  static final Uri releasesPage = Uri.https(
    'github.com',
    '/userSigma/no-white-writer/releases/latest',
  );
  final Future<String> Function(Uri) _fetch;

  Future<UpdateRelease?> check(String installedVersion) async {
    final current = Version.parse(installedVersion);
    final json = jsonDecode(await _fetch(latestReleaseApi));
    if (json is! Map<String, dynamic> ||
        json['draft'] != false ||
        json['prerelease'] != false ||
        json['tag_name'] is! String) {
      throw const FormatException('Invalid stable release response');
    }
    final tag = json['tag_name'] as String;
    final latest = Version.parse(tag.startsWith('v') ? tag.substring(1) : tag);
    if (latest.isPreRelease) {
      throw const FormatException('Expected a stable release');
    }
    // Build metadata is not semantic-version precedence (e.g. +1 vs +2).
    final latestCore = Version(latest.major, latest.minor, latest.patch);
    final currentCore = Version(
      current.major,
      current.minor,
      current.patch,
      pre: current.isPreRelease ? current.preRelease.join('.') : null,
    );
    return latestCore > currentCore ? UpdateRelease(latest) : null;
  }

  static Future<String> _fetchRelease(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await (() async {
        final request = await client.getUrl(uri);
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/vnd.github+json',
        );
        request.headers.set(HttpHeaders.userAgentHeader, 'no-white-writer');
        request.headers.set('X-GitHub-Api-Version', '2022-11-28');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'Release request failed (${response.statusCode})',
            uri: uri,
          );
        }
        final bytes = <int>[];
        await for (final chunk in response) {
          bytes.addAll(chunk);
          if (bytes.length > 1024 * 1024) {
            throw const FormatException('Release response is too large');
          }
        }
        return utf8.decode(bytes);
      })().timeout(const Duration(seconds: 15));
    } finally {
      client.close(force: true);
    }
  }
}
