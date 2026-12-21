import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/i18n/i18n.dart';
import 'package:no_white_writer/core/platform/path_utils.dart';
import 'package:no_white_writer/core/storage/data_directory_config.dart';
import 'package:no_white_writer/ui/android_directory_picker_dialog.dart';
import 'package:no_white_writer/ui/theme/live_theme_scope.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

Directory _createTempRoot([String prefix = 'nww_dir_picker_']) {
  final Directory dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });
  return dir;
}

Future<void> _waitForCondition(
  WidgetTester tester,
  bool Function() predicate, {
  String? reason,
  int maxIterations = 200,
}) async {
  for (int i = 0; i < maxIterations; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    if (predicate()) {
      await tester.pumpAndSettle();
      return;
    }
  }
  fail(reason ?? 'Timed out waiting for async UI condition');
}

Future<void> _waitForPickerLoaded(WidgetTester tester) async {
  await _waitForCondition(
    tester,
    () =>
        find
            .byKey(const ValueKey('android-directory-picker'))
            .evaluate()
            .isNotEmpty &&
        find.byKey(const ValueKey('dir-picker-loading')).evaluate().isEmpty,
    reason: 'Timed out waiting for directory picker listing to finish',
  );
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
  await _waitForPickerLoaded(tester);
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
        await _waitForPickerLoaded(tester);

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
        await _waitForPickerLoaded(tester);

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
        await _waitForPickerLoaded(tester);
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
        await _waitForPickerLoaded(tester);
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
    'initialDirectory nested inside root starts there; outside, parent, .. traversal, and sibling prefix collision fall back to root',
    (WidgetTester tester) async {
      final Directory container = _createTempRoot();
      final Directory root = Directory(pathJoin(container.path, 'root'))
        ..createSync();
      final Directory nested = Directory(pathJoin(root.path, 'Sync'))
        ..createSync();
      final Directory siblingPrefix = Directory(
        pathJoin(container.path, 'root2'),
      )..createSync();
      final Directory outside = Directory(pathJoin(container.path, 'outside'))
        ..createSync();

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
      await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
      await tester.pumpAndSettle();

      // Case 2: outside root
      for (final String escapingPath in <String>[
        outside.path,
        root.parent.path,
        siblingPrefix.path,
        '${nested.path}${Platform.pathSeparator}..${Platform.pathSeparator}..${Platform.pathSeparator}outside',
      ]) {
        await _pumpPickerHost(
          tester,
          rootDirectory: root,
          initialDirectory: escapingPath,
          onResult: (_) {},
        );
        await _openPicker(tester);
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('dir-picker-current-path')),
              )
              .data,
          equals(normalizeDirectoryPath(root.absolute.path)),
          reason: 'Escaping path "$escapingPath" must fall back to root',
        );
        expect(
          _isButtonDisabled(
            tester,
            find.byKey(const ValueKey('dir-picker-up')),
          ),
          isTrue,
        );
        await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
        await tester.pumpAndSettle();
      }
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
      await _waitForPickerLoaded(tester);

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
    'Escape key navigates up in subdirectory, then cancels returning null at root',
    (WidgetTester tester) async {
      final Directory root = _createTempRoot();
      final Directory child = Directory(pathJoin(root.path, 'Drafts'))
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

      // Escape in subdirectory goes up to root
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _waitForPickerLoaded(tester);

      expect(received, isFalse);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('dir-picker-current-path')))
            .data,
        equals(normalizeDirectoryPath(root.absolute.path)),
      );

      // Escape at root dismisses dialog returning null
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(received, isTrue);
      expect(picked, isNull);
      expect(
        find.byKey(const ValueKey('android-directory-picker')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'unreadable or missing directory shows dir-picker-list-error and disables Select and New Folder while keeping Cancel enabled',
    (WidgetTester tester) async {
      final Directory parent = _createTempRoot();
      final Directory missingRoot = Directory(
        pathJoin(parent.path, 'does_not_exist'),
      );
      bool received = false;
      String? picked = 'UNSET';

      await _pumpPickerHost(
        tester,
        rootDirectory: missingRoot,
        onResult: (String? value) {
          received = true;
          picked = value;
        },
      );
      await _openPicker(tester);

      expect(
        find.byKey(const ValueKey('dir-picker-list-error')),
        findsOneWidget,
      );
      expect(
        _isButtonDisabled(
          tester,
          find.byKey(const ValueKey('dir-picker-select')),
        ),
        isTrue,
      );
      expect(
        _isButtonDisabled(
          tester,
          find.byKey(const ValueKey('dir-picker-new-folder')),
        ),
        isTrue,
      );
      expect(
        _isButtonDisabled(
          tester,
          find.byKey(const ValueKey('dir-picker-cancel')),
        ),
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('dir-picker-cancel')));
      await tester.pumpAndSettle();
      expect(received, isTrue);
      expect(picked, isNull);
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

      for (final String badName in const <String>[
        '',
        '   ',
        '.',
        '..',
        'a/b',
        r'a\b',
        'bad:name',
        'bad*name',
        'trailing.',
      ]) {
        await tester.enterText(input, badName);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(
          find.text('文件夹名称无效'),
          findsOneWidget,
          reason: 'Expected "$badName" to be rejected as invalid folder name',
        );
      }

      // Name colliding with an existing file -> inline createFailed error
      File(pathJoin(root.path, 'ExistingFile')).writeAsStringSync('occupied');
      await tester.enterText(input, 'ExistingFile');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await _waitForCondition(
        tester,
        () => find.textContaining('创建文件夹失败：').evaluate().isNotEmpty,
        reason: 'Timed out waiting for inline createFailed error',
      );
      expect(
        find.byKey(const ValueKey('dir-picker-new-folder-error')),
        findsOneWidget,
      );

      // Valid folder name 'NovelSync' -> creates on disk and enters it
      final Directory expectedDir = Directory(pathJoin(root.path, 'NovelSync'));
      await tester.enterText(input, 'NovelSync');
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await _waitForCondition(
        tester,
        () =>
            find
                .byKey(const ValueKey('dir-picker-new-folder-dialog'))
                .evaluate()
                .isEmpty &&
            find.byKey(const ValueKey('dir-picker-loading')).evaluate().isEmpty,
        reason: 'Timed out waiting for NovelSync creation and navigation',
      );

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

  testWidgets(
    'IME composing guard disables New Folder confirm/cancel and blocks pop while composing',
    (WidgetTester tester) async {
      final Directory root = _createTempRoot();

      await _pumpPickerHost(tester, rootDirectory: root, onResult: (_) {});
      await _openPicker(tester);

      await tester.tap(find.byKey(const ValueKey('dir-picker-new-folder')));
      await tester.pumpAndSettle();

      final Finder input = find.byKey(
        const ValueKey('dir-picker-new-folder-input'),
      );
      final Finder confirm = find.byKey(
        const ValueKey('dir-picker-new-folder-confirm'),
      );
      final Finder cancel = find.byKey(
        const ValueKey('dir-picker-new-folder-cancel'),
      );

      final TextEditingController controller = tester
          .widget<TextBox>(input)
          .controller!;
      controller.value = const TextEditingValue(
        text: 'nihao',
        selection: TextSelection.collapsed(offset: 5),
        composing: TextRange(start: 0, end: 5),
      );
      await tester.pumpAndSettle();

      expect(_isButtonDisabled(tester, confirm), isTrue);
      expect(_isButtonDisabled(tester, cancel), isTrue);

      // Pop is blocked while composing
      final NavigatorState nav = tester.state<NavigatorState>(
        find.byType(Navigator),
      );
      await nav.maybePop();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dir-picker-new-folder-dialog')),
        findsOneWidget,
      );

      // Once composing finishes, buttons re-enable and creation succeeds
      controller.value = const TextEditingValue(
        text: '你好',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange.empty,
      );
      await tester.pumpAndSettle();

      expect(_isButtonDisabled(tester, confirm), isFalse);
      expect(_isButtonDisabled(tester, cancel), isFalse);

      await tester.tap(confirm);
      await _waitForCondition(
        tester,
        () =>
            find
                .byKey(const ValueKey('dir-picker-new-folder-dialog'))
                .evaluate()
                .isEmpty &&
            find.byKey(const ValueKey('dir-picker-loading')).evaluate().isEmpty,
        reason: 'Timed out waiting for folder creation after IME commit',
      );
      expect(Directory(pathJoin(root.path, '你好')).existsSync(), isTrue);
    },
  );

  testWidgets('tapping Cancel, close button, and wide backdrop return null', (
    WidgetTester tester,
  ) async {
    final Directory root = _createTempRoot();

    // 1. Bottom Cancel button (compact)
    bool received = false;
    String? picked = 'UNSET';
    await _pumpPickerHost(
      tester,
      rootDirectory: root,
      viewport: const Size(390, 844),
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

    // 2. Top-right Close icon button (compact)
    received = false;
    picked = 'UNSET';
    await _openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('dir-picker-close')));
    await tester.pumpAndSettle();
    expect(received, isTrue);
    expect(picked, isNull);

    // 3. Translucent backdrop (wide landscape 844x390)
    received = false;
    picked = 'UNSET';
    await _pumpPickerHost(
      tester,
      rootDirectory: root,
      viewport: const Size(844, 390),
      onResult: (String? value) {
        received = true;
        picked = value;
      },
    );
    await _openPicker(tester);
    await tester.tapAt(const Offset(10, 10));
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
