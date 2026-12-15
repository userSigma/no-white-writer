import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/state/editor_controller.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

const _compactStatus = ValueKey('editor-compact-status');
const _compactWords = ValueKey('editor-compact-word-count');
const _dot = ValueKey('editor-save-dot');

class _StatusWriter extends AtomicFileWriter {
  bool failIndex = false;
  Completer<void>? holdIndex;
  bool entered = false;

  @override
  Future<void> writeAtomically(File target, String content) async {
    if (target.path.endsWith('book.json')) {
      if (holdIndex case final gate?) {
        entered = true;
        await gate.future;
      }
      if (failIndex) {
        throw const FileSystemException('status test index failure');
      }
    }
    await super.writeAtomically(target, content);
  }
}

Future<AppHarness> _workspace(
  WidgetTester tester, {
  double width = 1280,
  double scale = 1,
  AtomicFileWriter writer = const AtomicFileWriter(),
}) async {
  final h = await widgetHarness(tester, width: width, writer: writer);
  final book = (await tester.runAsync(() async {
    final summary = await h.app.library.createBook('页脚状态');
    return h.app.library.openBook(summary);
  }))!;
  await tester.pumpWidget(
    FluentApp(
      theme: buildFluentTheme(AppThemeData.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: editorPage(app: h.app, book: book),
    ),
  );
  await finishIo(tester, until: () => editorReady(tester));
  return h;
}

Color _statusColor(WidgetTester tester) =>
    (tester.widget<Container>(find.byKey(_dot)).decoration! as BoxDecoration)
        .color!;

String _statusDescription(WidgetTester tester) =>
    tester.widget<Tooltip>(find.byKey(_compactStatus)).message ?? '';

void _expectCompactBadge(WidgetTester tester) {
  expect(
    find.byKey(const ValueKey('editor-save-status'), skipOffstage: false),
    findsNothing,
  );
  expect(
    find.byKey(const ValueKey('editor-word-count'), skipOffstage: false),
    findsNothing,
  );
  final compact = find.byKey(_compactStatus);
  expect(compact, findsOneWidget);
  final badge = tester.widget<Container>(
    find.descendant(of: compact, matching: find.byType(Container)).first,
  );
  final decor = badge.decoration! as BoxDecoration;
  expect(decor.borderRadius, BorderRadius.circular(6));
  expect(tester.takeException(), isNull);
}

void main() {
  for (final width in [1280.0, 900.0]) {
    testWidgets('$width 侧栏右下不再显示保存状态与字数，右下角圆角矩形状态块随展开/收起常驻显示', (tester) async {
      final h = await _workspace(tester, width: width);
      _expectCompactBadge(tester);
      expect(_statusDescription(tester), '已保存 · 0 字');
      expect(tester.widget<Text>(find.byKey(_compactWords)).data, '0 字');

      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      _expectCompactBadge(tester);

      h.app.editor.text.text = '实时更新';
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(_compactWords)).data, '4 字');

      if (width < 1200) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      }
      await tester.pumpAndSettle();
      _expectCompactBadge(tester);
      expect(tester.widget<Text>(find.byKey(_compactWords)).data, '4 字');
      await finishWidget(tester, h);
    });
  }

  testWidgets('右下角圆角矩形状态块保持实时字数和 dirty saving failed 的原状态色', (tester) async {
    final writer = _StatusWriter();
    final h = await _workspace(tester, writer: writer);
    addTearDown(() {
      final gate = writer.holdIndex;
      if (gate != null && !gate.isCompleted) gate.complete();
    });
    _expectCompactBadge(tester);
    expect(_statusColor(tester), AppColors.saveClean);
    await tester.enterText(find.byKey(const ValueKey('chapter-body')), '甲乙丙');
    await tester.pump();
    expect(h.app.editor.state, SaveState.dirty);
    expect(_statusDescription(tester), '未保存 · 3 字');
    expect(tester.widget<Text>(find.byKey(_compactWords)).data, '3 字');
    expect(_statusColor(tester), AppColors.saveDirty);
    writer.holdIndex = Completer<void>();
    writer.failIndex = true;
    final saving = h.app.editor.flush();
    await finishIo(tester, until: () => writer.entered);
    expect(h.app.editor.state, SaveState.saving);
    expect(_statusDescription(tester), '保存中… · 3 字');
    expect(
      _statusColor(tester),
      accentSoftColor(tester.element(find.byKey(_compactStatus))),
    );
    writer.holdIndex!.complete();
    bool? saved;
    saving.then((value) => saved = value);
    await finishIo(tester, until: () => saved != null);
    expect(saved, isFalse);
    expect(_statusDescription(tester), '保存失败 · 3 字');
    expect(_statusColor(tester), AppColors.saveFailed);
    expect(tester.widget<Text>(find.byKey(_compactWords)).data, '3 字');
    writer.holdIndex = null;
    writer.failIndex = false;
    await tester.runAsync(() => h.app.editor.flush());
    await tester.pump();
    expect(_statusDescription(tester), startsWith('已保存 · '));
    expect(_statusColor(tester), AppColors.saveClean);
    await finishWidget(tester, h);
  });

  testWidgets('目录处理中右下角状态块实时显示处理状态并保持字数', (tester) async {
    final writer = _StatusWriter();
    final h = await _workspace(tester, writer: writer);
    addTearDown(() {
      final gate = writer.holdIndex;
      if (gate != null && !gate.isCompleted) gate.complete();
    });
    _expectCompactBadge(tester);
    h.app.editor.text.text = '目录处理';
    await tester.runAsync(() => h.app.editor.flush());
    await tester.pump();
    writer.holdIndex = Completer<void>();
    writer.entered = false;
    final pane = tester.widget<ChapterPane>(
      find.byKey(const ValueKey('chapter-pane-host')),
    );
    final operation = pane.workspace.renameVolume(h.app.editor.volume!, '新卷名');
    await finishIo(tester, until: () => writer.entered);
    expect(_statusDescription(tester), '正在处理… · 4 字');
    expect(tester.widget<Text>(find.byKey(_compactWords)).data, '4 字');
    writer.holdIndex!.complete();
    bool? done;
    operation.then((value) => done = value);
    await finishIo(tester, until: () => done != null);
    expect(done, isTrue);
    expect(_statusDescription(tester), startsWith('已保存'));
    await finishWidget(tester, h);
  });

  for (final width in [1280.0]) {
    testWidgets('$width 双倍字号时保留 blocked 状态提示且不挤占设置', (tester) async {
      final h = await _workspace(tester, width: width, scale: 2);
      _expectCompactBadge(tester);
      final editor = h.app.editor;
      final book = editor.book!;
      final volume = editor.volume!;
      final chapter = editor.chapter!;
      await tester.runAsync(
        () => h.app.chapterStore
            .fileOf(book.id, volume.id, chapter.id)
            .writeAsBytes([0xFF, 0xFE, 0xFA]),
      );
      bool? opened;
      editor
          .open(inBook: book, inVolume: volume, inChapter: chapter)
          .then((value) => opened = value);
      await finishIo(tester, until: () => opened != null);
      expect(opened, isFalse);
      expect(editor.state, SaveState.blocked);
      expect(_statusDescription(tester), startsWith('等待输入法上屏'));
      expect(
        _statusColor(tester),
        mutedTextColor(tester.element(find.byKey(_compactStatus))),
      );
      expect(
        find.byKey(const ValueKey('settings-button')).hitTestable(),
        findsOneWidget,
      );
      await finishWidget(tester, h);
    });
  }
}
