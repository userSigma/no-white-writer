import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

Future<AppHarness> openReviewSettings(
  WidgetTester tester, {
  double width = 1280,
}) async {
  final h = await widgetHarness(tester, width: width, height: 700);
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
  return h;
}

Future<void> selectReviewCategory(WidgetTester tester, String category) async {
  await tester.tap(find.byKey(ValueKey('settings-category-$category')));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in <double>[900, 1280]) {
    testWidgets('外观显示实时写作预览且关闭按钮始终可达 $width', (tester) async {
      final h = await openReviewSettings(tester, width: width);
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
      expect(find.byKey(const ValueKey('settings-done')), findsNothing);
      final close = tester.getRect(
        find.byKey(const ValueKey('settings-close')),
      );
      expect(close.bottom, lessThanOrEqualTo(700));
      expect(close.right, lessThanOrEqualTo(width));
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('长字号菜单限高并保持滚动选择', (tester) async {
    final h = await openReviewSettings(tester);
    await selectReviewCategory(tester, 'editor');
    final combo = tester.widget<ComboBox<double>>(
      find.byKey(const ValueKey('settings-font-size')),
    );
    expect(combo.popupConstraints, isNotNull);
    expect(combo.popupConstraints!.maxHeight, lessThanOrEqualTo(280));
    expect(
      combo.items!.map((item) => item.value),
      containsAll(<double>[14, 28]),
    );
    await finishWidget(tester, h);
  });

  testWidgets('只读数据路径使用统一菜单且没有撤销语义', (tester) async {
    final h = await openReviewSettings(tester);
    await selectReviewCategory(tester, 'files');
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

  testWidgets('数据路径可以一键完整复制', (tester) async {
    String? clipboard;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final h = await openReviewSettings(tester, width: 900);
    await selectReviewCategory(tester, 'files');
    final path = tester
        .widget<TextBox>(find.byKey(const ValueKey('settings-data-path')))
        .controller!
        .text;
    final copy = find.byKey(const ValueKey('settings-copy-data-path'));
    expect(copy, findsOneWidget);
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(clipboard, path);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('设置分类选中胶囊使用主题强调文字色，移除竖线标记', (tester) async {
    final h = await openReviewSettings(tester);
    final current = find.byKey(const ValueKey('settings-category-appearance'));
    final theme = appThemeOf(tester.element(current));
    expect(
      tester
          .widget<Button>(current)
          .style!
          .backgroundColor!
          .resolve(<WidgetState>{}),
      theme.activeSurface,
    );
    expect(
      find.byKey(const ValueKey('settings-category-marker-appearance')),
      findsNothing,
    );
    final activeText = tester.widget<Text>(
      find.descendant(of: current, matching: find.text('外观')),
    );
    expect(activeText.style?.color, theme.accentText);
    expect(activeText.style?.fontWeight, FontWeight.normal);
    final inactive = find.byKey(const ValueKey('settings-category-editor'));
    final inactiveText = tester.widget<Text>(
      find.descendant(of: inactive, matching: find.text('编辑器')),
    );
    expect(inactiveText.style?.color, theme.bodyText);
    expect(inactiveText.style?.fontWeight, FontWeight.normal);
    await finishWidget(tester, h);
  });

  testWidgets('设置分类移入和移出直接切换底色，不闪现深灰', (tester) async {
    final previousStrategy = FocusManager.instance.highlightStrategy;
    addTearDown(
      () => FocusManager.instance.highlightStrategy = previousStrategy,
    );
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    final h = await openReviewSettings(tester);
    final active = find.byKey(const ValueKey('settings-category-appearance'));
    final other = find.byKey(const ValueKey('settings-category-editor'));
    final theme = appThemeOf(tester.element(active));
    Color? fill(Finder row) {
      final box = find.descendant(
        of: find.descendant(of: row, matching: find.byType(PhysicalModel)),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox && widget.decoration is ShapeDecoration,
        ),
      );
      return (tester.widget<DecoratedBox>(box).decoration as ShapeDecoration)
          .color;
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(5, 5));
    expect(fill(active), theme.activeSurface);
    expect(fill(other), Colors.transparent);

    final target = tester.getCenter(other);
    await mouse.moveTo(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    expect(fill(other), theme.hoverSurface, reason: '移入途中也使用浅灰底色');
    expect(fill(active), theme.activeSurface);

    await mouse.down(target);
    await tester.pump(const Duration(milliseconds: 120));
    expect(fill(other), theme.hoverSurface, reason: '按住尚未选中时仍是浅灰');
    await mouse.up();
    await tester.pump();
    expect(fill(other), theme.activeSurface);
    expect(fill(active), Colors.transparent);

    await mouse.moveTo(tester.getCenter(active));
    await tester.pump();
    expect(fill(active), theme.hoverSurface);
    expect(fill(other), theme.activeSurface);

    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    expect(fill(active), Colors.transparent, reason: '移出途中不出现深灰');
    expect(fill(other), theme.activeSurface);
    await mouse.removePointer();
    await finishWidget(tester, h);
  });

  testWidgets('设置入口的提示朝下避开顶层窗口控制区', (tester) async {
    final h = await widgetHarness(tester);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app),
      ),
    );
    await tester.pumpAndSettle();
    final tooltip = find
        .ancestor(
          of: find.byKey(const ValueKey('settings-button')),
          matching: find.byType(Tooltip),
        )
        .first;
    expect(tester.widget<Tooltip>(tooltip).style?.preferBelow, isTrue);
    await finishWidget(tester, h);
  });
}
