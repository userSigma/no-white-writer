import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/platform/platform_services.dart';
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
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('window-close')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-done')));
    await finishIo(
      tester,
      until: () =>
          find.byKey(const ValueKey('settings-menu')).evaluate().isEmpty,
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
      final handle = find.byKey(const ValueKey('sidebar-edge-handle'));
      expect(handle, findsOneWidget);
      expect(find.descendant(of: bar, matching: handle), findsNothing);
      final status = find.byKey(const ValueKey('editor-save-status'));
      expect(find.descendant(of: bar, matching: status), findsNothing);
      expect(status, width >= 1200 ? findsOneWidget : findsNothing);
      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('window-title-bar')), findsOneWidget);
      expect(status, width >= 1200 ? findsNothing : findsOneWidget);
      expect(
        find.byKey(const ValueKey('editor-save-status'), skipOffstage: false),
        findsOneWidget,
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
}
