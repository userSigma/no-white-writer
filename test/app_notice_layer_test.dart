import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/logging/app_logger.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/workspace_shell.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('创建自定义主题后的成功通知位于应用底部统一单列层并在 5 秒后自动消除', (tester) async {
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
    expect(find.textContaining('秋水'), findsWidgets);

    final Rect noticeRect = tester.getRect(notice);
    final Rect frameRect = tester.getRect(
      find.byKey(const ValueKey('app-page-frame')),
    );
    expect(noticeRect.bottom, greaterThan(frameRect.bottom - 120));
    expect(noticeRect.bottom, lessThanOrEqualTo(800 - kPageFrameInset));

    // 4 秒时仍保留，满 5 秒后自动消除。
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(notice, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-close')));
    await finishIo(tester);
    await finishWidget(tester, h);
  });

  testWidgets('所有非确认类瞬时通知（书架与编辑器）统一落入底部单列层并在 5 秒自动消除', (tester) async {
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

    // 先结束组词，再验证 5 秒自动消除并清空 editor.noticeMessage。
    h.app.editor.title.value = const TextEditingValue(
      text: '组词',
      selection: TextSelection.collapsed(offset: 2),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(transient, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(transient, findsNothing);
    expect(h.app.editor.noticeMessage, isNull);

    await finishWidget(tester, h);
  });

  testWidgets('多条通知在底部单列层纵向无重叠堆叠，确认类错误通知不会在 5 秒后自动消除', (tester) async {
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

    // 叠加一条需用户确认的全局错误通知。
    AppLogger.instance.lastUncaughtError.value = 'simulated-error';
    await tester.pump();

    final Finder layer = find.byKey(const ValueKey('app-notice-layer'));
    final Finder recoveryBar = find.ancestor(
      of: find.text('已恢复 3 个章节。'),
      matching: find.byType(InfoBar),
    );
    final Finder errorBar = find.byKey(const ValueKey('app-error-notice'));
    expect(layer, findsOneWidget);
    expect(find.descendant(of: layer, matching: recoveryBar), findsOneWidget);
    expect(find.descendant(of: layer, matching: errorBar), findsOneWidget);

    // 同一单列，左右对齐，纵向不重叠，且位于窗口下边沿上方。
    final Rect r1 = tester.getRect(recoveryBar);
    final Rect r2 = tester.getRect(errorBar);
    expect(r1.left, closeTo(r2.left, 0.5));
    expect(r1.right, closeTo(r2.right, 0.5));
    expect(r2.top, greaterThanOrEqualTo(r1.bottom));
    expect(r2.bottom, lessThan(800));

    // 超过 5 秒与 10 秒：自动恢复提示消除，而需确认的错误通知仍保留直到用户点击“知道了”。
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('已恢复 3 个章节。'), findsNothing);
    expect(errorBar, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app-error-dismiss')));
    await tester.pumpAndSettle();
    expect(errorBar, findsNothing);

    await finishWidget(tester, h);
  });
}
