import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/chapter_numbering.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/theme/app_font.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/pointer.dart';
import 'support/widget_harness.dart';

const _frameKey = ValueKey('sidebar-frame');

class _NumberingFaultWriter extends AtomicFileWriter {
  bool fail = false;

  @override
  Future<void> writeAtomically(File target, String content) {
    if (fail) {
      throw const FileSystemException('numbering save fault');
    }
    return super.writeAtomically(target, content);
  }
}

Future<BookIndex> _openBook(WidgetTester tester, AppHarness h) async {
  return (await tester.runAsync(() async {
    final summary = await h.app.library.createBook('视觉布局');
    return h.app.library.openBook(summary);
  }))!;
}

Future<void> _pumpEditor(
  WidgetTester tester,
  AppHarness h,
  BookIndex book, {
  Size size = const Size(1280, 820),
}) async {
  tester.view.physicalSize = size;
  await tester.pump();
  await tester.pumpWidget(
    FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      home: editorPage(app: h.app, book: book),
    ),
  );
  await finishIo(tester, until: () => editorReady(tester));
}

double _paneWidth(WidgetTester tester) =>
    tester.getRect(find.byKey(_frameKey, skipOffstage: false)).right;

Future<void> _waitIo(WidgetTester tester, bool Function() done) async {
  for (int i = 0; i < 500 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue, reason: '等待条件成立');
}

