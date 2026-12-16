import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show TextEditingValue, TextRange;
import 'package:flutter/widgets.dart'
    show BuildContext, MediaQuery, TextEditingController, TextScaler;

import 'composing.dart';
import 'indent_rules.dart';

/// Paragraph whitespace is applied as one controller transaction, with selection
/// offsets mapped by TextEditingValue.replaced. Never rewrite an IME draft.
class IndentingTextEditingController extends TextEditingController {
  IndentingTextEditingController({
    required this.autoIndent,
    required this.blankLineBetween,
  }) : _indent = autoIndent(),
       _blank = blankLineBetween();

  final bool Function() autoIndent;
  final bool Function() blankLineBetween;
  bool _indent;
  bool _blank;
  _IndentCacheKey? _cachedIndentKey;
  double? _cachedIndentSpacing;

  void refreshParagraphStyle() {
    if (_indent != autoIndent() || _blank != blankLineBetween()) {
      value = value;
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final String currentText = text;
    if (!currentText.contains(kIndent)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final TextStyle effectiveStyle = style ?? const TextStyle();
    final TextStyle indentStyle = _resolveIndentStyle(context, effectiveStyle);
    final bool hasComposing =
        withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed;
    final int compStart = hasComposing
        ? value.composing.start.clamp(0, currentText.length)
        : 0;
    final int compEnd = hasComposing
        ? value.composing.end.clamp(compStart, currentText.length)
        : 0;

    final List<InlineSpan> children = <InlineSpan>[];
    int cursor = 0;

    void emitPlain(int start, int end) {
      if (start >= end) return;
      if (!hasComposing || end <= compStart || start >= compEnd) {
        children.add(TextSpan(text: currentText.substring(start, end)));
        return;
      }
      if (start < compStart) {
        children.add(TextSpan(text: currentText.substring(start, compStart)));
      }
      final int uStart = math.max(start, compStart);
      final int uEnd = math.min(end, compEnd);
      if (uStart < uEnd) {
        children.add(
          TextSpan(
            text: currentText.substring(uStart, uEnd),
            style: const TextStyle(decoration: TextDecoration.underline),
          ),
        );
      }
      if (uEnd < end) {
        children.add(TextSpan(text: currentText.substring(uEnd, end)));
      }
    }

    void emitIndent(int start) {
      final int end = start + kIndent.length;
      final bool overlapsComposing =
          hasComposing && end > compStart && start < compEnd;
      // 使用 UAX #14 GL 类 U+00A0 替代 BA 类 U+3000 仅作渲染映射，避免行首缩进后整段被推至下一行。
      children.add(
        TextSpan(
          text: '\u00A0\u00A0',
          style: overlapsComposing
              ? indentStyle.copyWith(decoration: TextDecoration.underline)
              : indentStyle,
        ),
      );
    }

    int lineStart = 0;
    while (lineStart <= currentText.length) {
      if (currentText.startsWith(kIndent, lineStart)) {
        emitPlain(cursor, lineStart);
        emitIndent(lineStart);
        cursor = lineStart + kIndent.length;
      }
      final int nextBreak = currentText.indexOf('\n', lineStart);
      if (nextBreak < 0) break;
      lineStart = nextBreak + 1;
    }
    emitPlain(cursor, currentText.length);

    return TextSpan(style: style, children: children);
  }

  TextStyle _resolveIndentStyle(BuildContext context, TextStyle baseStyle) {
    final TextScaler scaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    final _IndentCacheKey key = _IndentCacheKey(
      fontFamily: baseStyle.fontFamily,
      fontSize: baseStyle.fontSize,
      letterSpacing: baseStyle.letterSpacing,
      fontWeight: baseStyle.fontWeight,
      fontStyle: baseStyle.fontStyle,
      textScaler: scaler,
    );
    if (_cachedIndentKey != key || _cachedIndentSpacing == null) {
      final double ideographicWidth = _measureTextWidth(
        kIndent,
        baseStyle,
        scaler,
      );
      final double nbspWidth = _measureTextWidth(
        '\u00A0\u00A0',
        baseStyle.copyWith(letterSpacing: 0),
        scaler,
      );
      _cachedIndentKey = key;
      _cachedIndentSpacing = math.max(0.0, (ideographicWidth - nbspWidth) / 2);
    }
    return baseStyle.copyWith(letterSpacing: _cachedIndentSpacing);
  }

  static double _measureTextWidth(
    String sample,
    TextStyle style,
    TextScaler scaler,
  ) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: sample, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  set value(TextEditingValue newValue) {
    if (isComposingValue(newValue)) {
      super.value = newValue;
      return;
    }
    final bool indent = autoIndent(), blank = blankLineBetween();
    TextEditingValue formatted = applyEnterIndent(
      super.value,
      newValue,
      autoIndent: indent,
      blankLineBetween: blank,
    );
    // Remove only the conventional formatting when its preference is disabled.
    if (_indent && !indent) {
      formatted = _replaceMatches(
        formatted,
        RegExp(r'^　　', multiLine: true),
        '',
      );
    }
    if (_blank && !blank) {
      formatted = _replaceMatches(formatted, RegExp(r'\n\n(?=[^\n])'), '\n');
    }
    if (indent) {
      formatted = _replaceMatches(
        formatted,
        RegExp(r'^(?!　　)(?=[^\s])', multiLine: true),
        kIndent,
      );
    }
    if (blank) {
      formatted = _replaceMatches(
        formatted,
        RegExp(r'(?<=[^\n])\n(?=[^\n])'),
        '\n\n',
      );
    }
    _indent = indent;
    _blank = blank;
    super.value = formatted;
  }

  TextEditingValue _replaceMatches(
    TextEditingValue input,
    RegExp pattern,
    String replacement,
  ) {
    TextEditingValue result = input;
    for (final match in pattern.allMatches(input.text).toList().reversed) {
      result = result.replaced(
        TextRange(start: match.start, end: match.end),
        replacement,
      );
    }
    return result;
  }
}

class _IndentCacheKey {
  const _IndentCacheKey({
    required this.fontFamily,
    required this.fontSize,
    required this.letterSpacing,
    required this.fontWeight,
    required this.fontStyle,
    required this.textScaler,
  });

  final String? fontFamily;
  final double? fontSize;
  final double? letterSpacing;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final TextScaler textScaler;

  @override
  bool operator ==(Object other) =>
      other is _IndentCacheKey &&
      other.fontFamily == fontFamily &&
      other.fontSize == fontSize &&
      other.letterSpacing == letterSpacing &&
      other.fontWeight == fontWeight &&
      other.fontStyle == fontStyle &&
      other.textScaler == textScaler;

  @override
  int get hashCode => Object.hash(
    fontFamily,
    fontSize,
    letterSpacing,
    fontWeight,
    fontStyle,
    textScaler,
  );
}
