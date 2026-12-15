import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

double contrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

Future<AppHarness> openWriting(WidgetTester tester, String theme) async {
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

Finder bodyEditable() => find.descendant(
  of: find.byKey(const ValueKey('chapter-body')),
  matching: find.byType(EditableText),
);

void main() {
  for (final theme in ['light', 'dark', 'gray']) {
    testWidgets('正文真实选区与文字保持可读 $theme', (tester) async {
      final h = await openWriting(tester, theme);
      final editable = tester.widget<EditableText>(bodyEditable());
      final background = paperOrInk(tester.element(bodyEditable()));
      expect(editable.selectionColor, isNotNull);
      final selectedBackground = Color.alphaBlend(
        editable.selectionColor!,
        background,
      );
      expect(
        contrast(editable.style.color!, selectedBackground),
        greaterThanOrEqualTo(4.5),
        reason: '正文的实际字色和实际选区底色，而非仅检查设计 token',
      );
      await finishWidget(tester, h);
    });

    testWidgets('正文使用不透明且统一的文本菜单 $theme', (tester) async {
      final h = await openWriting(tester, theme);
      final state = tester.state<EditableTextState>(bodyEditable());
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('text-context-menu'));
      expect(menu, findsOneWidget);
      final surfaces = tester
          .widgetList<Container>(
            find.descendant(of: menu, matching: find.byType(Container)),
          )
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .where((decoration) => decoration.boxShadow?.isNotEmpty ?? false);
      expect(surfaces, isNotEmpty);
      expect(surfaces.first.color!.a, 1);
      expect(find.byKey(const ValueKey('text-action-copy')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(h.app.editor.text.text, '窗外雨停了，纸页上的故事还在继续。');
      await finishWidget(tester, h);
    });

    testWidgets('长卷稿纸无硬分割线，占位提示三级色且光标宽1.6 $theme', (tester) async {
      final h = await openWriting(tester, theme);
      final canvasFinder = find.byKey(const ValueKey('writing-canvas-layer'));
      expect(canvasFinder, findsOneWidget);

      final scrollFinder = find.byKey(const ValueKey('manuscript-scroll'));
      expect(scrollFinder, findsOneWidget);
      expect(tester.widget<SingleChildScrollView>(scrollFinder), isNotNull);

      // 标题与正文之间不应再存在 1px 硬分割线。
      final hardDividers = find.descendant(
        of: scrollFinder,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.constraints?.minHeight == 1 &&
              w.constraints?.maxHeight == 1,
        ),
      );
      expect(hardDividers, findsNothing);

      final ctx = tester.element(scrollFinder);
      final expectedCursor = theme == 'gray'
          ? accentColor(ctx)
          : AppColors.faCui;
      final expectedHint = hintTextColor(ctx);

      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('chapter-title')),
      );
      final bodyField = tester.widget<TextField>(
        find.byKey(const ValueKey('chapter-body')),
      );

      expect(titleField.style?.fontFamily, kLiteraryFontFamily);
      expect(titleField.style?.fontSize, 26);
      expect(bodyField.style?.fontFamily, kLiteraryFontFamily);

      expect(
        (titleField.decoration as InputDecoration).hintStyle?.color,
        expectedHint,
      );
      expect(
        (bodyField.decoration as InputDecoration).hintStyle?.color,
        expectedHint,
      );
      expect(expectedHint, isNot(bodyTextColor(ctx)));

      expect(titleField.cursorWidth, 1.6);
      expect(bodyField.cursorWidth, 1.6);
      expect(titleField.cursorColor, expectedCursor);
      expect(bodyField.cursorColor, expectedCursor);
      if (theme != 'gray') {
        expect(bodyField.cursorColor, const Color(0xFF108B96));
      }

      final numberFinder = find.byKey(const ValueKey('chapter-number'));
      expect(numberFinder, findsOneWidget);
      final numberText = tester.widget<Text>(numberFinder);
      expect(numberText.style?.fontFamily, kLiteraryFontFamily);
      expect(numberText.style?.fontSize, 14);
      expect(numberText.style?.color, mutedTextColor(ctx));

      await finishWidget(tester, h);
    });
  }

  testWidgets('长卷稿纸标题随正文连续滚动，底部留白支持点击聚焦正文末尾', (tester) async {
    final h = await openWriting(tester, 'light');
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

    // 先取消焦点并重置光标到开头，再点击底部留白。
    h.app.editor.text.selection = const TextSelection.collapsed(offset: 0);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(
      tester.widget<EditableText>(bodyEditable()).focusNode.hasFocus,
      isFalse,
    );

    await tester.tap(bufferFinder);
    await tester.pumpAndSettle();

    expect(
      tester.widget<EditableText>(bodyEditable()).focusNode.hasFocus,
      isTrue,
    );
    expect(
      h.app.editor.text.selection,
      TextSelection.collapsed(offset: longBody.length),
    );

    await finishWidget(tester, h);
  });

  testWidgets('编辑画布右下角圆角矩形状态块实时更新字数且不受侧栏展开收起影响', (tester) async {
    final h = await openWriting(tester, 'light');
    const compact = ValueKey('editor-compact-status');
    expect(find.byKey(compact), findsOneWidget);
    expect(
      find.byKey(const ValueKey('editor-word-count'), skipOffstage: false),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('editor-save-status'), skipOffstage: false),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(compact), findsOneWidget);
    expect(
      find.byKey(const ValueKey('editor-compact-word-count')),
      findsOneWidget,
    );
    h.app.editor.text.text = '专注写作';
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('editor-compact-word-count')))
          .data,
      '4 字',
    );
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(compact), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('菜单键盘导航不应移动正文选区', (tester) async {
    final h = await openWriting(tester, 'light');
    final state = tester.state<EditableTextState>(bodyEditable());
    final selection = state.widget.controller.selection;
    expect(state.showToolbar(), isTrue);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(state.widget.controller.selection, selection);
    expect(find.byKey(const ValueKey('text-context-menu')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  for (final action in ['cut', 'paste', 'selectAll']) {
    testWidgets('统一文本菜单保留原编辑动作 $action', (tester) async {
      String clipboard = '粘贴文本';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String;
            return null;
          case 'Clipboard.getData':
            return <String, String>{'text': clipboard};
          case 'Clipboard.hasStrings':
            return <String, bool>{'value': clipboard.isNotEmpty};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final h = await openWriting(tester, 'light');
      final original = h.app.editor.text.text;
      final state = tester.state<EditableTextState>(bodyEditable());
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('text-action-$action')));
      await tester.pumpAndSettle();
      if (action == 'cut') {
        expect(clipboard, original.substring(0, 6));
        expect(h.app.editor.text.text, original.substring(6));
      } else if (action == 'paste') {
        expect(h.app.editor.text.text, '粘贴文本${original.substring(6)}');
      } else {
        expect(h.app.editor.text.text, original);
        expect(
          h.app.editor.text.selection,
          TextSelection(baseOffset: 0, extentOffset: original.length),
        );
      }
      await finishWidget(tester, h);
    });
  }

  testWidgets('文本菜单复用原生复制回调且保持选中内容', (tester) async {
    String clipboard = '';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboard = (call.arguments as Map)['text'] as String;
          return null;
        case 'Clipboard.getData':
          return <String, String>{'text': clipboard};
        case 'Clipboard.hasStrings':
          return <String, bool>{'value': clipboard.isNotEmpty};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final h = await openWriting(tester, 'light');
    final state = tester.state<EditableTextState>(bodyEditable());
    expect(state.showToolbar(), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('text-action-copy')));
    await tester.pumpAndSettle();
    expect(clipboard, '窗外雨停了，');
    expect(h.app.editor.text.text, '窗外雨停了，纸页上的故事还在继续。');
    expect(find.byKey(const ValueKey('text-context-menu')), findsNothing);
    await finishWidget(tester, h);
  });
}
