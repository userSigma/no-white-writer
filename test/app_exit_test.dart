import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/state/export_controller.dart';
import 'package:no_white_writer/ui/window_title_bar.dart';

import 'support/fake_platform.dart';
import 'support/widget_harness.dart';

class _FailIndexWriter extends AtomicFileWriter {
  bool fail = false;
  @override
  Future<void> writeAtomically(File target, String content) async {
    if (fail && target.path.endsWith('book.json')) {
      throw const FileSystemException('emergency exit index fault');
    }
    return super.writeAtomically(target, content);
  }
}

void main() {
  final close = find.byKey(const ValueKey('window-close'));

  testWidgets('保存失败退出仍保留独立的内存正文导出逃生', (tester) async {
    final writer = _FailIndexWriter();
    final h = await widgetHarness(tester, writer: writer);
    await tester.runAsync(() async {
      final summary = await h.app.library.createBook('逃生测试');
      final book = await h.app.library.openBook(summary);
      await h.app.editor.open(
        inBook: book,
        inVolume: book.volumes.first,
        inChapter: book.allChapters.first,
      );
    });
    h.app.settings.settings.exportDirectory = '${h.root.path}/exports';
    h.app.editor.text.text = '逃生草稿';
    writer.fail = true;
    try {
      await tester.pumpWidget(
        NoWhiteWriterApp(app: h.app, home: const SizedBox()),
      );
      AppExitResponse? response;
      tester.binding.handleRequestAppExit().then((value) => response = value);
      await finishIo(
        tester,
        until: () => find.text('导出到文档后退出').evaluate().isNotEmpty,
      );
      expect(response, isNull);
      await tester.tap(find.text('导出到文档后退出'));
      await finishIo(tester, until: () => response != null);
      expect(response, AppExitResponse.exit);
      final content = await tester.runAsync(() async {
        final file =
            (await Directory('${h.root.path}/exports')
                    .list(recursive: true, followLinks: false)
                    .toList())
                .whereType<File>()
                .single;
        return file.readAsString();
      });
      expect(content, '逃生草稿\n');
    } finally {
      writer.fail = false;
    }
    await finishWidget(tester, h);
  });

  for (final field in ['title', 'body']) {
    testWidgets('原生退出不强制落盘或清理 $field 的输入法候选', (tester) async {
      final h = await widgetHarness(tester);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('退出候选');
        final book = await h.app.library.openBook(summary);
        await h.app.editor.open(
          inBook: book,
          inVolume: book.volumes.first,
          inChapter: book.allChapters.first,
        );
        return book;
      }))!;
      final before = (await tester.runAsync(
        () => h.app.paths.bookFile(book.id).readAsBytes(),
      ))!;
      final bodyFile = h.app.paths.chapterFile(
        book.id,
        book.volumes.first.id,
        book.allChapters.first.id,
      );
      final beforeBody = (await tester.runAsync(() => bodyFile.readAsBytes()))!;
      final input = field == 'title' ? h.app.editor.title : h.app.editor.text;
      input.value = const TextEditingValue(
        text: '候选',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await tester.pumpWidget(
        NoWhiteWriterApp(app: h.app, home: const SizedBox()),
      );
      AppExitResponse? response;
      tester.binding.handleRequestAppExit().then((value) => response = value);
      await finishIo(tester, until: () => response != null);
      expect(response, AppExitResponse.cancel);
      expect(input.value.composing, const TextRange(start: 0, end: 2));
      expect(
        await tester.runAsync(
          () => h.app.paths.bookFile(book.id).readAsBytes(),
        ),
        before,
      );
      expect(await tester.runAsync(() => bodyFile.readAsBytes()), beforeBody);
      input.clearComposing();
      await finishWidget(tester, h);
    });

    testWidgets('生命周期隐藏和暂停不强制保存 $field 的组词候选', (tester) async {
      final h = await widgetHarness(tester);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('失焦候选');
        final book = await h.app.library.openBook(summary);
        await h.app.editor.open(
          inBook: book,
          inVolume: book.volumes.first,
          inChapter: book.allChapters.first,
        );
        return book;
      }))!;
      final index = h.app.paths.bookFile(book.id);
      final body = h.app.paths.chapterFile(
        book.id,
        book.volumes.first.id,
        book.allChapters.first.id,
      );
      final beforeIndex = index.readAsBytesSync();
      final beforeBody = body.readAsBytesSync();
      final input = field == 'title' ? h.app.editor.title : h.app.editor.text;
      const candidate = TextEditingValue(
        text: ' 组词候选 ',
        selection: TextSelection.collapsed(offset: 5),
        composing: TextRange(start: 1, end: 5),
      );
      input.value = candidate;
      await tester.pumpWidget(
        NoWhiteWriterApp(app: h.app, home: const SizedBox()),
      );
      try {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await finishIo(tester);
        expect(input.value, candidate);
        expect(index.readAsBytesSync(), beforeIndex);
        expect(body.readAsBytesSync(), beforeBody);
        expect(h.app.editor.isDirty, isTrue);
      } finally {
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        input.clearComposing();
      }
      await finishWidget(tester, h);
    });
  }

  testWidgets('原生退出请求不能截断在途导出', (tester) async {
    final entered = Completer<void>();
    final release = Completer<void>();
    final h = await widgetHarness(
      tester,
      exportReadBytes: (file) async {
        if (file.path.endsWith('.txt')) {
          if (!entered.isCompleted) entered.complete();
          await release.future;
        }
        return file.readAsBytes();
      },
    );
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('退出测试');
      final book = await h.app.library.openBook(summary);
      await h.app.editor.open(
        inBook: book,
        inVolume: book.volumes.first,
        inChapter: book.allChapters.first,
      );
      return book;
    }))!;
    await tester.pumpWidget(
      NoWhiteWriterApp(app: h.app, home: const SizedBox()),
    );
    Object? output;
    var done = false;
    h.app.exporter
        .export(ExportTarget.book(book.id))
        .then<void>(
          (file) {
            output = file;
            done = true;
          },
          onError: (Object error) {
            output = error;
            done = true;
          },
        );
    try {
      await finishIo(tester, until: () => entered.isCompleted);
      expect(entered.isCompleted, isTrue);
      AppExitResponse? response;
      tester.binding.handleRequestAppExit().then((value) => response = value);
      await finishIo(tester, until: () => response != null);
      expect(response, AppExitResponse.cancel);
      expect(h.app.exporter.busy, isTrue);
      expect(find.text('正在导出，请完成后再关闭。'), findsOneWidget);
      expect(done, isFalse);
    } finally {
      release.complete();
      await finishIo(tester, until: () => done);
    }
    expect(output, isA<File>());
    await finishWidget(tester, h);
  });

  testWidgets('自绘关闭经过界面草稿门禁，提交后保存再退出', (tester) async {
    final h = await widgetHarness(tester);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('关闭草稿');
      final book = await h.app.library.openBook(summary);
      await h.app.editor.open(
        inBook: book,
        inVolume: book.volumes.first,
        inChapter: book.allChapters.first,
      );
      return book;
    }))!;
    var allow = false;
    var called = 0;
    final guard = h.app.uiGuards.register(() async {
      called++;
      return allow;
    });
    final platform = h.app.platform as FakePlatformServices;
    AppExitResponse? response;
    platform.onRequestClose = () async {
      response = await tester.binding.handleRequestAppExit();
    };
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: WindowTitleBar(platform: h.app.platform),
      ),
    );
    await tester.pump();
    await tester.tap(close);
    await finishIo(tester, until: () => response != null);
    expect(called, 1);
    expect(response, AppExitResponse.cancel);
    allow = true;
    response = null;
    h.app.editor.text.text = '关闭前必须保存的正文';
    await tester.tap(close);
    await finishIo(tester, until: () => response != null);
    expect(response, AppExitResponse.exit);
    expect(
      h.app.paths
          .chapterFile(
            book.id,
            book.volumes.first.id,
            book.allChapters.first.id,
          )
          .readAsStringSync(),
      '关闭前必须保存的正文',
    );
    expect(platform.quitCalled, isFalse);
    h.app.uiGuards.remove(guard);
    await finishWidget(tester, h);
  });

  testWidgets('保存失败时重复关闭只保留一个决策框，取消后可重试', (tester) async {
    final writer = _FailIndexWriter();
    final h = await widgetHarness(tester, writer: writer);
    await tester.runAsync(() async {
      final summary = await h.app.library.createBook('重复关闭');
      final book = await h.app.library.openBook(summary);
      await h.app.editor.open(
        inBook: book,
        inVolume: book.volumes.first,
        inChapter: book.allChapters.first,
      );
    });
    final platform = h.app.platform as FakePlatformServices;
    final responses = <AppExitResponse>[];
    platform.onRequestClose = () async {
      responses.add(await tester.binding.handleRequestAppExit());
    };
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: WindowTitleBar(platform: h.app.platform),
      ),
    );
    h.app.editor.text.text = '不能丢失的草稿';
    writer.fail = true;
    try {
      await tester.tap(close);
      await finishIo(
        tester,
        until: () => find.text('取消退出').evaluate().isNotEmpty,
      );
      expect(
        find.byKey(const ValueKey('window-close')).hitTestable(),
        findsNothing,
      );
      unawaited(platform.requestWindowClose());
      await finishIo(tester);
      expect(find.text('这一章还没保存成功'), findsOneWidget);
      await tester.tap(find.text('取消退出'));
      await finishIo(tester, until: () => responses.length == 2);
      expect(
        find.byKey(const ValueKey('window-close')).hitTestable(),
        findsOneWidget,
      );
      expect(responses, everyElement(AppExitResponse.cancel));
      expect(h.app.editor.text.text, '不能丢失的草稿');
      writer.fail = false;
      await tester.tap(close);
      await finishIo(tester, until: () => responses.length == 3);
      expect(responses.last, AppExitResponse.exit);
      expect(platform.quitCalled, isFalse);
    } finally {
      writer.fail = false;
    }
    await finishWidget(tester, h);
  });
}
