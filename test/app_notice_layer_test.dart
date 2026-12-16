import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/logging/app_logger.dart';
import 'package:no_white_writer/core/storage/atomic_file_writer.dart';
import 'package:no_white_writer/ui/app_notice.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/shelf_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';
import 'package:no_white_writer/ui/workspace_shell.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

class _FailSaveWriter extends AtomicFileWriter {
  bool fail = false;

  @override
  Future<void> writeAtomically(File target, String content) async {
    if (fail && target.path.endsWith('book.json')) {
      throw const FileSystemException('模拟通知弹窗写盘失败');
    }
    await super.writeAtomically(target, content);
  }
}

void main() {
  testWidgets('创建自定义主题后的通知使用主题配色圆角居中气泡且无关闭按钮，3 秒后自动消除', (tester) async {
    final h = await widgetHarness(tester, width: 1200, height: 800);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('全部作品').evaluate().isNotEmpty,
    );

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-theme-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextBox).first, '秋水');
    await tester.tap(find.text('创建并应用'));
    await tester.pumpAndSettle();

    final Finder layer = find.byKey(const ValueKey('app-notice-layer'));
    final Finder notice = find.byKey(const ValueKey('settings-notice'));
    expect(layer, findsOneWidget);
    expect(notice, findsOneWidget);
    expect(
      find.descendant(of: layer, matching: notice),
      findsOneWidget,
      reason: '设置内成功通知应统一汇入应用下边沿单列通知层',
    );
    expect(
      find.descendant(of: notice, matching: find.byType(InfoBar)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: notice,
        matching: find.byIcon(FluentIcons.chrome_close),
      ),
      findsNothing,
    );

    final BuildContext noticeCtx = tester.element(notice);
    final BoxDecoration decor =
        tester.widget<Container>(notice).decoration! as BoxDecoration;
    expect(decor.color, paperOrInk(noticeCtx));
    expect(decor.borderRadius, BorderRadius.circular(8));

    final Text noticeText = tester.widget<Text>(
      find.descendant(of: notice, matching: find.byType(Text)).first,
    );
    expect(noticeText.textAlign, TextAlign.center);
    expect(noticeText.style?.color, bodyTextColor(noticeCtx));

    final Rect noticeRect = tester.getRect(notice);
    final Rect frameRect = tester.getRect(
      find.byKey(const ValueKey('app-page-frame')),
    );
    expect(noticeRect.width, lessThan(400));
    expect(noticeRect.center.dx, closeTo(600, 2));
    expect(noticeRect.bottom, greaterThan(frameRect.bottom - 120));
    expect(noticeRect.bottom, lessThanOrEqualTo(800 - kPageFrameInset));

    // 2 秒时仍保留，满 3 秒后自动消除。
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(notice, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-close')));
    await finishIo(tester);
    await finishWidget(tester, h);
  });

  testWidgets('所有非确认类瞬时通知（书架与编辑器）统一落入底部单列层并在 3 秒自动消除', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 820);
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('通知统一测试');
      return h.app.library.openBook(summary);
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    // 触发编辑页组词结构限制提示（editor.noticeMessage）-> 非确认类瞬时通知。
    h.app.editor.title.value = const TextEditingValue(
      text: '组词',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    await tester.pump();
    await h.app.editor.runStructure(book, () async {});
    await tester.pump();

    final Finder layer = find.byKey(const ValueKey('app-notice-layer'));
    final Finder transient = find.text('请先完成输入法组词，再修改目录。');
    expect(layer, findsOneWidget);
    expect(find.descendant(of: layer, matching: transient), findsOneWidget);

    // 先结束组词，再验证 3 秒自动消除并清空 editor.noticeMessage。
    h.app.editor.title.value = const TextEditingValue(
      text: '组词',
      selection: TextSelection.collapsed(offset: 2),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(transient, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(transient, findsNothing);
    expect(h.app.editor.noticeMessage, isNull);

    await finishWidget(tester, h);
  });

  testWidgets('多条通知在底部单列层纵向无重叠堆叠，需交互的异常提示弹出对话框且不自动消除', (tester) async {
    AppLogger.instance.clearUncaughtNotice();
    final h = await widgetHarness(tester, width: 1200, height: 800);
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: WorkspaceShell(
          library: h.app.library,
          editor: h.app.editor,
          exporter: h.app.exporter,
          settings: h.app.settings,
          i18n: h.app.i18n,
          platform: h.app.platform,
          paths: h.app.paths,
          uiGuards: h.app.uiGuards,
          recoveredChapterCount: 3,
        ),
      ),
    );
    await finishIo(
      tester,
      until: () => find.text('已恢复 3 个章节。').evaluate().isNotEmpty,
    );

    final AppNoticeController noticeController = AppNoticeScope.readOf(
      tester.element(find.byType(ShelfPage)),
    )!;
    noticeController.show(
      barKey: const ValueKey('second-toast'),
      title: '第二条提示',
    );
    await tester.pump();

    final Finder layer = find.byKey(const ValueKey('app-notice-layer'));
    final Finder recoveryBar = find
        .ancestor(of: find.text('已恢复 3 个章节。'), matching: find.byType(Container))
        .first;
    final Finder secondBar = find.byKey(const ValueKey('second-toast'));
    expect(layer, findsOneWidget);
    expect(find.descendant(of: layer, matching: recoveryBar), findsOneWidget);
    expect(find.descendant(of: layer, matching: secondBar), findsOneWidget);

    // 同一居中列，纵向不重叠，且位于窗口下边沿上方。
    final Rect r1 = tester.getRect(recoveryBar);
    final Rect r2 = tester.getRect(secondBar);
    expect(r1.center.dx, closeTo(r2.center.dx, 0.5));
    expect(r2.top, greaterThanOrEqualTo(r1.bottom));
    expect(r2.bottom, lessThan(800));

    // 叠加一条需用户确认的全局错误 -> 弹出对话框而非底部通知条。
    AppLogger.instance.lastUncaughtError.value = 'simulated-error';
    await tester.pumpAndSettle();

    final Finder errorDialog = find.byKey(const ValueKey('app-error-notice'));
    expect(errorDialog, findsOneWidget);
    expect(tester.widget<ContentDialog>(errorDialog), isA<ContentDialog>());
    expect(find.descendant(of: layer, matching: errorDialog), findsNothing);

    // 超过 3 秒与 10 秒：自动恢复提示消除，而错误对话框仍保留直到用户点击“知道了”。
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('已恢复 3 个章节。'), findsNothing);
    expect(find.text('第二条提示'), findsNothing);
    expect(errorDialog, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app-error-dismiss')));
    await tester.pumpAndSettle();
    expect(errorDialog, findsNothing);

    await finishWidget(tester, h);
  });

  testWidgets('编辑器保存失败改为弹出确认对话框并提供重试与知道了按钮', (tester) async {
    final writer = _FailSaveWriter();
    final h = await widgetHarness(
      tester,
      width: 1200,
      height: 800,
      writer: writer,
    );
    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('失败弹窗测试');
      return h.app.library.openBook(summary);
    }))!;

    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));

    h.app.editor.title.text = '待失败保存标题';
    writer.fail = true;
    await tester.runAsync(() => h.app.editor.flush());
    await tester.pumpAndSettle();

    final dialog = find.byKey(const ValueKey('editor-failure-dialog'));
    expect(dialog, findsOneWidget);
    expect(find.text('请留意'), findsOneWidget);
    expect(find.byKey(const ValueKey('editor-failure-retry')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('editor-failure-dismiss')),
      findsOneWidget,
    );

    writer.fail = false;
    await tester.tap(find.byKey(const ValueKey('editor-failure-retry')));
    await finishIo(tester, until: () => dialog.evaluate().isEmpty);
    expect(dialog, findsNothing);

    await finishWidget(tester, h);
  });

  testWidgets('工作区外壳从书籍切回主页保留启动恢复数量，不依赖 AppContext 或恢复记录', (tester) async {
    final h = await widgetHarness(tester);
    final summary = (await tester.runAsync(
      () => h.app.library.createBook('恢复提示'),
    ))!;
    final book = (await tester.runAsync(
      () => h.app.library.openBook(summary),
    ))!;
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: WorkspaceShell(
          library: h.app.library,
          editor: h.app.editor,
          exporter: h.app.exporter,
          settings: h.app.settings,
          i18n: h.app.i18n,
          platform: h.app.platform,
          paths: h.app.paths,
          uiGuards: h.app.uiGuards,
          recoveredChapterCount: 2,
          initialBook: book,
        ),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tester.tap(find.byKey(const ValueKey('tab-home')));
    await finishIo(
      tester,
      until: () => find.byType(ShelfPage).evaluate().isNotEmpty,
    );
    expect(
      tester.widget<ShelfPage>(find.byType(ShelfPage)).recoveredChapterCount,
      2,
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('已恢复 2 个章节。'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('已恢复 2 个章节。'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('已恢复 2 个章节。'), findsNothing);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });
}
