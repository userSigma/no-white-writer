import 'dart:ui' show ImageByteFormat;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/platform/platform_services.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';
import 'package:no_white_writer/ui/window_title_bar.dart';

import 'support/fake_platform.dart';

import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('窗口品牌使用已打包的新Logo并保持比例', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    await tester.pumpWidget(
      FluentApp(
        home: WindowTitleBar(
          platform: h.app.platform,
          leading: const WindowBrand(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final logo = find.descendant(
      of: find.byKey(const ValueKey('window-brand')),
      matching: find.byType(Image),
    );
    expect(logo, findsOneWidget);
    final image = tester.widget<Image>(logo);
    expect(
      (image.image as AssetImage).assetName,
      'assets/branding/app_icon.png',
    );
    expect(image.fit, BoxFit.contain);
    expect(tester.getSize(logo), const Size(22, 22));
    final bytes = await tester.runAsync(
      () => rootBundle.load('assets/branding/app_icon.png'),
    );
    expect(bytes!.lengthInBytes, greaterThan(0));
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('窗口命令与拖动分离，外部状态及全屏实时更新', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    final platform = h.app.platform as FakePlatformServices;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    final drag = find.byKey(const ValueKey('window-drag-area'));
    await tester.drag(drag, const Offset(50, 10));
    await tester.pumpAndSettle();
    expect(platform.dragCalls, 1);
    await tester.tap(drag);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(drag);
    await tester.pumpAndSettle();
    expect(platform.maximizeCalls, 1);
    expect(find.byTooltip('还原'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('window-minimize')));
    await tester.tap(find.byKey(const ValueKey('window-maximize')));
    await tester.pumpAndSettle();
    expect(platform.minimizeCalls, 1);
    expect(platform.maximizeCalls, 2);
    expect(platform.dragCalls, 1);
    platform.windowState.value = const DesktopWindowState(maximized: true);
    await tester.pump();
    expect(find.byTooltip('还原'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isNotEmpty,
    );
    expect(
      find.byKey(const ValueKey('window-close')).hitTestable(),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('window-close')), findsOneWidget);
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
    expect(platform.dragCalls, 1);
    platform.windowState.value = const DesktopWindowState(fullScreen: true);
    await tester.pump();
    expect(find.byKey(const ValueKey('window-title-bar')), findsNothing);
    expect(find.byKey(const ValueKey('window-close')), findsNothing);
    platform.windowState.value = const DesktopWindowState();
    await tester.pump();
    expect(find.byKey(const ValueKey('window-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  testWidgets('不支持桌面窗口的平台不呈现窗口按钮', (tester) async {
    final h = await widgetHarness(tester);
    (h.app.platform as FakePlatformServices).supportsCustomTitleBar = false;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('window-close')), findsNothing);
    expect(find.byKey(const ValueKey('settings-button')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });
  testWidgets('书架品牌顶栏独立，紧凑宽度作品操作与搜索同行', (tester) async {
    final h = await widgetHarness(tester, width: 900, height: 600);
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('全部作品').evaluate().isNotEmpty,
    );
    final bar = find.byKey(const ValueKey('window-title-bar'));
    expect(bar, findsOneWidget);
    expect(windowTitleBarHeight, 40);
    expect(tester.getSize(bar).height, 40);
    expect(
      tester
          .widget<FluentApp>(find.byType(FluentApp))
          .debugShowCheckedModeBanner,
      isFalse,
      reason: '调试标记不能覆盖右上角自绘窗口按钮',
    );
    for (final key in [
      'tab-home',
      'window-minimize',
      'window-maximize',
      'window-close',
    ]) {
      final target = find.byKey(ValueKey(key));
      expect(target, findsOneWidget);
      expect(tester.getCenter(target).dy, closeTo(tester.getCenter(bar).dy, 1));
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tab-home')),
        matching: find.text('书架'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('tab-home')),
        matching: find.byIcon(FluentIcons.library),
      ),
      findsOneWidget,
    );
    for (final target in [
      find.byKey(const ValueKey('shelf-create')),
      find.byKey(const ValueKey('shelf-sort')),
      find.byKey(const ValueKey('shelf-trash')),
      find.byKey(const ValueKey('settings-button')),
    ]) {
      expect(find.descendant(of: bar, matching: target), findsNothing);
      expect(
        tester.getCenter(target).dy,
        closeTo(
          tester
              .getCenter(find.byKey(const ValueKey('shelf-search-button')))
              .dy,
          1,
        ),
      );
    }
    expect(find.text('全部作品'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finishWidget(tester, h);
  });

  for (final width in [900.0, 1280.0]) {
    testWidgets('写作顶栏使用标签页布局并取消旧侧栏按钮，状态跟随目录且切换后不复制 ($width)', (tester) async {
      final h = await widgetHarness(tester, width: width);
      final book = (await tester.runAsync(() async {
        final summary = await h.app.library.createBook('合并顶栏');
        return h.app.library.openBook(summary);
      }))!;
      await tester.pumpWidget(
        NoWhiteWriterApp(
          app: h.app,
          home: workspaceShell(app: h.app, initialBook: book),
        ),
      );
      await finishIo(tester, until: () => editorReady(tester));
      final bar = find.byKey(const ValueKey('window-title-bar'));
      expect(bar, findsOneWidget);
      expect(tester.getSize(bar).height, 40);
      final homeTab = find.byKey(const ValueKey('tab-home'));
      final bookTab = find.byKey(ValueKey('tab-book-${book.id}'));
      expect(
        tester.getCenter(homeTab).dx,
        lessThan(tester.getCenter(bookTab).dx),
      );
      for (final target in [homeTab, bookTab]) {
        expect(find.descendant(of: bar, matching: target), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('toggle-sidebar')), findsNothing);
      expect(find.byKey(const ValueKey('open-chapter-pane')), findsNothing);
      expect(find.byKey(const ValueKey('back-to-shelf')), findsNothing);
      final handle = find.byKey(const ValueKey('sidebar-toggle'));
      expect(handle, findsOneWidget);
      expect(find.descendant(of: bar, matching: handle), findsNothing);
      final status = find.byKey(const ValueKey('editor-compact-status'));
      expect(find.descendant(of: bar, matching: status), findsNothing);
      expect(status, findsOneWidget);
      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('window-title-bar')), findsOneWidget);
      expect(status, findsOneWidget);
      expect(
        find.byKey(const ValueKey('editor-save-status'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('window-close')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('chapter-pane-host'), skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await finishWidget(tester, h);
    });
  }

  testWidgets('打开设置界面时右上角窗口三按钮随遮罩变暗且不遮挡设置弹窗', (tester) async {
    Future<Color> samplePixel(GlobalKey boundaryKey, Offset point) async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await tester.runAsync(() => boundary.toImage());
      try {
        final bytes = (await tester.runAsync(
          () => image!.toByteData(format: ImageByteFormat.rawRgba),
        ))!;
        final int offset =
            (point.dy.floor() * image!.width + point.dx.floor()) * 4;
        return Color.fromARGB(
          bytes.getUint8(offset + 3),
          bytes.getUint8(offset),
          bytes.getUint8(offset + 1),
          bytes.getUint8(offset + 2),
        );
      } finally {
        image?.dispose();
      }
    }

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
    final Color beforeOpen = await samplePixel(boundary, closeCornerPoint);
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

    // 窗口三按钮位于模态遮罩之下，无法点击穿透，且像素亮度低于打开前未变暗的底槽色。
    for (final id in ['minimize', 'maximize', 'close']) {
      expect(find.byKey(ValueKey('window-$id')).hitTestable(), findsNothing);
    }
    final Color afterOpen = await samplePixel(boundary, closeCornerPoint);
    expect(afterOpen.toARGB32(), isNot(undimmedTitleBar.toARGB32()));
    expect(
      afterOpen.computeLuminance(),
      lessThan(beforeOpen.computeLuminance()),
    );

    // 当设置面板顶边进入标题栏高度区间时，设置弹窗绘制在最上层、不被最小化按钮遮挡。
    expect(settingsRect.top, lessThan(windowTitleBarHeight));
    expect(settingsRect.right, greaterThan(minimizeRect.left));
    final Offset overlapPoint = Offset(
      minimizeRect.center.dx,
      (settingsRect.top + windowTitleBarHeight) / 2,
    );
    final Color overlapPixel = await samplePixel(boundary, overlapPoint);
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
