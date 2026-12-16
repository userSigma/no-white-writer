import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/hover_actions.dart';
import 'package:no_white_writer/ui/input_mode.dart';

import 'support/widget_harness.dart';

void main() {
  Future<void> touchLongPressAt(WidgetTester tester, Offset position) async {
    final TestGesture touch = await tester.startGesture(
      position,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await touch.up();
    await tester.pumpAndSettle();
  }

  Future<void> touchTapAt(WidgetTester tester, Offset position) async {
    final TestGesture touch = await tester.startGesture(
      position,
      kind: PointerDeviceKind.touch,
    );
    await touch.up();
    await tester.pumpAndSettle();
  }

  testWidgets('InputModeHost 区分触屏与真实鼠标，并忽略触屏后冷却期内的合成鼠标悬停', (tester) async {
    DateTime fakeNow = DateTime(2026, 12, 15, 10, 0, 0);
    bool observedTouch = false;

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: InputModeHost(
          now: () => fakeNow,
          child: Builder(
            builder: (context) {
              observedTouch = InputModeScope.isTouchOf(context);
              return const SizedBox(width: 200, height: 200);
            },
          ),
        ),
      ),
    );
    expect(observedTouch, isFalse);

    await touchTapAt(tester, const Offset(100, 100));
    expect(observedTouch, isTrue);

    // 400ms 冷却期内出现的鼠标悬停（含触屏引发的合成/伴随悬停）不切回鼠标模式
    fakeNow = fakeNow.add(const Duration(milliseconds: 100));
    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(10, 10));
    await mouse.moveTo(const Offset(50, 50));
    await tester.pump();
    expect(observedTouch, isTrue);

    // 超过冷却期后真实鼠标移动立即恢复桌面模式
    fakeNow = fakeNow.add(const Duration(milliseconds: 500));
    await mouse.moveTo(const Offset(80, 80));
    await tester.pump();
    expect(observedTouch, isFalse);
  });

  testWidgets('编辑侧栏卷与章支持触屏长按打开菜单、点击卷标题展开、以及防重复触发', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 820);
    final BookSummary summary = (await tester.runAsync(
      () => h.app.library.createBook('触屏长按样书'),
    ))!;
    final BookIndex loaded = (await tester.runAsync(
      () => h.app.library.openBook(summary),
    ))!;
    final Volume volume = loaded.volumes.first;
    final ChapterMeta chapter = volume.chapters.first;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    // 触屏点击书卡打开作品
    await touchTapAt(
      tester,
      tester.getCenter(find.byKey(ValueKey('book-cover-${summary.id}'))),
    );
    await finishIo(tester, until: () => editorReady(tester));

    // 1. 直接触屏点击卷标题区域展开卷（不再只有左侧箭头能点）
    expect(find.byKey(ValueKey('select-chapter-${chapter.id}')), findsNothing);
    await touchTapAt(tester, tester.getCenter(find.text('未命名卷')));
    expect(
      find.byKey(ValueKey('select-chapter-${chapter.id}')),
      findsOneWidget,
    );

    // 2. 在卷标题文字上触屏长按应触发卷上下文菜单，不被 Tooltip 拦截
    await touchLongPressAt(tester, tester.getCenter(find.text('未命名卷')));
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    expect(find.text('在本卷新建章'), findsOneWidget);

    // 500ms 窗口内紧随其后的合成右键不会重复打开第二层菜单
    await tester.tapAt(
      tester.getCenter(find.text('未命名卷')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    // 刚才的 tapAt 落在屏障外会关闭首次打开的菜单，确认没有第二个菜单残留
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);

    // 3. 在章节标题文字上触屏长按应触发章节上下文菜单
    final Finder chapterTitle = find
        .descendant(
          of: find.byKey(ValueKey('select-chapter-${chapter.id}')),
          matching: find.byType(Text),
        )
        .first;
    await touchLongPressAt(tester, tester.getCenter(chapterTitle));
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    expect(find.text('导出本章'), findsOneWidget);
    expect(find.text('删除章'), findsOneWidget);

    // 点击「导出本章」展开二级子菜单后退出菜单
    await touchTapAt(tester, tester.getCenter(find.text('导出本章')));
    expect(find.byKey(const ValueKey('context-submenu-1')), findsOneWidget);
    expect(find.text('TXT (.txt)'), findsOneWidget);
    await touchTapAt(tester, const Offset(1100, 400));
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);

    // 4. 在书名头部长按打开书名菜单
    await touchLongPressAt(tester, tester.getCenter(find.text('触屏长按样书').last));
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    expect(find.text('自动章节序号设置'), findsOneWidget);
    await touchTapAt(tester, const Offset(1100, 400));

    await finishWidget(tester, h);
  });

  testWidgets('宽屏平板触屏模式下自动显隐悬停操作、非激活页签关闭按钮与左边缘滑入/滑出手势', (tester) async {
    final h = await widgetHarness(tester, width: 1440, height: 820);
    final BookSummary bookA = (await tester.runAsync(
      () => h.app.library.createBook('平板第一本'),
    ))!;
    final BookSummary bookB = (await tester.runAsync(
      () => h.app.library.createBook('平板第二本'),
    ))!;
    final BookIndex loadedB = (await tester.runAsync(
      () => h.app.library.openBook(bookB),
    ))!;
    final Volume volumeB = loadedB.volumes.first;

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    // 初始鼠标模式下，宽屏书架卡片的更多操作按钮隐藏
    HoverAction ignoreFinder(String key) => tester.widget<HoverAction>(
      find.ancestor(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(HoverAction),
      ),
    );
    expect(ignoreFinder('book-menu-${bookA.id}'), isNotNull);
    IgnorePointer hoverIgnoreFor(String key) => tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(hoverIgnoreFor('book-menu-${bookA.id}').ignoring, isTrue);

    // 触屏点击打开第一本、再回书架打开第二本 -> 进入触屏模式
    await touchTapAt(
      tester,
      tester.getCenter(find.byKey(ValueKey('book-cover-${bookA.id}'))),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await touchTapAt(
      tester,
      tester.getCenter(find.byKey(const ValueKey('tab-home'))),
    );
    await tester.pumpAndSettle();

    // 触屏模式下，宽屏书架按钮无需悬停即刻可点
    expect(hoverIgnoreFor('book-menu-${bookA.id}').ignoring, isFalse);

    // 触屏在书封标题上长按应弹出作品菜单
    await touchLongPressAt(tester, tester.getCenter(find.text('平板第一本').last));
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    expect(find.text('编辑信息'), findsOneWidget);
    await touchTapAt(tester, const Offset(1200, 400));

    // 打开第二本书后，非激活的第一本书页签关闭按钮在触屏下可点（dimensions >= 28）
    await touchTapAt(
      tester,
      tester.getCenter(find.byKey(ValueKey('book-cover-${bookB.id}'))),
    );
    await finishIo(tester, until: () => editorReady(tester));

    final Finder closeTabA = find.byKey(ValueKey('tab-close-${bookA.id}'));
    expect(tester.getSize(closeTabA), const Size(28, 28));
    expect(hoverIgnoreFor('tab-close-${bookA.id}').ignoring, isFalse);
    expect(hoverIgnoreFor('volume-menu-${volumeB.id}').ignoring, isFalse);

    // 点击真实鼠标按键切回桌面鼠标模式 -> 非激活页签关闭与侧栏悬停按钮自动收起
    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(1000, 500));
    await mouse.down(const Offset(1000, 500));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(hoverIgnoreFor('tab-close-${bookA.id}').ignoring, isTrue);
    expect(hoverIgnoreFor('volume-menu-${volumeB.id}').ignoring, isTrue);

    // 窄屏平板模式：左滑关闭侧栏抽屉，从左边缘右滑重新打开
    tester.view.physicalSize = const Size(960, 820);
    await tester.pumpAndSettle();
    if (find.byKey(const ValueKey('chapter-pane-frame')).evaluate().isEmpty) {
      await touchTapAt(
        tester,
        tester.getCenter(find.byKey(const ValueKey('sidebar-toggle'))),
      );
    }
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    await tester.fling(
      find.byKey(const ValueKey('chapter-pane-frame')),
      const Offset(-180, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

    final Finder edgeStrip = find.byKey(const ValueKey('sidebar-touch-edge'));
    expect(edgeStrip, findsOneWidget);
    await tester.fling(edgeStrip, const Offset(160, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    await finishWidget(tester, h);
  });
}
