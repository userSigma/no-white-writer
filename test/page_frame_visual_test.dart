import 'dart:ui' show ImageByteFormat;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/ui/page_frame.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';
import 'package:no_white_writer/ui/window_title_bar.dart';

import 'support/widget_harness.dart';

Future<List<Color>> _samplePixels(
  WidgetTester tester,
  GlobalKey boundaryKey,
  List<Offset> points, {
  double scale = 1.0,
}) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale);
    try {
      final bytes = (await image.toByteData(format: ImageByteFormat.rawRgba))!;
      final int width = image.width;
      return [
        for (final point in points)
          () {
            final local = boundary.globalToLocal(point);
            final x = (local.dx * scale).floor();
            final y = (local.dy * scale).floor();
            final offset = (y * width + x) * 4;
            return Color.fromARGB(
              bytes.getUint8(offset + 3),
              bytes.getUint8(offset),
              bytes.getUint8(offset + 1),
              bytes.getUint8(offset + 2),
            );
          }(),
      ];
    } finally {
      image.dispose();
    }
  }))!;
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

      final List<Color> shelfSamples = await _samplePixels(tester, boundary, [
        const Offset(2, 300),
        const Offset(6, 300),
        const Offset(500, 40),
        const Offset(993, 300),
        const Offset(997, 300),
        const Offset(500, 673),
        const Offset(500, 677),
        const Offset(6, 40),
        const Offset(993, 673),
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

      await tester.tap(find.text('外框测试书籍').first);
      await finishIo(tester, until: () => editorReady(tester));

      final editorFrameFinder = find.byKey(const ValueKey('app-page-frame'));
      expect(editorFrameFinder, findsOneWidget);
      expect(tester.getRect(editorFrameFinder), shelfRect);

      final List<Color> editorSamples = await _samplePixels(tester, boundary, [
        const Offset(6, 300),
        const Offset(500, 40),
        const Offset(993, 300),
        const Offset(500, 673),
        const Offset(6, 40),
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

  for (final width in [1280.0, 900.0]) {
    testWidgets('编辑页侧栏作为左侧圆角外框自然延伸，收起后左框线缩回 6px ($width)', (tester) async {
      final h = await widgetHarness(tester, width: width, height: 700);
      final title = '侧栏外框_${width.toInt()}';
      await tester.runAsync(() => h.app.library.createBook(title));
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: NoWhiteWriterApp(app: h.app),
        ),
      );
      await finishIo(
        tester,
        until: () => find.text(title).evaluate().isNotEmpty,
      );

      await tester.tap(find.text(title).first);
      await finishIo(tester, until: () => editorReady(tester));

      final paneFinder = find.byKey(const ValueKey('chapter-pane-frame'));
      final frameFinder = find.byKey(const ValueKey('app-page-frame'));

      if (width < 1200) {
        expect(tester.getRect(frameFinder).left, kPageFrameInset);
        await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
        await tester.pumpAndSettle();
      }

      final double expectedPaneWidth = width >= 1200 ? 264 : 248;
      expect(paneFinder, findsOneWidget);
      expect(frameFinder, findsOneWidget);
      expect(find.byKey(const ValueKey('chapter-pane-barrier')), findsNothing);

      final Rect paneRect = tester.getRect(paneFinder);
      final Rect openFrameRect = tester.getRect(frameFinder);
      expect(paneRect.left, 0);
      expect(paneRect.right, expectedPaneWidth);
      expect(openFrameRect.left, expectedPaneWidth);
      expect(openFrameRect.right, width - kPageFrameInset);
      expect(openFrameRect.bottom, 700 - kPageFrameInset);

      final BuildContext ctx = tester.element(frameFinder);
      final List<Color> openSamples = await _samplePixels(tester, boundary, [
        const Offset(120, 39),
        const Offset(120, 40),
        const Offset(120, 300),
        Offset(expectedPaneWidth, 300),
        const Offset(500, 40),
        if (width >= 1200) ...[
          Offset(width - kPageFrameInset - 1, 300),
          const Offset(760, 693),
        ],
      ]);
      expect(openSamples[0].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
      expect(openSamples[1].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
      expect(openSamples[2].toARGB32(), tabBarSurfaceColor(ctx).toARGB32());
      expect(openSamples[3].toARGB32(), hairlineColor(ctx).toARGB32());
      expect(openSamples[4].toARGB32(), hairlineColor(ctx).toARGB32());
      if (width >= 1200) {
        expect(openSamples[5].toARGB32(), hairlineColor(ctx).toARGB32());
        expect(openSamples[6].toARGB32(), hairlineColor(ctx).toARGB32());
      }

      await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(tester.getRect(frameFinder).left, kPageFrameInset);
      await finishWidget(tester, h);
    });
  }

  for (final mode in ['light', 'dark', 'custom']) {
    for (final scale in [1.0, 1.25, 1.5]) {
      testWidgets('标题栏无底部分隔线且窗口按钮悬停按下不遮盖页面顶框线 ($mode/$scale)', (tester) async {
        final h = await widgetHarness(tester, width: 900, height: 600);
        if (mode == 'custom') {
          final theme = h.app.settings.addCustomTheme(
            background: 0xFFF6F1E7,
            accent: 0xFF356858,
            name: '纸与松',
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
        await tester.pumpAndSettle();
        final bar = find.byKey(const ValueKey('window-title-bar'));
        final frame = find.byKey(const ValueKey('app-page-frame'));
        final barRect = tester.getRect(bar);
        final frameRect = tester.getRect(frame);
        final line = hairlineColor(tester.element(frame));
        final trough = tabBarSurfaceColor(tester.element(bar));
        final yBarBottom = ((barRect.bottom * scale).floor() - .5) / scale;
        final yFrameTop = ((frameRect.top * scale).floor() + .5) / scale;
        final dragPoint = Offset(
          tester.getCenter(find.byKey(const ValueKey('window-drag-area'))).dx,
          yBarBottom,
        );
        final points = [
          Offset(
            tester.getCenter(find.byKey(const ValueKey('window-drag-area'))).dx,
            yFrameTop,
          ),
          for (final id in ['minimize', 'maximize', 'close'])
            Offset(
              tester.getCenter(find.byKey(ValueKey('window-$id'))).dx,
              yFrameTop,
            ),
        ];
        Future<void> expectFrameTop(String state) async {
          final actual = await _samplePixels(tester, boundary, [
            dragPoint,
            ...points,
          ], scale: scale);
          expect(
            actual.first.toARGB32(),
            trough.toARGB32(),
            reason: '$state titlebar bottom has no divider',
          );
          for (var i = 1; i < actual.length; i++) {
            expect(
              actual[i].toARGB32(),
              line.toARGB32(),
              reason: '$state frame top pixel ${i - 1}',
            );
          }
        }

        await expectFrameTop('normal');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(5, 100));
        final close = tester.getCenter(
          find.byKey(const ValueKey('window-close')),
        );
        await mouse.moveTo(close);
        await tester.pumpAndSettle();
        await expectFrameTop('hover');
        await mouse.down(close);
        await tester.pump(const Duration(milliseconds: 200));
        await expectFrameTop('pressed');
        await mouse.moveTo(const Offset(5, 100));
        await mouse.up();
        await mouse.removePointer();
        await tester.pumpAndSettle();
        await finishWidget(tester, h);
      });
    }
  }

  testWidgets('打开设置界面时右上角窗口三按钮随遮罩变暗且不遮挡设置弹窗', (tester) async {
    final h = await widgetHarness(tester, width: 800, height: 600);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: NoWhiteWriterApp(app: h.app),
      ),
    );
    await finishIo(
      tester,
      until: () => find.text('全部作品').evaluate().isNotEmpty,
    );

    final Offset closeCornerPoint =
        tester.getTopRight(find.byKey(const ValueKey('window-close'))) +
        const Offset(-2, 4);
    final Color undimmedTitleBar = tabBarSurfaceColor(
      tester.element(find.byKey(const ValueKey('window-title-bar'))),
    );
    final Color beforeOpen = (await _samplePixels(tester, boundary, [
      closeCornerPoint,
    ])).single;
    expect(beforeOpen.toARGB32(), undimmedTitleBar.toARGB32());

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );

    final settingsMenu = find.byKey(const ValueKey('settings-menu'));
    final Color surfaceColor = menuSurfaceColor(tester.element(settingsMenu));
    final settingsCard = find
        .descendant(
          of: settingsMenu,
          matching: find.byWidgetPredicate((widget) {
            if (widget is Container && widget.decoration is BoxDecoration) {
              return (widget.decoration! as BoxDecoration).color ==
                  surfaceColor;
            }
            return false;
          }),
        )
        .first;
    final Rect settingsRect = tester.getRect(settingsCard);
    final Rect minimizeRect = tester.getRect(
      find.byKey(const ValueKey('window-minimize')),
    );

    for (final id in ['minimize', 'maximize', 'close']) {
      expect(find.byKey(ValueKey('window-$id')).hitTestable(), findsNothing);
    }
    final Color afterOpen = (await _samplePixels(tester, boundary, [
      closeCornerPoint,
    ])).single;
    expect(afterOpen.toARGB32(), isNot(undimmedTitleBar.toARGB32()));
    expect(
      afterOpen.computeLuminance(),
      lessThan(beforeOpen.computeLuminance()),
    );

    expect(settingsRect.top, lessThan(windowTitleBarHeight));
    expect(settingsRect.right, greaterThan(minimizeRect.left));
    final Offset overlapPoint = Offset(
      minimizeRect.center.dx,
      (settingsRect.top + windowTitleBarHeight) / 2,
    );
    final Color overlapPixel = (await _samplePixels(tester, boundary, [
      overlapPoint,
    ])).single;
    expect(overlapPixel.toARGB32(), surfaceColor.toARGB32());

    expect(
      find.byKey(const ValueKey('settings-close')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settings-close')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isEmpty,
    );
    expect(
      find.byKey(const ValueKey('window-close')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });
}
