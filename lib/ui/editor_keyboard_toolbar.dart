import 'package:fluent_ui/fluent_ui.dart';

import '../core/i18n/i18n.dart';
import '../core/text/composing.dart';
import '../core/text/word_count.dart';
import 'theme/app_font.dart';
import 'theme/tokens.dart';

class _QuickPunctuation {
  const _QuickPunctuation({
    required this.key,
    required this.label,
    required this.text,
    required this.width,
    this.cursorOffsetFromEnd = 0,
  });

  final ValueKey<String> key;
  final String label;
  final String text;
  final double width;
  final int cursorOffsetFromEnd;
}

const List<_QuickPunctuation> _kQuickPunctuations = <_QuickPunctuation>[
  _QuickPunctuation(
    key: ValueKey<String>('toolbar-insert-quotes'),
    label: '“”',
    text: '“”',
    width: 36,
    cursorOffsetFromEnd: 1,
  ),
  _QuickPunctuation(
    key: ValueKey<String>('toolbar-insert-ellipsis'),
    label: '……',
    text: '……',
    width: 36,
  ),
  _QuickPunctuation(
    key: ValueKey<String>('toolbar-insert-dash'),
    label: '——',
    text: '——',
    width: 36,
  ),
  _QuickPunctuation(
    key: ValueKey<String>('toolbar-insert-comma'),
    label: '，',
    text: '，',
    width: 34,
  ),
  _QuickPunctuation(
    key: ValueKey<String>('toolbar-insert-period'),
    label: '。',
    text: '。',
    width: 34,
  ),
];

/// 移动端软键盘上方的单行写作快捷条：提供高频中文标点、撤销/重做、状态字数与收起键盘。
///
/// 整条置于 [TextFieldTapRegion] 与不可聚焦作用域内，点击任何按钮都不会抢占正文焦点或收起软键盘。
class EditorKeyboardToolbar extends StatelessWidget {
  const EditorKeyboardToolbar({
    super.key = const ValueKey<String>('editor-keyboard-toolbar'),
    required this.controller,
    required this.undoController,
    required this.disabled,
    required this.composing,
    required this.wordCount,
    required this.statusDotColor,
    this.statusSemanticsLabel,
    required this.onDismissKeyboard,
  });

  static const double height = 44.0;

  final TextEditingController controller;
  final UndoHistoryController undoController;
  final bool disabled;
  final bool composing;
  final int wordCount;
  final Color statusDotColor;
  final String? statusSemanticsLabel;
  final VoidCallback onDismissKeyboard;

  /// 在当前选区插入标点片段并按 [cursorOffsetFromEnd] 回退光标；组词期间不做任何修改。
  static bool insertSnippet(
    TextEditingController controller,
    String text, {
    int cursorOffsetFromEnd = 0,
  }) {
    final TextEditingValue current = controller.value;
    if (isComposingValue(current)) return false;
    final int start = current.selection.isValid
        ? current.selection.start.clamp(0, current.text.length)
        : current.text.length;
    final int end = current.selection.isValid
        ? current.selection.end.clamp(start, current.text.length)
        : current.text.length;
    final String nextText = current.text.replaceRange(start, end, text);
    final int cursor = (start + text.length - cursorOffsetFromEnd).clamp(
      0,
      nextText.length,
    );
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: cursor),
      composing: TextRange.empty,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final bool canEdit = !disabled && !composing;
    final Color hover = hoverSurfaceColor(context);
    final ButtonStyle buttonStyle = ButtonStyle(
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.zero,
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed)) {
          return hover;
        }
        return hover.withValues(alpha: 0);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return hintTextColor(context);
        }
        return bodyTextColor(context);
      }),
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: TextFieldTapRegion(
        child: ExcludeFocus(
          child: FocusScope(
            canRequestFocus: false,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: troughSurfaceColor(context),
                border: Border(top: BorderSide(color: hairlineColor(context))),
              ),
              child: SafeArea(
                top: false,
                bottom: false,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (final _QuickPunctuation item
                                in _kQuickPunctuations)
                              SizedBox(
                                width: item.width,
                                height: 36,
                                child: IconButton(
                                  key: item.key,
                                  focusable: false,
                                  style: buttonStyle,
                                  onPressed: canEdit
                                      ? () => insertSnippet(
                                          controller,
                                          item.text,
                                          cursorOffsetFromEnd:
                                              item.cursorOffsetFromEnd,
                                        )
                                      : null,
                                  icon: Text(
                                    item.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: kLiteraryTextStyle.copyWith(
                                      fontSize: 15,
                                      height: 1.1,
                                      color: canEdit
                                          ? bodyTextColor(context)
                                          : hintTextColor(context),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      key: const ValueKey<String>('toolbar-divider'),
                      width: 1,
                      height: 20,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      color: hairlineColor(context),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ValueListenableBuilder<UndoHistoryValue>(
                          valueListenable: undoController,
                          builder:
                              (
                                BuildContext context,
                                UndoHistoryValue undoState,
                                Widget? child,
                              ) {
                                final bool canUndo =
                                    canEdit && undoState.canUndo;
                                final bool canRedo =
                                    canEdit && undoState.canRedo;
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Tooltip(
                                      message: t(
                                        context,
                                        'mobile.toolbar.undo',
                                      ),
                                      triggerMode: TooltipTriggerMode.manual,
                                      child: SizedBox(
                                        width: 34,
                                        height: 36,
                                        child: IconButton(
                                          key: const ValueKey<String>(
                                            'toolbar-undo',
                                          ),
                                          focusable: false,
                                          style: buttonStyle,
                                          icon: const Icon(
                                            FluentIcons.undo,
                                            size: 15,
                                          ),
                                          onPressed: canUndo
                                              ? undoController.undo
                                              : null,
                                        ),
                                      ),
                                    ),
                                    Tooltip(
                                      message: t(
                                        context,
                                        'mobile.toolbar.redo',
                                      ),
                                      triggerMode: TooltipTriggerMode.manual,
                                      child: SizedBox(
                                        width: 34,
                                        height: 36,
                                        child: IconButton(
                                          key: const ValueKey<String>(
                                            'toolbar-redo',
                                          ),
                                          focusable: false,
                                          style: buttonStyle,
                                          icon: const Icon(
                                            FluentIcons.redo,
                                            size: 15,
                                          ),
                                          onPressed: canRedo
                                              ? undoController.redo
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                        ),
                        Semantics(
                          label:
                              statusSemanticsLabel ??
                              formatWordCount(wordCount),
                          excludeSemantics: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: statusDotColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  formatWordCount(wordCount),
                                  key: const ValueKey<String>(
                                    'toolbar-word-count',
                                  ),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: kSystemUiTextStyle.copyWith(
                                    fontSize: 11,
                                    color: mutedTextColor(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Tooltip(
                          message: t(context, 'mobile.toolbar.hideKeyboard'),
                          triggerMode: TooltipTriggerMode.manual,
                          child: SizedBox(
                            width: 34,
                            height: 36,
                            child: IconButton(
                              key: const ValueKey<String>(
                                'toolbar-hide-keyboard',
                              ),
                              focusable: false,
                              style: buttonStyle,
                              icon: const Icon(
                                FluentIcons.chevron_down,
                                size: 15,
                              ),
                              onPressed: onDismissKeyboard,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
