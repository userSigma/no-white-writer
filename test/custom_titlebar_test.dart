import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/platform/platform_services.dart';

import 'support/fake_platform.dart';
import 'support/page_harness.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('窗口命令与拖动分离，外部状态、全屏实时更新及切换侧栏不阻塞关闭', (tester) async {
    final h = await widgetHarness(tester, width: 900);
    final platform = h.app.platform as FakePlatformServices;
    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FluentApp>(find.byType(FluentApp))
          .debugShowCheckedModeBanner,
      isFalse,
      reason: '调试标记不能覆盖右上角自绘窗口按钮',
    );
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

    final book = (await tester.runAsync(() async {
      final summary = await h.app.library.createBook('顶栏切换');
      return h.app.library.openBook(summary);
    }))!;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      NoWhiteWriterApp(
        app: h.app,
        home: workspaceShell(app: h.app, initialBook: book),
      ),
    );
    await finishIo(tester, until: () => editorReady(tester));
    await tester.tap(find.byKey(const ValueKey('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('window-close')).hitTestable(),
      findsOneWidget,
    );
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
}
