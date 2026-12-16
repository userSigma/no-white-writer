import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('setup never closes writing processes or purges author data', () {
    final file = File('installer/no_white_writer.iss');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'The Inno Setup script must exist.',
    );
    final source = file.readAsStringSync();
    expect(source, contains('CloseApplications=no'));
    expect(source, contains('RestartApplications=no'));
    expect(source, contains('function PrepareToInstall('));
    expect(source, contains('function InitializeUninstall(): Boolean;'));
    expect(source, contains('fmOpenReadWrite or fmShareExclusive'));
    for (final forbidden in [
      '[UninstallDelete]',
      '[InstallDelete]',
      'DelTree(',
      'DeleteFile(',
      'TerminateProcess',
      'taskkill',
      'instance.lock',
      '{userappdata}',
      '{userdocs}',
      'NWW_DATA_ROOT',
    ]) {
      expect(source, isNot(contains(forbidden)), reason: forbidden);
    }
  });
}