double _menuOpacity(WidgetTester tester, Finder button) {
  final opacity = find.ancestor(
    of: button,
    matching: find.byType(AnimatedOpacity),
  );
  expect(opacity, findsOneWidget, reason: '操作通过稳定挂载的渐显容器呈现');
  return tester.widget<AnimatedOpacity>(opacity).opacity;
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
  testWidgets('宽屏 1280 264px 与窄屏 900 248px 推开式侧栏布局与正文居中', (tester) async {
    // 宽屏 1280：264px 推开式侧栏 + tabBarSurfaceColor + 无阴影。
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      h.app.settings.setSidebarCollapsed(true);
      await _pumpEditor(tester, h, book, size: const Size(1280, 700));
      final title = find.byKey(const ValueKey('chapter-title'));
      final body = find.byKey(const ValueKey('chapter-body'));
      expect(tester.getRect(title).center.dx, closeTo(640, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(640, 0.5));

      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();

      final frame = find.byKey(const ValueKey('chapter-pane-frame'));
      final pane = tester.getRect(frame);
      final bar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(pane.width, 264);
      expect(pane.topLeft, bar.bottomLeft);
      expect(pane.bottom, 700);
      expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
      final decoration =
          tester.widget<Container>(frame).decoration! as BoxDecoration;
      expect(decoration.color, tabBarSurfaceColor(tester.element(frame)));
      expect(
        decoration.boxShadow == null || decoration.boxShadow!.isEmpty,
        isTrue,
      );
      expect(decoration.border, isNull);

      final double openCenter = (264 + (1280 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(openCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(openCenter, 0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      expect(tester.getRect(title).center.dx, closeTo(640, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(640, 0.5));
      await finishWidget(tester, h);
    }

    // 窄屏 900：同样作为左侧圆角外框自然延伸推动画布 (248px)，无遮罩与阴影。
    {
      final h = await widgetHarness(tester);
      final book = await _openBook(tester, h);
      await _pumpEditor(tester, h, book, size: const Size(900, 700));
      final title = find.byKey(const ValueKey('chapter-title'));
      final body = find.byKey(const ValueKey('chapter-body'));
      final pageFrame = find.byKey(const ValueKey('app-page-frame'));
      expect(tester.getRect(pageFrame).left, kPageFrameInset);
      final double collapsedCenter =
          (kPageFrameInset + (900 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(collapsedCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(collapsedCenter, 0.5));
      final toggle = find.byKey(const ValueKey('sidebar-toggle'));
      await tester.tap(toggle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final frame = find.byKey(const ValueKey('chapter-pane-frame'));
      expect(tester.getRect(frame).left, lessThan(0));
      expect(tester.getRect(frame).right, greaterThan(0));
      expect(tester.getRect(pageFrame).left, greaterThan(kPageFrameInset));
      expect(tester.getRect(pageFrame).left, lessThan(248));
      await tester.pumpAndSettle();
      final pane = tester.getRect(frame);
      final bar = tester.getRect(
        find.byKey(const ValueKey('window-title-bar')),
      );
      expect(pane.width, 248);
      expect(pane.topLeft, bar.bottomLeft);
      expect(pane.bottom, 700);
      expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
      final decoration =
          tester.widget<Container>(frame).decoration! as BoxDecoration;
      expect(decoration.color, tabBarSurfaceColor(tester.element(frame)));
      expect(decoration.border, isNull);
      expect(
        decoration.boxShadow == null || decoration.boxShadow!.isEmpty,
        isTrue,
      );
      expect(tester.getRect(pageFrame).left, 248);
      final double openCenter = (248 + (900 - kPageFrameInset)) / 2;
      expect(tester.getRect(title).center.dx, closeTo(openCenter, 0.5));
      expect(tester.getRect(body).center.dx, closeTo(openCenter, 0.5));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(frame, findsNothing);
      expect(tester.getRect(pageFrame).left, kPageFrameInset);
      expect(tester.getRect(body).center.dx, closeTo(collapsedCenter, 0.5));
      await finishWidget(tester, h);
    }
  });

  testWidgets('折叠与展开是真实过渡：中间帧宽度介于两端，可反向，终态精确', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    await _pumpEditor(tester, h, book);

    expect(_paneWidth(tester), 264);
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => h.app.settings.settings.sidebarCollapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double middle = _paneWidth(tester);
    expect(middle, greaterThan(0));
    expect(middle, lessThan(264));

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await _waitIo(tester, () => !h.app.settings.settings.sidebarCollapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final double reversed = _paneWidth(tester);
    expect(reversed, greaterThan(middle));

    await tester.pump(const Duration(milliseconds: 400));
    expect(_paneWidth(tester), 264);
    expect(h.app.settings.settings.sidebarCollapsed, isFalse);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(_paneWidth(tester), 0);
    expect(h.app.settings.settings.sidebarCollapsed, isTrue);
    expect(find.byKey(_frameKey, skipOffstage: false), findsOneWidget);
    await finishWidget(tester, h);
  });

  testWidgets('以已折叠偏好启动时第一帧就在 0，不播放收起动画', (tester) async {
    final h = await widgetHarness(tester);
    final book = await _openBook(tester, h);
    h.app.settings.setSidebarCollapsed(true);
    await tester.runAsync(h.app.settings.flush);
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await tester.pump();
    expect(_paneWidth(tester), 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_paneWidth(tester), 0);
    await finishIo(tester, until: () => editorReady(tester));
    await finishWidget(tester, h);
  });

  testWidgets('三段圆角目录树：固定顶栏含+与菜单、卷去灰块、6px圆角行、仅激活章显示字数、页脚顶线', (tester) async {
    final h = await widgetHarness(tester);
    final BookIndex book = (await tester.runAsync(() async {
      final s = await h.app.library.createBook('三段目录');
      final b = await h.app.library.openBook(s);
      final v = b.volumes.first;
      await h.app.library.structure.appendChapter(b, v, title: '第二章标题');
      await h.app.library.setVolumeExpanded(b, v.id, true);
      return b;
    }))!;
    final v = book.volumes.first;
    final activeChapter = v.chapters.first;
    final inactiveChapter = v.chapters.last;

    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    final host = find.byKey(const ValueKey('chapter-pane-host'));
    final listView = find.descendant(of: host, matching: find.byType(ListView));
    expect(listView, findsOneWidget);

    final addVolume = find.byKey(const ValueKey('add-volume'));
    expect(addVolume, findsOneWidget);
    expect(tester.widget(addVolume), isA<IconButton>());
    expect(
      find.descendant(of: listView, matching: addVolume),
      findsNothing,
      reason: 'add-volume 应固定在顶栏，不在滚动列表内',
    );
    expect(
      find.descendant(of: addVolume, matching: find.byIcon(FluentIcons.add)),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('book-menu-button')), findsOneWidget);
    final headerContainer = tester.widget<Container>(
      find
          .ancestor(
            of: addVolume,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).border is Border,
            ),
          )
          .first,
    );
    final headerBorder =
        (headerContainer.decoration! as BoxDecoration).border! as Border;
    expect(headerBorder.bottom.width, 1);
    expect(headerBorder.bottom.color, hairlineColor(tester.element(host)));

    final volumeToggle = find.byKey(ValueKey('toggle-volume-${v.id}'));
    final volumeColoredBoxes = tester.widgetList<ColoredBox>(
      find.descendant(
        of: find.byKey(ValueKey('volume-${v.id}')),
        matching: find.byType(ColoredBox),
      ),
    );
    for (final box in volumeColoredBoxes) {
      expect(
        box.color,
        isNot(
          FluentTheme.of(tester.element(host))
              .resources
              .subtleFillColorSecondary,
        ),
      );
    }
    expect(
      find.ancestor(
        of: volumeToggle,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius ==
                  BorderRadius.circular(6),
        ),
      ),
      findsWidgets,
    );

    final activeRow = tester.widget<Container>(
      find.byKey(ValueKey('chapter-row-${activeChapter.id}')),
    );
    final activeDeco = activeRow.decoration! as BoxDecoration;
    expect(activeDeco.borderRadius, BorderRadius.circular(6));
    expect(activeDeco.color, activeSurfaceColor(tester.element(host)));

    final inactiveRow = tester.widget<Container>(
      find.byKey(ValueKey('chapter-row-${inactiveChapter.id}')),
    );
    final inactiveDeco = inactiveRow.decoration! as BoxDecoration;
    expect(inactiveDeco.borderRadius, BorderRadius.circular(6));
    expect(inactiveDeco.color, isNull);

    final activeBtn = tester.widget<Button>(
      find.byKey(ValueKey('select-chapter-${activeChapter.id}')),
    );
    expect(
      activeBtn.style?.padding?.resolve({}),
      const EdgeInsets.fromLTRB(22, 0, 8, 0),
    );

    final activeTexts = find.descendant(
      of: find.byKey(ValueKey('select-chapter-${activeChapter.id}')),
      matching: find.byType(Text),
    );
    expect(activeTexts, findsNWidgets(2));
    expect(tester.widget<Text>(activeTexts.at(1)).data, '0 字');

    final inactiveSelect = find.byKey(
      ValueKey('select-chapter-${inactiveChapter.id}'),
    );
    final inactiveTexts = find.descendant(
      of: inactiveSelect,
      matching: find.byType(Text),
    );
    expect(inactiveTexts, findsOneWidget);
    final inactiveTooltip = tester.widget<Tooltip>(
      find
          .ancestor(of: inactiveTexts.first, matching: find.byType(Tooltip))
          .first,
    );
    expect(inactiveTooltip.message, contains('0 字'));

    final footer = tester.widget<Container>(
      find.byKey(const ValueKey('sidebar-footer')),
    );
    final footerBorder =
        (footer.decoration! as BoxDecoration).border! as Border;
    expect(footerBorder.top.width, 1);
    expect(footerBorder.top.color, hairlineColor(tester.element(host)));

    await finishWidget(tester, h);
  });

  testWidgets('catalog rows are compact and add-chapter shares volume header', (
    tester,
  ) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('目录');
      return h.app.library.openBook(summary);
    }))!;
    await tester.pumpWidget(
      FluentApp(
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    final v = book.volumes.first;
    final c = v.chapters.first;
    if (find.byKey(ValueKey('chapter-row-${c.id}')).evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey('toggle-volume-${v.id}')));
      await tester.pumpAndSettle();
    }
    final row = find.byKey(ValueKey('chapter-row-${c.id}'));
    expect(tester.getSize(row).height, inInclusiveRange(32, 36));
    final add = find.byKey(ValueKey('add-chapter-${v.id}'));
    final toggle = find.byKey(ValueKey('toggle-volume-${v.id}'));
    expect(
      (tester.getCenter(add).dy - tester.getCenter(toggle).dy).abs(),
      lessThan(2),
    );
    expect(find.byKey(const ValueKey('add-volume')), findsOneWidget);
    final chapterTexts = find.descendant(
      of: find.byKey(ValueKey('select-chapter-${c.id}')),
      matching: find.byType(Text),
    );
    final chapterTitle = chapterTexts.at(0);
    final count = chapterTexts.at(1);
    double glyphLeft(Finder target) {
      final text = tester.widget<Text>(target).data!;
      final paragraph = tester.renderObject<RenderParagraph>(target);
      final firstGlyph = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length),
          )
          .first;
      return paragraph
          .localToGlobal(Offset(firstGlyph.left, firstGlyph.top))
          .dx;
    }

    expect(
      glyphLeft(chapterTitle) - tester.getRect(row).left,
      inInclusiveRange(22, 26),
      reason: '测量真实字形，确认 22px 左侧缩进',
    );
    expect(
      (tester.getCenter(chapterTitle).dy - tester.getCenter(count).dy).abs(),
      lessThan(2),
    );
    expect(
      tester.getRect(chapterTitle).right,
      lessThan(tester.getRect(count).left),
    );
    expect(tester.widget<Text>(chapterTitle).maxLines, 1);
    await finishWidget(tester, h);
  });

  testWidgets('卷章菜单28px且按各自行悬停渐显', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('目录菜单');
      return h.app.library.openBook(summary);
    }))!;
    await tester.pumpWidget(
      FluentApp(
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    final volume = book.volumes.first;
    final chapter = volume.chapters.first;
    if (find.byKey(ValueKey('chapter-row-${chapter.id}')).evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
      await tester.pumpAndSettle();
    }
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(1200, 10));
    for (final (key, target) in [
      ('volume-menu-${volume.id}', 'toggle-volume-${volume.id}'),
      ('chapter-menu-${chapter.id}', 'select-chapter-${chapter.id}'),
    ]) {
      final button = find.byKey(ValueKey(key));
      expect(tester.getSize(button), const Size(28, 28));
      expect(_menuOpacity(tester, button), 0);
      await pointer.moveTo(tester.getCenter(find.byKey(ValueKey(target))));
      await tester.pumpAndSettle();
      expect(_menuOpacity(tester, button), 1);
      await pointer.moveTo(const Offset(1200, 10));
      await tester.pumpAndSettle();
      expect(_menuOpacity(tester, button), 0);
    }
    await pointer.removePointer();
    await finishWidget(tester, h);
  });

  testWidgets('真实空标题占位呈灰色而不写回模型', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('占位');
      final b = await h.app.library.openBook(summary);
      await h.app.library.structure.setGlobalNumbering(
        b,
        const ChapterNumbering(),
      );
      await h.app.library.structure.renameVolume(b, b.volumes.first, '');
      await h.app.library.structure.renameChapter(b, b.allChapters.first, '');
      return b;
    }))!;
    final v = book.volumes.first;
    final c = v.chapters.first;
    await tester.pumpWidget(
      FluentApp(
        theme: buildFluentTheme(AppThemeData.light),
        home: editorPage(app: h.app, book: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    final chapterRow = find.byKey(ValueKey('chapter-row-${c.id}'));
    if (chapterRow.evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey('toggle-volume-${v.id}')));
      await tester.pumpAndSettle();
    }
    final volumeText = find.descendant(
      of: find.byKey(ValueKey('volume-${v.id}')),
      matching: find.text('未命名卷'),
    );
    final chapterText = find.descendant(
      of: chapterRow,
      matching: find.text('未命名章节'),
    );
    expect(volumeText, findsOneWidget);
    expect(chapterText, findsOneWidget);
    expect(
      tester.widget<Text>(volumeText).style!.color,
      mutedTextColor(tester.element(volumeText)),
    );
    expect(
      tester.widget<Text>(chapterText).style!.color,
      mutedTextColor(tester.element(chapterText)),
    );
    expect(v.title, '');
    expect(c.title, '');
    await finishWidget(tester, h);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'NumberingSettingsDialog 实时预览使用 6px 内嵌框且错误提示采用危险色 $brightness',
      (tester) async {
        final writer = _NumberingFaultWriter();
        final h = await widgetHarness(tester, writer: writer);
        final book = (await tester.runAsync(() async {
          final s = await h.app.library.createBook('编号预览');
          final b = await h.app.library.openBook(s);
          await h.app.library.structure.setVolumeNumberingMode(
            b,
            b.volumes.first,
            VolumeNumberingMode.independent,
          );
          return b;
        }))!;
        final volume = book.volumes.first;
        h.app.settings.setThemeMode(
          brightness == Brightness.dark ? 'dark' : 'light',
        );
        await tester.pumpWidget(
          NoWhiteWriterApp(
            app: h.app,
            home: editorPage(app: h.app, book: book),
          ),
        );
        await finishIo(tester, until: () => editorReady(tester));

        await tapWithMouse(
          tester,
          find.byKey(ValueKey('volume-menu-${volume.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('章节编号'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('编辑编号规则…'));
        await finishIo(
          tester,
          until: () => find
              .byKey(const ValueKey('numbering-dialog'))
              .evaluate()
              .isNotEmpty,
        );

        final previewBox = find.byKey(const ValueKey('numbering-preview-box'));
        expect(previewBox, findsOneWidget);
        final boxDeco =
            tester.widget<Container>(previewBox).decoration! as BoxDecoration;
        final ctx = tester.element(previewBox);
        final expectedDanger = dangerColor(ctx);
        expect(boxDeco.color, paperOrInk(ctx));
        expect(boxDeco.borderRadius, BorderRadius.circular(6));
        expect(boxDeco.border, Border.all(color: hairlineColor(ctx)));
        expect(
          find.descendant(of: previewBox, matching: find.byType(Text)),
          findsNWidgets(3),
        );

        await tester.enterText(
          find.byKey(const ValueKey('numbering-step')),
          '0',
        );
        await tester.pump();
        expect(previewBox, findsNothing);
        final validationErr = find.descendant(
          of: find.byKey(const ValueKey('numbering-dialog')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Text &&
                w.style?.color == expectedDanger &&
                w.style?.fontSize == 12,
          ),
        );
        expect(validationErr, findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('numbering-step')),
          '2',
        );
        await tester.pump();
        expect(previewBox, findsOneWidget);
        writer.fail = true;
        await tester.tap(find.byKey(const ValueKey('numbering-save')));
        await finishIo(
          tester,
          until: () =>
              find.textContaining('numbering save fault').evaluate().isNotEmpty,
        );
        final saveErr = find.descendant(
          of: find.byKey(const ValueKey('numbering-dialog')),
          matching: find.textContaining('numbering save fault'),
        );
        expect(saveErr, findsOneWidget);
        expect(tester.widget<Text>(saveErr).style?.color, expectedDanger);
        expect(tester.widget<Text>(saveErr).style?.fontSize, 12);

        writer.fail = false;
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      },
    );
  }

  for (final theme in ['light', 'dark', 'gray']) {
    testWidgets('正文使用不透明且统一的文本菜单 $theme', (tester) async {
      final h = await _openWriting(tester, theme);
      final state = tester.state<EditableTextState>(_bodyEditable());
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
      final h = await _openWriting(tester, theme);
      final canvasFinder = find.byKey(const ValueKey('writing-canvas-layer'));
      expect(canvasFinder, findsOneWidget);

      final scrollFinder = find.byKey(const ValueKey('manuscript-scroll'));
      expect(scrollFinder, findsOneWidget);
      expect(tester.widget<SingleChildScrollView>(scrollFinder), isNotNull);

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

  testWidgets('点击切换激活页签位置零偏移，书架与书籍页签呈圆角矩形胶囊，非激活页签仅悬停显隐关闭按钮', (tester) async {
    final h = await widgetHarness(tester, width: 1280);
    final a = (await tester.runAsync(() => h.app.library.createBook('甲书')))!;
    final b = (await tester.runAsync(() => h.app.library.createBook('乙书')))!;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    // 书架激活时呈顶5底35圆角矩形胶囊、填充画布色、四边发丝线。
    final homeSurfaceFinder = find.byKey(const ValueKey('tab-home-surface'));
    final activeHomeDec =
        tester.widget<Container>(homeSurfaceFinder).decoration!
            as BoxDecoration;
    expect(activeHomeDec.color, paperOrInk(tester.element(homeSurfaceFinder)));
    expect(activeHomeDec.borderRadius, BorderRadius.circular(6));
    expect(
      activeHomeDec.border,
      Border.all(color: hairlineColor(tester.element(homeSurfaceFinder))),
    );
    expect(tester.getRect(homeSurfaceFinder).top, 5);
    expect(tester.getRect(homeSurfaceFinder).bottom, 35);
    expect(find.byKey(const ValueKey('tab-home-active-dot')), findsNothing);
    final homeIconFinder = find.descendant(
      of: homeSurfaceFinder,
      matching: find.byIcon(FluentIcons.library),
    );
    expect(
      tester.widget<Icon>(homeIconFinder).color,
      accentColor(tester.element(homeIconFinder)),
    );

    // 依次打开甲书与乙书，当前激活乙书页签，书架退回透明底槽。
    await tapWithMouse(tester, find.text('甲书').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    final inactiveHomeDec =
        tester.widget<Container>(homeSurfaceFinder).decoration!
            as BoxDecoration;
    expect(inactiveHomeDec.color, Colors.transparent);
    expect(inactiveHomeDec.borderRadius, BorderRadius.circular(6));
    expect(inactiveHomeDec.border, Border.all(color: Colors.transparent));
    expect(
      tester.widget<Icon>(homeIconFinder).color,
      mutedTextColor(tester.element(homeIconFinder)),
    );

    await tapWithMouse(tester, find.byKey(const ValueKey('tab-home')));
    await finishIo(tester, until: () => find.text('乙书').evaluate().isNotEmpty);
    await tapWithMouse(tester, find.text('乙书').first);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == b.id && editorReady(tester),
    );

    final tabAFinder = find.byKey(ValueKey('tab-book-${a.id}'));
    final tabBFinder = find.byKey(ValueKey('tab-book-${b.id}'));
    final surfaceAFinder = find.byKey(ValueKey('tab-book-surface-${a.id}'));
    final surfaceBFinder = find.byKey(ValueKey('tab-book-surface-${b.id}'));
    final closeAFinder = find.byKey(ValueKey('tab-close-${a.id}'));
    final closeBFinder = find.byKey(ValueKey('tab-close-${b.id}'));
    final titleAFinder = find.descendant(
      of: surfaceAFinder,
      matching: find.text('甲书'),
    );
    final titleBFinder = find.descendant(
      of: surfaceBFinder,
      matching: find.text('乙书'),
    );

    expect(find.byKey(ValueKey('tab-book-indicator-${a.id}')), findsNothing);
    expect(find.byKey(ValueKey('tab-book-indicator-${b.id}')), findsNothing);

    final Rect tabAWhenBActive = tester.getRect(tabAFinder);
    final Rect tabBWhenBActive = tester.getRect(tabBFinder);
    final Rect surfaceAWhenBActive = tester.getRect(surfaceAFinder);
    final Rect surfaceBWhenBActive = tester.getRect(surfaceBFinder);
    final double titleALeftWhenBActive = tester.getTopLeft(titleAFinder).dx;
    final double titleBLeftWhenBActive = tester.getTopLeft(titleBFinder).dx;

    expect(surfaceBWhenBActive.top, 5);
    expect(surfaceBWhenBActive.bottom, 35);
    expect(surfaceAWhenBActive.top, 5);
    expect(surfaceAWhenBActive.bottom, 35);
    final dotAFinder = find.byKey(ValueKey('tab-book-active-dot-${a.id}'));
    final dotBFinder = find.byKey(ValueKey('tab-book-active-dot-${b.id}'));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: dotBFinder,
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity,
      1.0,
    );
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: dotAFinder,
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity,
      0.0,
    );
    expect(
      (tester.widget<Container>(dotBFinder).decoration! as BoxDecoration).color,
      accentColor(tester.element(dotBFinder)),
    );
    expect(
      tester.getCenter(dotBFinder).dx,
      greaterThan(surfaceBWhenBActive.left),
    );
    expect(tester.getCenter(dotBFinder).dx, lessThan(titleBLeftWhenBActive));
    final Text titleBWidget = tester.widget<Text>(titleBFinder);
    expect(titleBWidget.style?.height, 1.2);
    expect(
      titleBWidget.style?.leadingDistribution,
      TextLeadingDistribution.even,
    );
    expect(
      titleBWidget.strutStyle?.leadingDistribution,
      TextLeadingDistribution.even,
    );
    expect(titleBWidget.strutStyle?.forceStrutHeight, isTrue);
    expect(
      tester.getCenter(titleBFinder).dy,
      closeTo(surfaceBWhenBActive.center.dy, 0.5),
    );
    expect(
      tester.getCenter(titleBFinder).dy,
      closeTo(tester.getCenter(dotBFinder).dy, 0.5),
    );
    expect(
      tester.getCenter(titleBFinder).dy,
      closeTo(tester.getCenter(closeBFinder).dy, 0.5),
    );

    final activeCloseOpacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(of: closeBFinder, matching: find.byType(AnimatedOpacity))
          .first,
    );
    final activeCloseIgnore = tester.widget<IgnorePointer>(
      find
          .ancestor(of: closeBFinder, matching: find.byType(IgnorePointer))
          .first,
    );
    expect(activeCloseOpacity.opacity, 1.0);
    expect(activeCloseIgnore.ignoring, isFalse);

    final inactiveCloseOpacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(of: closeAFinder, matching: find.byType(AnimatedOpacity))
          .first,
    );
    final inactiveCloseIgnore = tester.widget<IgnorePointer>(
      find
          .ancestor(of: closeAFinder, matching: find.byType(IgnorePointer))
          .first,
    );
    expect(inactiveCloseOpacity.opacity, 0.0);
    expect(inactiveCloseIgnore.ignoring, isTrue);

    final hoverPointer = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await hoverPointer.addPointer(location: Offset.zero);
    await hoverPointer.moveTo(tester.getCenter(surfaceAFinder));
    await tester.pumpAndSettle();

    final Container activeContainer = tester.widget<Container>(surfaceBFinder);
    final Container hoveredInactiveContainer = tester.widget<Container>(
      surfaceAFinder,
    );
    final BoxDecoration activeDec =
        activeContainer.decoration! as BoxDecoration;
    final BoxDecoration inactiveDec =
        hoveredInactiveContainer.decoration! as BoxDecoration;

    expect(activeContainer.clipBehavior, Clip.antiAlias);
    expect(hoveredInactiveContainer.clipBehavior, Clip.antiAlias);
    expect(activeDec.borderRadius, BorderRadius.circular(6));
    expect(inactiveDec.borderRadius, BorderRadius.circular(6));
    expect(
      activeDec.border,
      Border.all(color: hairlineColor(tester.element(surfaceBFinder))),
    );
    expect(inactiveDec.border, Border.all(color: Colors.transparent));
    expect(activeDec.color, paperOrInk(tester.element(surfaceBFinder)));
    expect(
      inactiveDec.color,
      tabHoverSurfaceColor(tester.element(surfaceAFinder)),
    );
    final hoveredCloseOpacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(of: closeAFinder, matching: find.byType(AnimatedOpacity))
          .first,
    );
    final hoveredCloseIgnore = tester.widget<IgnorePointer>(
      find
          .ancestor(of: closeAFinder, matching: find.byType(IgnorePointer))
          .first,
    );
    expect(hoveredCloseOpacity.opacity, 1.0);
    expect(hoveredCloseIgnore.ignoring, isFalse);

    await hoverPointer.moveTo(Offset.zero);
    await hoverPointer.removePointer();
    await tester.pumpAndSettle();
    await tapWithMouse(tester, tabAFinder);
    await finishIo(
      tester,
      until: () => h.app.editor.book?.id == a.id && editorReady(tester),
    );
    expect(tester.getRect(tabAFinder), tabAWhenBActive);
    expect(tester.getRect(tabBFinder), tabBWhenBActive);
    expect(tester.getRect(surfaceAFinder).top, 5);
    expect(tester.getRect(surfaceAFinder).bottom, 35);
    expect(tester.getRect(surfaceBFinder).top, 5);
    expect(tester.getRect(surfaceBFinder).bottom, 35);
    expect(tester.getTopLeft(titleAFinder).dx, titleALeftWhenBActive);
    expect(tester.getTopLeft(titleBFinder).dx, titleBLeftWhenBActive);

    await tapWithMouse(tester, find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(EditorPage).evaluate().isEmpty,
    );
    expect(tester.getRect(tabAFinder), tabAWhenBActive);
    expect(tester.getRect(tabBFinder), tabBWhenBActive);
    expect(tester.getRect(surfaceBFinder).top, 5);
    expect(tester.getRect(surfaceBFinder).bottom, 35);
    expect(tester.getTopLeft(titleAFinder).dx, titleALeftWhenBActive);
    expect(tester.getTopLeft(titleBFinder).dx, titleBLeftWhenBActive);
    final homeSurfaceRect = tester.getRect(homeSurfaceFinder);
    expect(homeSurfaceRect.top, 5);
    expect(homeSurfaceRect.bottom, 35);

    await finishWidget(tester, h);
  });
}
