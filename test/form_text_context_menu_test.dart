import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/book_details_dialog.dart';
import 'package:no_white_writer/ui/settings/custom_theme_dialog.dart';

import 'support/widget_harness.dart';

void main() {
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
