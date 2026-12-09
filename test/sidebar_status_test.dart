import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/state/editor_controller.dart';
import 'package:no_white_writer/ui/chapter_pane.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

const _status = ValueKey('editor-save-status');
const _label = ValueKey('editor-save-label');
const _words = ValueKey('editor-word-count');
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
  if (width < 1000) {
    await tester.tap(find.byKey(const ValueKey('open-chapter-pane')));
    await tester.pumpAndSettle();
  }
  return h;
}

Color _statusColor(WidgetTester tester) =>
    (tester.widget<Container>(find.byKey(_dot)).decoration! as BoxDecoration)
        .color!;

void _expectFooterStatus(WidgetTester tester) {
  final footer = find.byKey(const ValueKey('sidebar-footer'));
  final status = find.byKey(_status);
  expect(find.descendant(of: footer, matching: status), findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(const ValueKey('window-title-bar')),
      matching: status,
    ),
    findsNothing,
  );
  final footerRect = tester.getRect(footer);
  final statusRect = tester.getRect(status);
  final gear = tester.getRect(find.byKey(const ValueKey('settings-button')));
  expect(statusRect.left, greaterThanOrEqualTo(gear.right + 8));
  expect(statusRect.right, lessThanOrEqualTo(footerRect.right - 6));
  expect(statusRect.top, greaterThanOrEqualTo(footerRect.top));
  expect(statusRect.bottom, lessThanOrEqualTo(footerRect.bottom));
  final label = tester.getRect(find.byKey(_label));
  final words = tester.getRect(find.byKey(_words));
  expect(label.bottom, lessThanOrEqualTo(words.top));
  expect(words.right, closeTo(statusRect.right - 4, .01));
  expect(tester.widget<Text>(find.byKey(_label)).maxLines, 1);
  expect(
    tester.widget<Text>(find.byKey(_label)).overflow,
    TextOverflow.ellipsis,
  );
  expect(tester.takeException(), isNull);
}

void main() {
  for (final width in [1280.0, 900.0]) {
    testWidgets('$width 保存状态和字数仅在侧栏右下两行显示并随侧栏隐藏', (tester) async {
      final h = await _workspace(tester, width: width);
      _expectFooterStatus(tester);
      expect(tester.widget<Text>(find.byKey(_label)).data, '已保存');
      expect(tester.widget<Text>(find.byKey(_words)).data, '0 字');
      final before = tester.getRect(find.byKey(_status));
      await tester.drag(
        find.byKey(const ValueKey('chapter-pane-host')),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(_status)), before);
      await tester.tap(
        find.byKey(
          ValueKey(width < 1000 ? 'close-chapter-pane' : 'toggle-sidebar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_status), findsNothing);
      expect(find.byKey(_words), findsNothing);
      expect(find.byKey(_status, skipOffstage: false), findsOneWidget);
      h.app.editor.text.text = '实时更新';
      await tester.pump();
      await tester.tap(
        find.byKey(
          ValueKey(width < 1000 ? 'open-chapter-pane' : 'toggle-sidebar'),
        ),
      );
      await tester.pumpAndSettle();
      _expectFooterStatus(tester);
      expect(tester.widget<Text>(find.byKey(_words)).data, '4 字');
      await finishWidget(tester, h);
    });
  }

  testWidgets('侧栏保存状态保持实时字数和 dirty saving failed retry 的原状态色', (tester) async {
    final writer = _StatusWriter();
    final h = await _workspace(tester, writer: writer);
    addTearDown(() {
      final gate = writer.holdIndex;
      if (gate != null && !gate.isCompleted) gate.complete();
    });
    _expectFooterStatus(tester);
    expect(_statusColor(tester), const Color(0xFF5C8A57));
    await tester.enterText(find.byKey(const ValueKey('chapter-body')), '甲乙丙');
    await tester.pump();
    expect(h.app.editor.state, SaveState.dirty);
    expect(tester.widget<Text>(find.byKey(_label)).data, '未保存');
    expect(tester.widget<Text>(find.byKey(_words)).data, '3 字');
    expect(_statusColor(tester), const Color(0xFFC08A2E));
    writer.holdIndex = Completer<void>();
    writer.failIndex = true;
    final saving = h.app.editor.flush();
    await finishIo(tester, until: () => writer.entered);
    expect(h.app.editor.state, SaveState.saving);
    expect(tester.widget<Text>(find.byKey(_label)).data, '保存中…');
    expect(
      _statusColor(tester),
      accentSoftColor(tester.element(find.byKey(_status))),
    );
    writer.holdIndex!.complete();
    bool? saved;
    saving.then((value) => saved = value);
    await finishIo(tester, until: () => saved != null);
    expect(saved, isFalse);
    expect(tester.widget<Text>(find.byKey(_label)).data, '保存失败');
    expect(_statusColor(tester), const Color(0xFFC0392B));
    expect(tester.widget<Text>(find.byKey(_words)).data, '3 字');
    _expectFooterStatus(tester);
    writer.holdIndex = null;
    writer.failIndex = false;
    await tester.runAsync(() => h.app.editor.flush());
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(_label)).data, startsWith('已保存 · '));
    expect(_statusColor(tester), const Color(0xFF5C8A57));
    await finishWidget(tester, h);
  });

  testWidgets('目录处理中仍在同一页脚显示并保持字数', (tester) async {
    final writer = _StatusWriter();
    final h = await _workspace(tester, writer: writer);
    addTearDown(() {
      final gate = writer.holdIndex;
      if (gate != null && !gate.isCompleted) gate.complete();
    });
    _expectFooterStatus(tester);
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
    expect(tester.widget<Text>(find.byKey(_label)).data, '正在处理…');
    expect(tester.widget<Text>(find.byKey(_words)).data, '4 字');
    _expectFooterStatus(tester);
    writer.holdIndex!.complete();
    bool? done;
    operation.then((value) => done = value);
    await finishIo(tester, until: () => done != null);
    expect(done, isTrue);
    expect(tester.widget<Text>(find.byKey(_label)).data, startsWith('已保存'));
    await finishWidget(tester, h);
  });

  for (final width in [1280.0]) {
    testWidgets('$width 双倍字号时长状态保留 tooltip 单行省略且不挤占设置', (tester) async {
      final h = await _workspace(tester, width: width, scale: 2);
      _expectFooterStatus(tester);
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
      // 导航尾链创建于 widget 的 fake zone，需边 pump 边等待真实读取。
      editor
          .open(inBook: book, inVolume: volume, inChapter: chapter)
          .then((value) => opened = value);
      await finishIo(tester, until: () => opened != null);
      expect(opened, isFalse);
      expect(editor.state, SaveState.blocked);
      expect(tester.widget<Text>(find.byKey(_label)).data, '等待输入法上屏');
      expect(
        _statusColor(tester),
        mutedTextColor(tester.element(find.byKey(_status))),
      );
      final tooltip = find
          .ancestor(of: find.byKey(_label), matching: find.byType(Tooltip))
          .first;
      expect(tester.widget<Tooltip>(tooltip).message, '等待输入法上屏');
      _expectFooterStatus(tester);
      expect(
        find.byKey(const ValueKey('settings-button')).hitTestable(),
        findsOneWidget,
      );
      await finishWidget(tester, h);
    });
  }
}
