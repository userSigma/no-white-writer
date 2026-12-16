import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/i18n/i18n.dart';
import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/storage/data_directory_config.dart';
import 'package:no_white_writer/ui/android_directory_picker_dialog.dart';
import 'package:no_white_writer/ui/theme/live_theme_scope.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

Directory _createTempRoot() {
  final Directory dir = Directory.systemTemp.createTempSync('nww_dir_picker_');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  return dir;
}

Future<void> _pumpPickerHost(
  WidgetTester tester, {
  required Directory rootDirectory,
  String? initialDirectory,
  required ValueSetter<String?> onResult,
  Size viewport = const Size(390, 844),
  String languageCode = 'zh-CN',
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final I18nController i18n = I18nController()..setLanguage(languageCode);
  addTearDown(i18n.dispose);

  await tester.pumpWidget(
    FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      darkTheme: buildFluentTheme(AppThemeData.dark),
      themeMode: ThemeMode.light,
      locale: localeOfLanguageCode(languageCode),
      localizationsDelegates: FluentLocalizations.localizationsDelegates,
      supportedLocales: FluentLocalizations.supportedLocales,
      builder: (BuildContext context, Widget? child) {
        return LiveFluentThemeScope(
          themeData: buildFluentTheme(AppThemeData.light),
          appTheme: AppThemeData.light,
          child: I18nScope(
            controller: i18n,
            languageCode: languageCode,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: Builder(
        builder: (BuildContext context) => Center(
          child: FilledButton(
            key: const ValueKey('open-picker'),
            onPressed: () async {
              final String? picked = await showAndroidDirectoryPicker(
                context,
                rootDirectory: rootDirectory,
                initialDirectory: initialDirectory,
              );
              onResult(picked);
            },
            child: const Text('Open Picker'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('open-picker')));
  await tester.pumpAndSettle();
}

bool _isButtonDisabled(WidgetTester tester, Finder finder) {
  final Widget widget = tester.widget(finder);
  if (widget is Button) return widget.onPressed == null;
  if (widget is IconButton) return widget.onPressed == null;
  if (widget is FilledButton) return widget.onPressed == null;
  fail('Unsupported button type: ${widget.runtimeType}');
}

void main() {
  for (final Size viewport in const <Size>[Size(390, 844), Size(844, 390)]) {
    final String label = '${viewport.width.toInt()}x${viewport.height.toInt()}';

    testWidgets(
      '[$label] lists subdirectories sorted case-insensitively, hides dot folders and files, displays current path',
      (WidgetTester tester) async {
        final Directory root = _createTempRoot();
        Directory(pathJoin(root.path, 'zebra')).createSync();
        Directory(pathJoin(root.path, 'Alpha')).createSync();
        Directory(pathJoin(root.path, 'beta')).createSync();
        Directory(pathJoin(root.path, '.hidden')).createSync();
        Directory(pathJoin(root.path, '.Trash')).createSync();
        File(pathJoin(root.path, 'notes.txt')).writeAsStringSync('plain file');

        await _pumpPickerHost(
          tester,
          rootDirectory: root,
          viewport: viewport,
          onResult: (_) {},
        );
        await _openPicker(tester);

        expect(tester.takeException(), isNull);
        final Text pathText = tester.widget<Text>(
          find.byKey(const ValueKey('dir-picker-current-path')),
        );
        expect(
          pathText.data,
          equals(normalizeDirectoryPath(root.absolute.path)),
        );

        expect(find.text('Alpha'), findsOneWidget);
        expect(find.text('beta'), findsOneWidget);
        expect(find.text('zebra'), findsOneWidget);
        expect(find.text('.hidden'), findsNothing);
        expect(find.text('.Trash'), findsNothing);
        expect(find.text('notes.txt'), findsNothing);

        final double alphaY = tester.getTopLeft(find.text('Alpha')).dy;
        final double betaY = tester.getTopLeft(find.text('beta')).dy;
        final double zebraY = tester.getTopLeft(find.text('zebra')).dy;
        expect(alphaY, lessThan(betaY));
        expect(betaY, lessThan(zebraY));
      },
    );

    testWidgets(
      '[$label] navigates into subdirectory, enforces root boundary on Up button, and shows empty state',
      (WidgetTester tester) async {
        final Directory root = _createTempRoot();
        final Directory docs = Directory(pathJoin(root.path, 'Documents'))
          ..createSync();
        final Directory leaf = Directory(pathJoin(docs.path, 'No White Writer'))
          ..createSync();

        await _pumpPickerHost(
          tester,
          rootDirectory: root,
          viewport: viewport,
          onResult: (_) {},
        );
        await _openPicker(tester);

        final Finder upButton = find.byKey(const ValueKey('dir-picker-up'));
        expect(_isButtonDisabled(tester, upButton), isTrue);

        // Enter Documents
        await tester.tap(find.text('Documents'));
        await tester.pumpAndSettle();

        expect(_isButtonDisabled(tester, upButton), isFalse);
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data,
          equals(normalizeDirectoryPath(docs.absolute.path)),
        );
        expect(find.text('No White Writer'), findsOneWidget);

        // Enter leaf directory with no subfolders
        await tester.tap(find.text('No White Writer'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data,
          equals(normalizeDirectoryPath(leaf.absolute.path)),
        );
        expect(find.text('此文件夹下没有子目录'), findsOneWidget);

        // Go up to Documents
        await tester.tap(upButton);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data,
          equals(normalizeDirectoryPath(docs.absolute.path)),
        );

        // Go up to root — Up becomes disabled again and never escapes root
        await tester.tap(upButton);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data,
          equals(normalizeDirectoryPath(root.absolute.path)),
        );
        expect(_isButtonDisabled(tester, upButton), isTrue);
      },
    );
  }

  testWidgets(
    'initialDirectory nested inside root starts there; outside root safely falls back to root',
    (WidgetTester tester) async {
      final Directory root = _createTempRoot();
      final Directory nested = Directory(pathJoin(root.path, 'Sync'))
        ..createSync();
      final Directory outside = _createTempRoot();

      // Case 1: nested inside root
      await _pumpPickerHost(
        tester,
        rootDirectory: root,
        initialDirectory: nested.path,
        onResult: (_) {},
      );
      await _openPicker(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(nested.absolute.path)),
      );
      expect(
        _isButtonDisabled(tester, find.byKey(const ValueKey('dir-picker-up'))),
        isFalse,
      );

      // Dismiss picker
      await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
      await tester.pumpAndSettle();

      // Case 2: outside root
      await _pumpPickerHost(
        tester,
        rootDirectory: root,
        initialDirectory: outside.path,
        onResult: (_) {},
      );
      await _openPicker(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(root.absolute.path)),
      );
      expect(
        _isButtonDisabled(tester, find.byKey(const ValueKey('dir-picker-up'))),
        isTrue,
      );

      // Dismiss picker
      await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
      await tester.pumpAndSettle();

      // Case 3: parent of root
      await _pumpPickerHost(
        tester,
        rootDirectory: root,
        initialDirectory: root.parent.path,
        onResult: (_) {},
      );
      await _openPicker(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(root.absolute.path)),
      );
      expect(
        _isButtonDisabled(tester, find.byKey(const ValueKey('dir-picker-up'))),
        isTrue,
      );
    },
  );

  testWidgets(
    'Android system back (Navigator.maybePop) navigates up in subdirectory, then cancels returning null at root',
    (WidgetTester tester) async {
      final Directory root = _createTempRoot();
      final Directory child = Directory(pathJoin(root.path, 'Books'))
        ..createSync();
      bool received = false;
      String? picked = 'UNSET';

      await _pumpPickerHost(
        tester,
        rootDirectory: root,
        initialDirectory: child.path,
        onResult: (String? value) {
          received = true;
          picked = value;
        },
      );
      await _openPicker(tester);

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(child.absolute.path)),
      );

      // First back: moves up to root without dismissing the dialog
      final NavigatorState nav = tester.state<NavigatorState>(
        find.byType(Navigator),
      );
      await nav.maybePop();
      await tester.pumpAndSettle();

      expect(received, isFalse);
      expect(
        find.byKey(const ValueKey('dir-picker-current-path')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(root.absolute.path)),
      );

      // Second back at root: dismisses dialog and returns null
      await nav.maybePop();
      await tester.pumpAndSettle();

      expect(received, isTrue);
      expect(picked, isNull);
      expect(
        find.byKey(const ValueKey('dir-picker-current-path')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'creating a new folder validates invalid names inline, creates valid folder on disk, enters it, and Select returns exact absolute path',
    (WidgetTester tester) async {
      final Directory root = _createTempRoot();
      String? picked;

      await _pumpPickerHost(
        tester,
        rootDirectory: root,
        onResult: (String? value) => picked = value,
      );
      await _openPicker(tester);

      await tester.tap(find.byKey(const ValueKey('dir-picker-new-folder')));
      await tester.pumpAndSettle();

      final Finder input = find.byKey(
        const ValueKey('dir-picker-new-folder-input'),
      );
      final Finder confirm = find.byKey(
        const ValueKey('dir-picker-new-folder-confirm'),
      );
      expect(input, findsOneWidget);
      expect(confirm, findsOneWidget);

      // Empty name -> inline invalidName error
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // Whitespace-only -> inline invalidName error
      await tester.enterText(input, '   ');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // '.' -> inline invalidName error
      await tester.enterText(input, '.');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // '..' -> inline invalidName error
      await tester.enterText(input, '..');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // 'a/b' -> inline invalidName error
      await tester.enterText(input, 'a/b');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // 'a\b' -> inline invalidName error
      await tester.enterText(input, r'a\b');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('文件夹名称无效'), findsOneWidget);

      // Name colliding with an existing file -> inline createFailed error
      File(pathJoin(root.path, 'ExistingFile')).writeAsStringSync('occupied');
      await tester.enterText(input, 'ExistingFile');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dir-picker-new-folder-error')),
        findsOneWidget,
      );
      expect(find.textContaining('创建文件夹失败：'), findsOneWidget);

      // Valid folder name 'NovelSync' -> creates on disk and enters it
      await tester.enterText(input, 'NovelSync');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final Directory expectedDir = Directory(pathJoin(root.path, 'NovelSync'));
      expect(expectedDir.existsSync(), isTrue);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(expectedDir.absolute.path)),
      );

      // Select This Folder returns exact absolute path
      await tester.tap(find.byKey(const ValueKey('dir-picker-select')));
      await tester.pumpAndSettle();

      expect(picked, equals(normalizeDirectoryPath(expectedDir.absolute.path)));
    },
  );

  testWidgets('tapping Cancel returns null', (WidgetTester tester) async {
    final Directory root = _createTempRoot();
    bool received = false;
    String? picked = 'UNSET';

    await _pumpPickerHost(
      tester,
      rootDirectory: root,
      onResult: (String? value) {
        received = true;
        picked = value;
      },
    );
    await _openPicker(tester);

    await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
    await tester.pumpAndSettle();

    expect(received, isTrue);
    expect(picked, isNull);
  });

  for (final Size viewport in const <Size>[Size(360, 800), Size(844, 390)]) {
    final String label = '${viewport.width.toInt()}x${viewport.height.toInt()}';

    testWidgets(
      '[$label] renders picker and new-folder dialog with zero RenderFlex overflow',
      (WidgetTester tester) async {
        final List<FlutterErrorDetails> errors = <FlutterErrorDetails>[];
        final void Function(FlutterErrorDetails)? prevOnError =
            FlutterError.onError;
        FlutterError.onError = (FlutterErrorDetails details) {
          errors.add(details);
        };
        addTearDown(() => FlutterError.onError = prevOnError);

        final Directory root = _createTempRoot();
        Directory(
          pathJoin(
            root.path,
            'A Very Long Folder Name That Should Ellipsize Cleanly Without Overflowing',
          ),
        ).createSync();
        Directory(pathJoin(root.path, 'Documents')).createSync();

        await _pumpPickerHost(
          tester,
          rootDirectory: root,
          viewport: viewport,
          languageCode: 'en',
          onResult: (_) {},
        );
        await _openPicker(tester);

        // Open New Folder dialog and trigger inline error to verify dialog layout too
        await tester.tap(find.byKey(const ValueKey('dir-picker-new-folder')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('dir-picker-new-folder-confirm')),
        );
        await tester.pumpAndSettle();

        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
