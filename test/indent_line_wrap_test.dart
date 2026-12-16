import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Material, MaterialType, TextField;
import 'package:no_white_writer/core/text/indent_rules.dart';
import 'package:no_white_writer/core/text/indenting_controller.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';

void main() {
  testWidgets('带首行缩进段落在行末填满后平滑换行，不会先把整段文字挤入第二行', (tester) async {
    final controller = IndentingTextEditingController(
      autoIndent: () => true,
      blankLineBetween: () => false,
    );
    addTearDown(controller.dispose);

    const double maxLineWidth = 320;
    final TextStyle style = kLiteraryTextStyle.copyWith(
      fontSize: 18,
      height: 1.8,
      letterSpacing: 0.2,
    );

    late BuildContext captured;
    await tester.pumpWidget(
      FluentApp(
        home: Material(
          type: MaterialType.transparency,
          child: Builder(
            builder: (context) {
              captured = context;
              return Center(
                child: SizedBox(
                  width: maxLineWidth,
                  child: TextField(
                    controller: controller,
                    maxLines: null,
                    style: style,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    bool wrapped = false;
    for (int count = 1; count <= 80; count++) {
      final String body = '$kIndent${'a' * count}';
      controller.value = TextEditingValue(
        text: body,
        selection: TextSelection.collapsed(offset: body.length),
      );
      await tester.pump();

      final TextSpan span = controller.buildTextSpan(
        context: captured,
        style: style,
        withComposing: true,
      );
      expect(span.toPlainText().length, body.length);
      expect(controller.text, body);

      final TextPainter painter = TextPainter(
        text: span,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxLineWidth);
      final lines = painter.computeLineMetrics();
      if (lines.length >= 2) {
        wrapped = true;
        // 若发生“整段被挤入第二行”，第一行将仅剩约 2em（36px）的缩进宽度。
        expect(
          lines.first.width,
          greaterThan(maxLineWidth * 0.75),
          reason: 'count=$count 时第一行应填满后自然换行，不能退回空白缩进行',
        );
      }
      painter.dispose();
    }
    expect(wrapped, isTrue);

    // 组词态下同样保持 1:1 偏移与平滑换行。
    final String composingBody = '$kIndent${'b' * 36}';
    controller.value = TextEditingValue(
      text: composingBody,
      selection: TextSelection.collapsed(offset: composingBody.length),
      composing: TextRange(
        start: composingBody.length - 4,
        end: composingBody.length,
      ),
    );
    await tester.pump();
    final TextSpan composingSpan = controller.buildTextSpan(
      context: captured,
      style: style,
      withComposing: true,
    );
    expect(composingSpan.toPlainText().length, composingBody.length);
    final TextPainter composingPainter = TextPainter(
      text: composingSpan,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxLineWidth);
    final composingLines = composingPainter.computeLineMetrics();
    expect(composingLines.length, greaterThanOrEqualTo(2));
    expect(composingLines.first.width, greaterThan(maxLineWidth * 0.75));
    composingPainter.dispose();
  });
}
