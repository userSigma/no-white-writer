import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/chapter_display.dart';
import 'package:no_white_writer/core/chapter_numbering.dart';
import 'package:no_white_writer/core/logging/app_logger.dart';
import 'package:no_white_writer/core/models.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

Future<void> _deleteViaContextMenu(
  WidgetTester tester,
  ChapterMeta chapter,
) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(ValueKey('chapter-row-${chapter.id}'))),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await gesture.up();
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除章').last);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, '删除'));
}

void main() {
  testWidgets('开启全局编号时删除当前激活章节与最后一章不会抛章节编号异常', (tester) async {
    AppLogger.instance.clearUncaughtNotice();
    final h = await widgetHarness(tester, width: 1280, height: 820);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('全局编号删章测试');
      final opened = await h.app.library.openBook(summary);
      opened.globalNumbering = const ChapterNumbering(enabled: true);
      await h.app.library.structure.setGlobalNumbering(
        opened,
        opened.globalNumbering,
      );
      await h.app.library.structure.appendChapter(
        opened,
        opened.volumes.first,
        title: '第二章稿',
      );
      return h.app.library.openBook(summary);
    }))!;
    final Volume volume = book.volumes.first;
    final ChapterMeta first = volume.chapters[0];
    final ChapterMeta second = volume.chapters[1];

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    if (find.byKey(ValueKey('chapter-row-${first.id}')).evaluate().isEmpty) {
      await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
      await tester.pumpAndSettle();
    }
    expect(h.app.editor.chapter?.id, first.id);
    expect(find.byKey(const ValueKey('chapter-number')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('chapter-number'))).data,
      '第1章',
    );

    // 删除当前正在编辑的激活章节（仍有后续章节）-> 无 FormatException 且切换到新第1章。
    await _deleteViaContextMenu(tester, first);
    await finishIo(
      tester,
      until: () =>
          book.chapterById(first.id) == null &&
          h.app.editor.chapter?.id == second.id &&
          editorReady(tester),
    );
    expect(tester.takeException(), isNull);
    expect(AppLogger.instance.lastUncaughtError.value, isNull);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('chapter-number'))).data,
      '第1章',
    );

    // 删除全卷最后一章 -> 平滑退回空状态“还没有章节”，无异常。
    await _deleteViaContextMenu(tester, second);
    await finishIo(
      tester,
      until: () =>
          book.allChapters.isEmpty &&
          h.app.editor.chapter == null &&
          find.text('还没有章节').evaluate().isNotEmpty,
    );
    expect(tester.takeException(), isNull);
    expect(AppLogger.instance.lastUncaughtError.value, isNull);
    await finishWidget(tester, h);
  });

  testWidgets('卷内独立编号下索引先移除而编辑器尚未解绑的重绘窗口不会抛出 FormatException', (tester) async {
    AppLogger.instance.clearUncaughtNotice();
    final h = await widgetHarness(tester, width: 1280, height: 820);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('独立编号竞态测试');
      final opened = await h.app.library.openBook(summary);
      final Volume vol = opened.volumes.first;
      await h.app.library.structure.setVolumeNumberingMode(
        opened,
        vol,
        VolumeNumberingMode.independent,
      );
      await h.app.library.structure.setNumbering(
        opened,
        vol,
        const ChapterNumbering(enabled: true),
      );
      return h.app.library.openBook(summary);
    }))!;
    final Volume volume = book.volumes.first;
    final ChapterMeta active = volume.chapters.first;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('chapter-number'))).data,
      '第1章',
    );

    // 模拟 BookMutationTransaction.commit 已提交删除且重绘先于解绑触发的窗口期。
    volume.chapters.removeWhere((c) => c.id == active.id);
    expect(chapterNumberLabel(book, volume, active.id), isNull);
    h.app.settings.setFontSize(h.app.settings.settings.fontSize + 1);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(AppLogger.instance.lastUncaughtError.value, isNull);
    expect(find.byKey(const ValueKey('chapter-number')), findsNothing);
    await finishWidget(tester, h);
  });
}
