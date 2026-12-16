import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

double _contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

Future<AppHarness> _openWriting(WidgetTester tester, String theme) async {
  final h = await widgetHarness(tester);
  if (theme == 'gray') {
    final custom = h.app.settings.addCustomTheme(
      background: 0xFFAAAAAA,
      accent: 0xFF8C3A2B,
      name: '中灰审查',
    )!;
    h.app.settings.setThemeMode('custom:${custom.id}');
  } else {
    h.app.settings.setThemeMode(theme);
  }
  final book = (await tester.runAsync(() async {
    final summary = await h.app.library.createBook('选区回归');
    return h.app.library.openBook(summary);
  }))!;
  await tester.pumpWidget(
    NoWhiteWriterApp(
      app: h.app,
      home: editorPage(app: h.app, book: book),
    ),
  );
  await finishIo(tester, until: () => editorReady(tester));
  h.app.editor.text.text = '窗外雨停了，纸页上的故事还在继续。';
  await tester.tap(find.byKey(const ValueKey('chapter-body')));
  h.app.editor.text.selection = const TextSelection(
    baseOffset: 0,
    extentOffset: 6,
  );
  await tester.pumpAndSettle();
  return h;
}

Finder _bodyEditable() => find.descendant(
  of: find.byKey(const ValueKey('chapter-body')),
  matching: find.byType(EditableText),
);

void main() {
  for (final theme in ['light', 'dark', 'gray']) {
    testWidgets('正文真实选区与文字保持可读 $theme', (tester) async {
      final h = await _openWriting(tester, theme);
      final editable = tester.widget<EditableText>(_bodyEditable());
      final background = paperOrInk(tester.element(_bodyEditable()));
      expect(editable.selectionColor, isNotNull);
      final selectedBackground = Color.alphaBlend(
        editable.selectionColor!,
        background,
      );
      expect(
        _contrast(editable.style.color!, selectedBackground),
        greaterThanOrEqualTo(4.5),
        reason: '正文的实际字色和实际选区底色，而非仅检查设计 token',
      );
      await finishWidget(tester, h);
    });
  }

  testWidgets('长卷稿纸标题随正文连续滚动，底部留白支持点击聚焦正文末尾', (tester) async {
    final h = await _openWriting(tester, 'light');
    final longBody = List<String>.generate(
      45,
      (i) => '第 ${i + 1} 行：窗外细雨微凉，稿纸随指尖流动，标题与正文一气呵成。',
    ).join('\n');
    h.app.editor.text.text = longBody;
    await tester.pumpAndSettle();

    final scrollFinder = find.byKey(const ValueKey('manuscript-scroll'));
    final titleFinder = find.byKey(const ValueKey('chapter-title'));
    final bufferFinder = find.byKey(const ValueKey('manuscript-bottom-buffer'));
    expect(scrollFinder, findsOneWidget);
    expect(bufferFinder, findsOneWidget);

    final viewportHeight = tester.getSize(scrollFinder).height;
    final bufferBox = tester.widget<SizedBox>(
      find.descendant(of: bufferFinder, matching: find.byType(SizedBox)),
    );
    expect(bufferBox.height, greaterThanOrEqualTo(viewportHeight * 0.30));
    expect(
      bufferBox.height,
      closeTo(math.max(180.0, viewportHeight * 0.35), 0.1),
    );

    final scrollController = tester
        .widget<SingleChildScrollView>(scrollFinder)
        .controller!;
    expect(
      scrollController.position.maxScrollExtent,
      greaterThan(viewportHeight * 0.30),
    );

    final titleTopBefore = tester.getTopLeft(titleFinder).dy;
    scrollController.jumpTo(scrollController.position.maxScrollExtent);
    await tester.pumpAndSettle();

    final titleTopAfter = tester.getTopLeft(titleFinder).dy;
    expect(titleTopAfter, lessThan(titleTopBefore));

    h.app.editor.text.selection = const TextSelection.collapsed(offset: 0);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(
      tester.widget<EditableText>(_bodyEditable()).focusNode.hasFocus,
      isFalse,
    );

    await tester.tap(bufferFinder);
    await tester.pumpAndSettle();

    expect(
      tester.widget<EditableText>(_bodyEditable()).focusNode.hasFocus,
      isTrue,
    );
    expect(
      h.app.editor.text.selection,
      TextSelection.collapsed(offset: longBody.length),
    );

    await finishWidget(tester, h);
  });

  testWidgets('标题和正文支持 Ctrl+A 全选', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('键盘验收'),
    ))!;
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: shelfPage(app: h.app),
      ),
    );
    await tester.tap(find.text(summary.title).first);
    await finishIo(tester, until: () => editorReady(tester));
    for (final key in <String>['chapter-title', 'chapter-body']) {
      final field = find.byKey(ValueKey(key));
      await tester.enterText(field, 'Keyboard selection');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(
        tester.widget<TextField>(field).controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 18),
        reason: key,
      );
    }
    await finishWidget(tester, h);
  });
}
