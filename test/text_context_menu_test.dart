import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/book_details_dialog.dart';
import 'package:no_white_writer/ui/settings/custom_theme_dialog.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

Future<AppHarness> _openWriting(WidgetTester tester) async {
  final h = await widgetHarness(tester);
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
  testWidgets('菜单键盘导航不应移动正文选区', (tester) async {
    final h = await _openWriting(tester);
    final state = tester.state<EditableTextState>(_bodyEditable());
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

  for (final action in ['copy', 'cut', 'paste', 'selectAll']) {
    testWidgets('统一文本菜单保留原编辑动作 $action', (tester) async {
      String clipboard = action == 'copy' ? '' : '粘贴文本';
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
      final h = await _openWriting(tester);
      final original = h.app.editor.text.text;
      final state = tester.state<EditableTextState>(_bodyEditable());
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('text-action-$action')));
      await tester.pumpAndSettle();
      switch (action) {
        case 'copy':
          expect(clipboard, '窗外雨停了，');
          expect(h.app.editor.text.text, original);
          expect(find.byKey(const ValueKey('text-context-menu')), findsNothing);
        case 'cut':
          expect(clipboard, original.substring(0, 6));
          expect(h.app.editor.text.text, original.substring(6));
        case 'paste':
          expect(h.app.editor.text.text, '粘贴文本${original.substring(6)}');
        case 'selectAll':
          expect(h.app.editor.text.text, original);
          expect(
            h.app.editor.text.selection,
            TextSelection(baseOffset: 0, extentOffset: original.length),
          );
      }
      await finishWidget(tester, h);
    });
  }

  for (final form in <String>['book', 'theme']) {
    testWidgets('表单输入选区与文本菜单使用一致样式 $form', (tester) async {
      final h = await widgetHarness(tester);
      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: form == 'book'
              ? BookDetailsDialog<void>(onSave: (_, _) async {})
              : const CustomThemeDialog(),
        ),
      );
      await tester.pumpAndSettle();
      final box = find.byType(TextBox).first;
      await tester.enterText(box, '选中这段文字');
      final controller = tester.widget<TextBox>(box).controller!;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.pump();
      final editable = find.descendant(
        of: box,
        matching: find.byType(EditableText),
      );
      final field = tester.widget<EditableText>(editable);
      final first = field.style.color!.computeLuminance();
      final second = field.selectionColor!.computeLuminance();
      final contrast = first >= second
          ? (first + 0.05) / (second + 0.05)
          : (second + 0.05) / (first + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      expect(tester.state<EditableTextState>(editable).showToolbar(), isTrue);
      // Fluent inputs may animate their insertion cursor; check the menu itself
      // after a bounded frame rather than waiting for that cursor to settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('text-context-menu')), findsOneWidget);
      expect(find.byKey(const ValueKey('text-action-copy')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('text-context-menu')), findsNothing);
      expect(controller.text, '选中这段文字');
      await finishWidget(tester, h);
    });
  }
}
