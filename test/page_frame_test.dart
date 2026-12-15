import 'dart:ui' show ImageByteFormat;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

Future<List<Color>> _samplePixels(
  WidgetTester tester,
  GlobalKey boundaryKey,
  List<Offset> points,
) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.0));
  try {
    final bytes = (await tester.runAsync(
      () => image!.toByteData(format: ImageByteFormat.rawRgba),
    ))!;
    final int width = image!.width;
    return [
      for (final point in points)
        Color.fromARGB(
          bytes.getUint8((point.dy.floor() * width + point.dx.floor()) * 4 + 3),
          bytes.getUint8((point.dy.floor() * width + point.dx.floor()) * 4),
          bytes.getUint8((point.dy.floor() * width + point.dx.floor()) * 4 + 1),
          bytes.getUint8((point.dy.floor() * width + point.dx.floor()) * 4 + 2),
        ),
    ];
  } finally {
    image?.dispose();
  }
}

void main() {
  for (final mode in ['light', 'dark', 'custom']) {
    testWidgets('所有主页面具备四边闭合细圆角发丝线外框 ($mode)', (tester) async {
      final h = await widgetHarness(tester, width: 1000, height: 680);
      await tester.runAsync(() => h.app.library.createBook('外框测试书籍'));
      if (mode == 'custom') {
        final theme = h.app.settings.addCustomTheme(
          background: 0xFFF4EFE4,
          accent: 0xFF356858,
          name: '测试自定',
        )!;
        h.app.settings.setThemeMode('custom:${theme.id}');
      } else {
        h.app.settings.setThemeMode(mode);
      }

      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: NoWhiteWriterApp(app: h.app),
        ),
      );
      await finishIo(
        tester,
        until: () => find.text('外框测试书籍').evaluate().isNotEmpty,
      );

      final frameFinder = find.byKey(const ValueKey('app-page-frame'));
      expect(frameFinder, findsOneWidget);
      final Rect shelfRect = tester.getRect(frameFinder);
      expect(shelfRect.left, kPageFrameInset);
      expect(shelfRect.top, 40);
      expect(shelfRect.right, 1000 - kPageFrameInset);
      expect(shelfRect.bottom, 680 - kPageFrameInset);

      final BuildContext ctx = tester.element(frameFinder);
      final Color line = hairlineColor(ctx);
      final Color trough = tabBarSurfaceColor(ctx);
      final Color canvas = paperOrInk(ctx);

      // 主页书架：四边均为 1px 发丝线闭合框，四角均为 8px 圆角。
      final List<Color> shelfSamples = await _samplePixels(tester, boundary, [
        const Offset(2, 300), // 左侧底槽
        const Offset(6, 300), // 左边框线 (x=6.5)
        const Offset(500, 40), // 顶边框线 (y=40.5)
        const Offset(993, 300), // 右边框线 (x=993.5)
        const Offset(997, 300), // 右侧底槽
        const Offset(500, 673), // 底边框线 (y=673.5)
        const Offset(500, 677), // 底部底槽
        const Offset(6, 40), // 左上圆角裁切外像素应为底槽色
        const Offset(993, 673), // 右下圆角裁切外像素应非画布色
      ]);
      expect(shelfSamples[0].toARGB32(), trough.toARGB32());
      expect(shelfSamples[1].toARGB32(), line.toARGB32());
      expect(shelfSamples[2].toARGB32(), line.toARGB32());
      expect(shelfSamples[3].toARGB32(), line.toARGB32());
      expect(shelfSamples[4].toARGB32(), trough.toARGB32());
      expect(shelfSamples[5].toARGB32(), line.toARGB32());
      expect(shelfSamples[6].toARGB32(), trough.toARGB32());
      expect(shelfSamples[7].toARGB32(), trough.toARGB32());
      expect(shelfSamples[8].toARGB32(), isNot(canvas.toARGB32()));

      // 打开书籍进入编辑页：正文画布同样被四边闭合细圆角发丝线外框包裹。
      await tester.tap(find.text('外框测试书籍').first);
      await finishIo(tester, until: () => editorReady(tester));

      final editorFrameFinder = find.byKey(const ValueKey('app-page-frame'));
      expect(editorFrameFinder, findsOneWidget);
      final Rect editorRect = tester.getRect(editorFrameFinder);
      expect(editorRect, shelfRect);

      final List<Color> editorSamples = await _samplePixels(tester, boundary, [
        const Offset(6, 300), // 左边框线
        const Offset(500, 40), // 顶边框线
        const Offset(993, 300), // 右边框线
        const Offset(500, 673), // 底边框线
        const Offset(6, 40), // 左上角圆角外不应是纯画布直角
      ]);
      expect(editorSamples[0].toARGB32(), line.toARGB32());
      expect(editorSamples[1].toARGB32(), line.toARGB32());
      expect(editorSamples[2].toARGB32(), line.toARGB32());
      expect(editorSamples[3].toARGB32(), line.toARGB32());
      expect(editorSamples[4].toARGB32(), isNot(canvas.toARGB32()));

      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('宽屏编辑页侧栏作为左侧圆角外框底槽的自然延伸，收起后左框线缩回 6px', (tester) async {
    final h = await widgetHarness(tester, width: 1280, height: 700);
    await tester.runAsync(() => h.app.library.createBook('侧栏外框测试'));
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: NoWhiteWriterApp(app: h.app),
      ),
    );
    await finishIo(
      tester,
      until: () => find.text('侧栏外框测试').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('侧栏外框测试').first);
    await finishIo(tester, until: () => editorReady(tester));

    final paneFinder = find.byKey(const ValueKey('chapter-pane-frame'));
    final frameFinder = find.byKey(const ValueKey('app-page-frame'));
    expect(paneFinder, findsOneWidget);
    expect(frameFinder, findsOneWidget);

    final Rect paneRect = tester.getRect(paneFinder);
    final Rect openFrameRect = tester.getRect(frameFinder);
    expect(paneRect.left, 0);
    expect(paneRect.right, 264);
    expect(openFrameRect.left, 264);
    expect(openFrameRect.right, 1280 - kPageFrameInset);
    expect(openFrameRect.bottom, 700 - kPageFrameInset);

    final BuildContext ctx = tester.element(frameFinder);
    final List<Color> openSamples = await _samplePixels(tester, boundary, [
      const Offset(120, 39), // 标题栏底部（侧栏上方）无横贯分隔线
      const Offset(120, 40), // 侧栏顶部与标题栏直接融为一体
      const Offset(120, 300), // 侧栏底槽内部
      const Offset(264, 300), // 正文画布左边框线 (x=264.5)
      const Offset(500, 40), // 正文画布顶边框线 (y=40.5)
      const Offset(1273, 300), // 正文画布右边框线
      const Offset(760, 693), // 正文画布底边框线
    ]);
    expect(openSamples[0].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(openSamples[1].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(openSamples[2].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(openSamples[3].toARGB32(), hairlineColor(ctx).toARGB32());
    expect(openSamples[4].toARGB32(), hairlineColor(ctx).toARGB32());
    expect(openSamples[5].toARGB32(), hairlineColor(ctx).toARGB32());
    expect(openSamples[6].toARGB32(), hairlineColor(ctx).toARGB32());

    // 收起侧栏后画布左边框回到 kPageFrameInset (6px)。
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getRect(frameFinder).left, kPageFrameInset);
    await finishWidget(tester, h);
  });

  testWidgets('窄屏编辑页展开侧栏时同样作为左侧圆角外框自然延伸，无暗色遮罩与白卡片', (tester) async {
    final h = await widgetHarness(tester, width: 900, height: 700);
    await tester.runAsync(() => h.app.library.createBook('窄屏延伸测试'));
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: NoWhiteWriterApp(app: h.app),
      ),
    );
    await finishIo(
      tester,
      until: () => find.text('窄屏延伸测试').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('窄屏延伸测试').first);
    await finishIo(tester, until: () => editorReady(tester));

    final frameFinder = find.byKey(const ValueKey('app-page-frame'));
    expect(tester.getRect(frameFinder).left, kPageFrameInset);

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();

    final paneFinder = find.byKey(const ValueKey('chapter-pane-frame'));
    expect(paneFinder, findsOneWidget);
    expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);
    expect(tester.getRect(paneFinder).left, 0);
    expect(tester.getRect(paneFinder).right, 248);
    expect(tester.getRect(frameFinder).left, 248);

    final BuildContext ctx = tester.element(frameFinder);
    final List<Color> samples = await _samplePixels(tester, boundary, [
      const Offset(120, 39), // 窄屏标题栏与侧栏之间无分隔线
      const Offset(120, 40), // 窄屏侧栏顶部为纯底槽色
      const Offset(120, 300), // 窄屏展开后侧栏底槽
      const Offset(248, 300), // 正文画布左边框线 (x=248.5)
      const Offset(500, 40), // 正文画布顶边框线
    ]);
    expect(samples[0].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(samples[1].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(samples[2].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
    expect(samples[3].toARGB32(), hairlineColor(ctx).toARGB32());
    expect(samples[4].toARGB32(), hairlineColor(ctx).toARGB32());

    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(tester.getRect(frameFinder).left, kPageFrameInset);
    await finishWidget(tester, h);
  });
}
