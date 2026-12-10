import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String installerSource() {
  final file = File('installer/no_white_writer.iss');
  expect(
    file.existsSync(),
    isTrue,
    reason: 'The Inno Setup script must exist.',
  );
  return file.readAsStringSync();
}

void main() {
  test('installer checksum does not depend on PowerShell modules', () {
    final builder = File('tool/build_windows_installer.dart')
        .readAsStringSync();
    expect(builder, isNot(contains('Get-FileHash')));
    expect(builder, isNot(contains('powershell.exe')));
  });

  test('installer has a stable AppId and supports admin, user, and custom directories', () {
    final source = installerSource();
    expect(source, contains('ce99ca45-fdcf-4d6f-8f1c-74f7dd3b086b'));
    expect(source, contains('#define AppDirName "No White Writer"'));
    expect(source, contains('PrivilegesRequired=admin'));
    expect(
      source,
      contains('PrivilegesRequiredOverridesAllowed=dialog commandline'),
    );
    expect(source, contains(r'DefaultDirName={autopf}\{#AppDirName}'));
    expect(source, contains('AppendDefaultDirName=yes'));
    expect(source, contains('UsePreviousAppDir=yes'));
    expect(source, contains('UsePreviousPrivileges=yes'));
    expect(source, contains('ArchitecturesAllowed=x64compatible'));
    expect(source, contains(r"ExpandConstant('{commonpf}\{#AppDirName}')"));
    expect(
      source,
      contains(r"ExpandConstant('{localappdata}\Programs\{#AppDirName}')"),
    );
    expect(source, contains('function ResolveCustomInstallDir('));
    expect(source, contains('BrowseForFolder('));
    expect(source, contains(r'{autodesktop}\不白写作'));
    expect(source, contains('LanguageDetectionMethod=uilanguage'));
    expect(source, contains('ShowLanguageDialog=no'));
    expect(
      source,
      contains(
        r'Name: "chinesesimplified"; MessagesFile: "languages\ChineseSimplified.isl"',
      ),
    );
    expect(
      source,
      contains(
        r'Name: "chinesetraditional"; MessagesFile: "languages\ChineseTraditional.isl"',
      ),
    );
    expect(source, contains('chinesesimplified.InstallDirPageTitle='));
    expect(source, contains('chinesetraditional.InstallDirPageTitle='));
    final zhHans = File('installer/languages/ChineseSimplified.isl');
    final zhHant = File('installer/languages/ChineseTraditional.isl');
    expect(zhHans.existsSync(), isTrue);
    expect(zhHant.existsSync(), isTrue);
    expect(zhHans.readAsStringSync(), contains(r'LanguageID=$0804'));
    expect(zhHant.readAsStringSync(), contains(r'LanguageID=$0404'));
    expect(source, contains('procedure DetectPreviousInstall()'));
    expect(source, contains('function UninstallPreviousVersion('));
    expect(source, contains('function ExtractUninstallExe('));
    expect(source, contains('/VERYSILENT /NORESTART /SUPPRESSMSGBOXES'));
    expect(source, contains('chinesesimplified.UpgradePageTitle='));
    expect(source, contains('chinesetraditional.UpgradePageTitle='));
  });

  test(
    'installer includes complete staged files and optional desktop shortcut',
    () {
      final source = installerSource();
      expect(source, contains('recursesubdirs createallsubdirs'));
      expect(source, contains('SetupIconFile='));
      expect(source, contains('app_icon.ico'));
      expect(source, contains('desktopicon'));
      expect(source, contains('Flags: unchecked'));
      expect(source, contains('skipifsilent'));
      expect(source, contains('VersionInfoVersion={#WindowsVersion}'));
      expect(source, contains('UninstallDisplayName={#AppName}'));
      expect(
        source,
        isNot(contains('UninstallDisplayName={#AppName} {#AppVersion}')),
      );
      expect(source, contains('GetVersionNumbersString'));
    },
  );

  test('setup never closes writing processes or purges author data', () {
    final source = installerSource();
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

  test('Windows CI compiles setup alongside the Release runtime artifact', () {
    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(
      ci,
      contains('dart run tool/build_windows_installer.dart --skip-build'),
    );
    expect(ci, contains('build/windows/x64/runner/Release/'));
    expect(ci, contains('build/packages/*-setup.exe'));
    expect(ci, contains('build/packages/*-setup.exe.sha256'));
    expect(ci, contains('innosetup'));
  });

  test('tagged release publishes installer setup and SHA-256 only', () {
    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(
      release,
      contains('dart run tool/build_windows_installer.dart --skip-build'),
    );
    expect(release, isNot(contains('build/packages/*.zip')));
    expect(release, isNot(contains('Compress-Archive')));
    expect(release, contains('build/packages/*-setup.exe'));
    expect(release, contains('build/packages/*-setup.exe.sha256'));
    expect(release, contains('contents: write'));
    expect(release, contains('softprops/action-gh-release@v2'));
    expect(release, contains('innosetup'));
  });
}
