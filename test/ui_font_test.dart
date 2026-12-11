import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

/// 取一段文本实际排版用的样式（DefaultTextStyle 合并之后的结果）。
TextStyle renderedStyle(WidgetTester tester, Finder finder) {
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
    finder,
  );
  return paragraph.text.style!;
}

/// 取输入框里 [EditableText] 的最终样式。
TextStyle editableStyle(WidgetTester tester, String key) {
  final Finder finder = find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.byType(EditableText),
  );
  return tester.widget<EditableText>(finder).style;
}

void main() {
  testWidgets('界面文本调用系统默认字体，含回退族', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    final TextStyle title = renderedStyle(tester, find.text('全部作品'));
    expect(title.fontFamily, kSystemUiFontFamily);
    expect(title.fontFamilyFallback, kSystemUiFontFallback);

    final TextStyle stats = renderedStyle(
      tester,
      find.textContaining('共 0 部作品'),
    );
    expect(stats.fontFamily, kSystemUiFontFamily);
    expect(stats.fontFamilyFallback, kSystemUiFontFallback);

    // fluent 控件自带 body 样式：只声明字号，字体族仍应来自界面默认。
    await tester.tap(find.byKey(const ValueKey('shelf-sort')));
    await tester.pumpAndSettle();
    final TextStyle action = renderedStyle(tester, find.text('按书名'));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(action.fontFamily, kSystemUiFontFamily);
    expect(action.fontFamilyFallback, kSystemUiFontFallback);
    await finishWidget(tester, h);
  });

  testWidgets('编辑区章号、大标题与正文均使用内置文楷，不被界面默认字体覆盖', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.runAsync(() => h.app.library.createBook('字体样章'));
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    // 排序下拉把焦点交回书架，回车打开选中作品。
    await tester.tap(find.byKey(const ValueKey('shelf-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按书名'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishIo(tester, until: () => editorReady(tester));

    final TextStyle bodyStyle = editableStyle(tester, 'chapter-body');
    expect(bodyStyle.fontFamily, kLiteraryFontFamily);

    final TextStyle titleStyle = editableStyle(tester, 'chapter-title');
    expect(titleStyle.fontFamily, kLiteraryFontFamily);
    expect(titleStyle.fontSize, 26);

    final Finder numberFinder = find.byKey(const ValueKey('chapter-number'));
    expect(numberFinder, findsOneWidget);
    final TextStyle numberStyle = renderedStyle(tester, numberFinder);
    expect(numberStyle.fontFamily, kLiteraryFontFamily);
    expect(numberStyle.fontSize, 14);
    expect(numberStyle.color, mutedTextColor(tester.element(numberFinder)));

    final book = h.app.editor.book!;
    final chapter = h.app.editor.chapter!;
    final activeBookTabText = renderedStyle(
      tester,
      find.descendant(
        of: find.byKey(ValueKey('tab-book-${book.id}')),
        matching: find.text('字体样章'),
      ),
    );
    expect(activeBookTabText.fontFamily, kSystemUiFontFamily);
    expect(activeBookTabText.fontWeight, FontWeight.w400);

    final volume = book.volumeOfChapter(chapter.id)!;
    final chapterButton = find.byKey(ValueKey('select-chapter-${chapter.id}'));
    if (chapterButton.evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
      await tester.pumpAndSettle();
    }
    expect(chapterButton, findsOneWidget);
    final activeChapterRowText = renderedStyle(
      tester,
      find.descendant(of: chapterButton, matching: find.byType(Text)).first,
    );
    expect(activeChapterRowText.fontFamily, kSystemUiFontFamily);
    expect(activeChapterRowText.fontWeight, FontWeight.normal);
    await finishWidget(tester, h);
  });

  test('buildFluentTheme 为全部 Typography 槽位绑定系统简体字体且不含 w300', () {
    for (final appTheme in <AppThemeData>[
      AppThemeData.light,
      AppThemeData.dark,
    ]) {
      final fluent = buildFluentTheme(appTheme);
      final styles = <TextStyle?>[
        fluent.typography.display,
        fluent.typography.titleLarge,
        fluent.typography.title,
        fluent.typography.subtitle,
        fluent.typography.bodyLarge,
        fluent.typography.bodyStrong,
        fluent.typography.body,
        fluent.typography.caption,
      ];
      for (final style in styles) {
        expect(style, isNotNull);
        expect(style!.fontFamily, kSystemUiFontFamily);
        expect(style.fontFamilyFallback, kSystemUiFontFallback);
      }
      expect(fluent.typography.caption!.fontWeight, FontWeight.normal);
    }
  });

  testWidgets('设置分类与主题色卡在嵌套 FluentTheme 下仍使用系统简体字体且选中不加粗', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    final homeTabText = renderedStyle(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('tab-home')),
        matching: find.text('书架'),
      ),
    );
    expect(homeTabText.fontFamily, kSystemUiFontFamily);
    expect(homeTabText.fontWeight, FontWeight.w400);

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);

    final theme = appThemeOf(
      tester.element(
        find.byKey(const ValueKey('settings-category-appearance')),
      ),
    );
    for (final entry in <String, String>{
      'appearance': '外观',
      'editor': '编辑器',
      'files': '文件',
      'about': '关于',
    }.entries) {
      final finder = find.descendant(
        of: find.byKey(ValueKey('settings-category-${entry.key}')),
        matching: find.text(entry.value),
      );
      final style = renderedStyle(tester, finder);
      expect(style.fontFamily, kSystemUiFontFamily);
      expect(style.fontFamilyFallback, kSystemUiFontFallback);
      expect(style.fontWeight, FontWeight.normal);
      expect(
        style.color,
        entry.key == 'appearance' ? theme.accentText : theme.bodyText,
      );
    }

    final selectedSwatchStyle = renderedStyle(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('theme-card-system')),
        matching: find.text('跟随系统'),
      ),
    );
    expect(selectedSwatchStyle.fontFamily, kSystemUiFontFamily);
    expect(selectedSwatchStyle.fontFamilyFallback, kSystemUiFontFallback);
    expect(selectedSwatchStyle.fontWeight, FontWeight.normal);
    expect(selectedSwatchStyle.color, theme.accentText);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await finishWidget(tester, h);
  });

  test('器上无衬线与纸上文楷排印边界定义', () {
    expect(kSystemUiFontFamily, 'HarmonyOSSansSC');
    expect(kLiteraryFontFamily, 'LXGWWenKaiGB');
    expect(
      kSystemUiFontFallback,
      containsAllInOrder(<String>[
        'Segoe UI Variable Text',
        'Segoe UI',
        'Microsoft YaHei UI',
      ]),
    );
    expect(kLiteraryTextStyle.fontFamily, 'LXGWWenKaiGB');
    expect(
      kSystemUiTextStyle.merge(kLiteraryTextStyle).fontFamily,
      'LXGWWenKaiGB',
    );
    expect(kSystemUiFontFamily, isNot('LXGWWenKaiGB'));
    expect(kSystemUiFontFallback, isNot(contains('LXGWWenKaiGB')));
  });

  test('显式声明字体族的样式不被界面默认覆盖', () {
    // Text 的合并顺序是「界面默认.merge(自身样式)」，自身样式优先。
    const TextStyle editorBody = TextStyle(fontFamily: 'LXGWWenKaiGB');
    expect(kSystemUiTextStyle.merge(editorBody).fontFamily, 'LXGWWenKaiGB');
    expect(kSystemUiFontFamily, isNot('LXGWWenKaiGB'));
    expect(kSystemUiFontFallback, isNot(contains('LXGWWenKaiGB')));
  });
}
