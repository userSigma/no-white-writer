import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/breakpoints.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
import 'support/app_harness.dart';
import 'support/fake_platform.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

class _SettingsWriter extends AtomicFileWriter {
  bool fail = false;
  bool hold = false;
  final entered = Completer<void>();
  final release = Completer<void>();
  final List<String> writes = [];
  @override
  Future<void> writeAtomically(File target, String content) async {
    if (target.path.endsWith('settings.json')) {
      writes.add(content);
      if (hold && writes.length == 1) {
        entered.complete();
        await release.future;
      }
      if (fail) throw const FileSystemException('settings write fault');
    }
    await super.writeAtomically(target, content);
  }
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('settings-button')));
  await finishIo(
    tester,
    until: () =>
        find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
  );
  await tester.pumpAndSettle();
}

Future<void> _selectCategory(WidgetTester tester, String category) async {
  final button = find.byKey(ValueKey('settings-category-$category'));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  final semantics = find
      .ancestor(of: button, matching: find.byType(Semantics))
      .first;
  expect(tester.widget<Semantics>(semantics).properties.selected, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('设置防抖错误可见但不成为未处理异常，显式 flush 抛错且重试后才清除', () async {
    final writer = _SettingsWriter()..fail = true;
    final h = await createHarness(writer: writer);
    addTearDown(h.dispose);
    final errors = <Object>[];
    final done = Completer<void>();
    runZonedGuarded(() async {
      h.app.settings.setThemeMode('dark');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      done.complete();
    }, (error, stack) => errors.add(error));
    await done.future;
    try {
      expect(errors, isEmpty);
      expect(h.app.settings.saveError, contains('settings write fault'));
      await expectLater(
        h.app.settings.flush(),
        throwsA(isA<FileSystemException>()),
      );
      expect(h.app.settings.saveError, isNotNull);
    } finally {
      writer.fail = false;
    }
    await h.app.settings.flush();
    expect(h.app.settings.saveError, isNull);
    expect((await h.app.settingsStore.load()).themeMode, 'dark');
  });

  test('相同在途设置共用保存，新快照串行且不被之后的内存改动污染', () async {
    final writer = _SettingsWriter()..hold = true;
    final h = await createHarness(writer: writer);
    addTearDown(h.dispose);
    h.app.settings.setFontSize(18);
    final first = h.app.settings.flush();
    await writer.entered.future;
    final same = h.app.settings.flush();
    h.app.settings.setFontSize(20);
    final second = h.app.settings.flush();
    h.app.settings.setFontSize(26);
    // No third flush yet: the queued middle snapshot must stay at 20.
    try {
      expect(writer.writes.length, 1);
    } finally {
      writer.release.complete();
    }
    await Future.wait([first, same, second]);
    expect(writer.writes.length, 2);
    expect(jsonDecode(writer.writes[0])['fontSize'], 18);
    expect(jsonDecode(writer.writes[1])['fontSize'], 20);
    await h.app.settings.flush();
    expect((await h.app.settingsStore.load()).fontSize, 26);
  });

  for (final width in [1280.0, 900.0]) {
    for (final editor in [false, true]) {
      testWidgets('真实设置入口打开设置浮窗而非页面 $width editor=$editor', (tester) async {
        final h = await widgetHarness(tester, width: width);
        Widget home = shelfPage(app: h.app);
        if (editor) {
          final book = (await tester.runAsync(() async {
            final summary = await h.app.library.createBook('设置入口');
            return h.app.library.openBook(summary);
          }))!;
          home = editorPage(app: h.app, book: book);
        }
        await tester.pumpWidget(FluentApp(home: home));
        if (editor) {
          await finishIo(tester, until: () => editorReady(tester));
          if (width < 1200) {
            expect(find.byKey(const ValueKey('settings-button')), findsNothing);
            await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
            await tester.pumpAndSettle();
          }
        }
        await _openSettings(tester);
        expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
        await finishWidget(tester, h);
      });
    }
  }

  testWidgets('设置双栏分类：左侧导航固定，右侧仅展示对应设置', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    final navigation = find.byKey(const ValueKey('settings-categories'));
    final content = find.byKey(const ValueKey('settings-category-content'));
    expect(
      tester.getRect(navigation).right,
      lessThan(tester.getRect(content).left),
    );
    for (final label in ['外观', '编辑器', '文件', '关于']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('settings-language')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-system')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-light')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-dark')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-theme-create')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-font-size')), findsNothing);
    expect(find.byKey(const ValueKey('settings-data-path')), findsNothing);
    final navPosition = tester.getTopLeft(navigation);
    await _selectCategory(tester, 'editor');
    for (final key in [
      'settings-font-size',
      'settings-line-height',
      'settings-auto-indent',
      'settings-blank-line',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    h.app.settings.setFontSize(18);
    h.app.settings.setLineHeight(1.9);
    await tester.pumpAndSettle();
    expect(find.text('18 px'), findsOneWidget);
    expect(find.text('1.9 倍'), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-light')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-auto-indent')));
    await tester.pumpAndSettle();
    await _selectCategory(tester, 'files');
    expect(find.byKey(const ValueKey('settings-data-path')), findsOneWidget);
    expect(find.text('系统目录'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-system-logs-dir')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-open-data-path')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-font-size')), findsNothing);
    await _selectCategory(tester, 'about');
    expect(find.byKey(const ValueKey('settings-app-version')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-data-path')), findsNothing);
    await _selectCategory(tester, 'editor');
    expect(
      tester
          .widget<ToggleSwitch>(
            find.byKey(const ValueKey('settings-auto-indent')),
          )
          .checked,
      isTrue,
    );
    expect(tester.getTopLeft(navigation), navPosition);
    expect(
      find.byKey(const ValueKey('settings-close')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(600, 480), 1.0),
    (const Size(600, 480), 1.5),
    (const Size(600, 480), 2.0),
  ]) {
    testWidgets('设置浮窗在$size与$scale倍字号下收缩、切换并滚动且关闭可达', (tester) async {
      final h = await widgetHarness(
        tester,
        width: size.width,
        height: size.height,
      );
      await tester.pumpWidget(
        FluentApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: ScaffoldPage(
            content: Align(
              alignment: Alignment.topLeft,
              child: settingsMenuButton(app: h.app),
            ),
          ),
        ),
      );
      await _openSettings(tester);
      final surface = find
          .descendant(
            of: find.byKey(const ValueKey('settings-menu')),
            matching: find.byType(Container),
          )
          .first;
      final bounds = tester.getRect(surface);
      expect(bounds.width, lessThanOrEqualTo(800));
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(size.width));
      expect(bounds.top, greaterThanOrEqualTo(0));
      expect(bounds.bottom, lessThanOrEqualTo(size.height));
      if (size.width < 560) expect(bounds.width, greaterThan(280));
      final close = find.byKey(const ValueKey('settings-close'));
      expect(close.hitTestable(), findsOneWidget);
      for (final category in ['appearance', 'editor', 'files', 'about']) {
        await _selectCategory(tester, category);
        final navigation = tester.getRect(
          find.byKey(const ValueKey('settings-categories')),
        );
        final content = tester.getRect(
          find.byKey(const ValueKey('settings-category-content')),
        );
        if (size.width < Breakpoints.compact) {
          expect(navigation.bottom, lessThanOrEqualTo(content.top));
        } else {
          expect(navigation.right, lessThan(content.left));
        }
        expect(tester.takeException(), isNull, reason: category);
      }
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-app-version')),
      );
      await tester.pumpAndSettle();
      expect(close.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(close);
      await finishIo(tester);
      expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
      await finishWidget(tester, h);
    });
  }

  testWidgets('分类名随语言实时切换，选中状态及返回设置值保留', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(tester);
    await _openSettings(tester);
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English (en)'));
    await finishIo(tester);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Editor'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);
    await _selectCategory(tester, 'editor');
    final selected = find
        .ancestor(
          of: find.byKey(const ValueKey('settings-category-editor')),
          matching: find.byType(Semantics),
        )
        .first;
    expect(tester.widget<Semantics>(selected).properties.selected, isTrue);
    expect(find.text('Font size'), findsOneWidget);
    await _selectCategory(tester, 'appearance');
    expect(
      tester
          .widget<ComboBox<String>>(
            find.byKey(const ValueKey('settings-language')),
          )
          .value,
      'en',
    );
    await finishWidget(tester, h);
  });

  testWidgets('主题色卡网格集中新建、重命名和删除且保持原有流程', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    final create = find.byKey(const ValueKey('settings-theme-create'));
    expect(create, findsOneWidget);
    await tester.tap(create);
    await tester.pumpAndSettle();
    final createName = find
        .descendant(
          of: find.byType(ContentDialog).last,
          matching: find.byType(TextBox),
        )
        .first;
    await tester.enterText(createName, '布局主题');
    await tester.tap(find.text('创建并应用'));
    await finishIo(tester);
    final theme = h.app.settings.settings.customThemes.single;
    expect(theme.name, '布局主题');
    expect(h.app.settings.themeMode, 'custom:${theme.id}');
    expect(
      find.byKey(ValueKey('theme-card-custom-${theme.id}')),
      findsOneWidget,
    );
    final menu = find.byKey(ValueKey('custom-theme-menu-${theme.id}'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    final editName = find
        .descendant(
          of: find.byType(ContentDialog).last,
          matching: find.byType(TextBox),
        )
        .first;
    await tester.enterText(editName, '已编辑主题');
    await tester.tap(find.text('保存'));
    await finishIo(tester);
    expect(h.app.settings.settings.customThemes.single.name, '已编辑主题');
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await finishIo(tester);
    expect(h.app.settings.settings.customThemes, isEmpty);
    expect(h.app.settings.themeMode, 'system');
    expect(find.byKey(ValueKey('theme-card-custom-${theme.id}')), findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('settings-close 保存失败不关闭，重试成功后才关闭', (tester) async {
    final writer = _SettingsWriter();
    final h = await widgetHarness(tester, writer: writer);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    writer.fail = true;
    h.app.settings.setFontSize(22);
    try {
      await tester.tap(find.byKey(const ValueKey('settings-close')));
      await finishIo(tester);
      expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
      expect(find.textContaining('设置保存失败'), findsWidgets);
    } finally {
      writer.fail = false;
    }
    await tester.tap(find.byKey(const ValueKey('settings-close')));
    await finishIo(tester);
    expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
    expect((await tester.runAsync(h.app.settingsStore.load))!.fontSize, 22);
    await finishWidget(tester, h);
  });

  testWidgets('验收入口自动弹出同一设置浮窗，不出现旧设置页面', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(
      FluentApp(home: shelfPage(app: h.app, autoOpenSettings: true)),
    );
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    await _selectCategory(tester, 'about');
    expect(find.byKey(const ValueKey('settings-app-version')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('设置浮窗改主题、字号、行距、缩进与空行，关闭后落盘并可重开读取', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);

    await tester.tap(find.byKey(const ValueKey('theme-card-dark')));
    await finishIo(tester);
    expect(h.app.settings.themeMode, 'dark');

    await _selectCategory(tester, 'editor');
    await tester.tap(find.byKey(const ValueKey('settings-font-size')));
    await finishIo(tester);
    await tester.tap(find.text('20 px'));
    await finishIo(tester);
    expect(h.app.settings.settings.fontSize, 20);

    await tester.tap(find.byKey(const ValueKey('settings-line-height')));
    await finishIo(tester);
    await tester.tap(find.text('2.0 倍'));
    await finishIo(tester);
    expect(h.app.settings.settings.lineHeight, 2.0);

    await tester.tap(find.byKey(const ValueKey('settings-auto-indent')));
    await finishIo(tester);
    expect(h.app.settings.settings.autoIndent, isTrue);

    await tester.tap(find.byKey(const ValueKey('settings-blank-line')));
    await finishIo(tester);
    expect(h.app.settings.settings.blankLineBetween, isTrue);

    // ComboBox 弹层关闭后，Esc 直接关闭设置浮窗。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishIo(tester);
    expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
    await tester.runAsync(() => h.app.settings.flush());
    final saved = (await tester.runAsync(() => h.app.settingsStore.load()))!;
    expect(saved.themeMode, 'dark');
    expect(saved.fontSize, 20);
    expect(saved.lineHeight, 2.0);
    expect(saved.autoIndent, isTrue);
    expect(saved.blankLineBetween, isTrue);

    await _openSettings(tester);
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('ComboBox 弹层按 Esc 先关闭弹层，再按 Esc 才关闭设置浮窗', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await finishIo(tester);
    expect(find.text('English (en)'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishIo(tester);
    expect(find.text('English (en)'), findsNothing);
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishIo(tester);
    expect(find.byKey(const ValueKey('settings-menu')), findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('设置浮窗表面随主题实时换色，切换后内容仍可读', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(tester);
    await _openSettings(tester);
    // 打开期间切换主题：浮窗所在 FluentTheme 的菜单色必须即时跟随。
    expect(
      FluentTheme.of(
        tester.element(find.byKey(const ValueKey('settings-menu'))),
      ).menuColor,
      AppThemeData.light.menuSurface,
    );
    await tester.tap(find.byKey(const ValueKey('theme-card-dark')));
    await finishIo(tester);
    expect(h.app.settings.themeMode, 'dark');
    expect(
      FluentTheme.of(
        tester.element(find.byKey(const ValueKey('settings-menu'))),
      ).menuColor,
      AppThemeData.dark.menuSurface,
    );
    await finishWidget(tester, h);
  });

  testWidgets('设置保存失败时浮窗保留修改并显示重试，重试成功后清除错误', (tester) async {
    final writer = _SettingsWriter();
    final h = await widgetHarness(tester, writer: writer);
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    writer.fail = true;
    h.app.settings.setFontSize(22);
    await tester.tap(find.byKey(const ValueKey('settings-close')));
    await finishIo(
      tester,
      until: () =>
          find
              .byKey(const ValueKey('settings-save-error'))
              .evaluate()
              .isNotEmpty ||
          find.textContaining('设置保存失败').evaluate().isNotEmpty,
    );
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    expect(find.textContaining('设置保存失败'), findsWidgets);
    final errorFinder = find.byKey(const ValueKey('settings-save-error'));
    final errorText = tester.widget<Text>(errorFinder);
    final errorContext = tester.element(errorFinder);
    expect(errorText.style?.color, dangerColor(errorContext));
    expect(
      errorText.style?.color,
      isNot(FluentTheme.of(errorContext).accentColor.darkest),
    );
    await _selectCategory(tester, 'about');
    expect(find.textContaining('设置保存失败'), findsWidgets);
    writer.fail = false;
    await tester.ensureVisible(find.text('重试保存'));
    await tester.pump();
    await tester.tap(find.text('重试保存'));
    await finishIo(tester);
    expect(find.textContaining('设置保存失败'), findsNothing);
    expect((await tester.runAsync(h.app.settingsStore.load))!.fontSize, 22);
    expect(find.text('设置已保存'), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('数据目录选择期间阻止关闭，选择器异常保留原目录并显示错误', (tester) async {
    final h = await widgetHarness(tester);
    final platform = h.app.platform as FakePlatformServices;
    platform.directorySelection = Completer<String?>();
    await tester.pumpWidget(FluentApp(home: shelfPage(app: h.app)));
    await _openSettings(tester);
    await _selectCategory(tester, 'files');
    final change = find.byKey(const ValueKey('settings-change-data-path'));
    await tester.ensureVisible(change);
    await tester.tap(change);
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('settings-close')))
          .onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    platform.directorySelection!.complete(null);
    await finishIo(tester);
    platform.directorySelection = null;
    platform.directoryError = StateError('picker fault');
    await tester.tap(change);
    await finishIo(tester);
    expect(find.textContaining('picker fault'), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('编辑器中打开设置前先提交未保存的卷名草稿', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('草稿保护');
      return h.app.library.openBook(summary);
    }))!;
    await tester.pumpWidget(
      FluentApp(
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    final volume = book.volumes.first;
    // Inline rename only mounts its TextBox while the row is in edit mode,
    // which is entered through the volume menu.
    await tapWithMouse(
      tester,
      find.byKey(ValueKey('volume-menu-${volume.id}')),
    );
    await finishIo(tester, until: () => find.text('重命名').evaluate().isNotEmpty);
    await tester.tap(find.text('重命名'));
    await finishIo(
      tester,
      until: () => find
          .byKey(ValueKey('volume-name-${volume.id}'))
          .evaluate()
          .isNotEmpty,
    );
    final input = find.byKey(ValueKey('volume-name-${volume.id}'));
    expect(input, findsOneWidget);
    await tester.enterText(input, '写了一半的卷名');
    await tester.pump();
    await _openSettings(tester);
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
    final refreshed = (await tester.runAsync(
      () => h.app.library.readBookDetails(h.app.library.books.first),
    ))!;
    expect(refreshed.volumes.first.title, '写了一半的卷名');
    await finishWidget(tester, h);
  });

  testWidgets('外观显示实时写作预览且关闭按钮始终可达', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app, autoOpenSettings: true),
      ),
    );
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-theme-preview')),
      findsOneWidget,
    );
    final chapter = find.descendant(
      of: find.byKey(const ValueKey('settings-theme-preview')),
      matching: find.text('雨停之后'),
    );
    final chapterStyle = tester.widget<Text>(chapter).style;
    expect(chapterStyle?.fontFamily, kLiteraryFontFamily);
    expect(
      chapterStyle?.fontWeight,
      anyOf(isNull, FontWeight.normal),
      reason: '单字重文楷不合成粗体',
    );
    final preview = find.byKey(const ValueKey('settings-theme-preview-body'));
    expect(
      tester.widget<Text>(preview).style!.fontSize,
      h.app.settings.settings.fontSize,
    );
    h.app.settings.setFontSize(22);
    h.app.settings.setLineHeight(2.1);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(preview).style!.fontSize, 22);
    expect(tester.widget<Text>(preview).style!.height, 2.1);
    final close = tester.getRect(find.byKey(const ValueKey('settings-close')));
    expect(close.bottom, lessThanOrEqualTo(700));
    expect(close.right, lessThanOrEqualTo(1280));
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('只读数据路径使用统一菜单且没有撤销语义', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app, autoOpenSettings: true),
      ),
    );
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    await _selectCategory(tester, 'files');
    final path = find.byKey(const ValueKey('settings-data-path'));
    final box = tester.widget<TextBox>(path);
    expect(box.readOnly, isTrue);
    await tester.tap(path);
    box.controller!.selection = TextSelection(
      baseOffset: 0,
      extentOffset: box.controller!.text.length,
    );
    final editable = find.descendant(
      of: path,
      matching: find.byType(EditableText),
    );
    expect(tester.state<EditableTextState>(editable).showToolbar(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('text-context-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('text-action-copy')), findsOneWidget);
    final field = tester.widget<EditableText>(editable);
    expect(field.focusNode.hasFocus, isTrue, reason: '菜单保持只读文本焦点与选区');
    expect(field.selectionColor, isNotNull);
    final textLuminance = field.style.color!.computeLuminance();
    final fillLuminance = field.selectionColor!.computeLuminance();
    final contrast = textLuminance >= fillLuminance
        ? (textLuminance + 0.05) / (fillLuminance + 0.05)
        : (fillLuminance + 0.05) / (textLuminance + 0.05);
    expect(contrast, greaterThanOrEqualTo(4.5), reason: '只读输入框的实际选区仍须可读');
    expect(find.textContaining('撤销'), findsNothing);
    expect(find.byKey(const ValueKey('text-action-cut')), findsNothing);
    expect(find.byKey(const ValueKey('text-action-paste')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });
}
