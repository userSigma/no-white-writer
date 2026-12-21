import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:no_white_writer/app.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/editor_page.dart';
import 'package:no_white_writer/ui/shelf_page.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/app_harness.dart';
import 'support/fake_platform.dart';
import 'support/widget_harness.dart';

Future<AppHarness> _mobileHarness(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  final AppHarness h = await widgetHarness(
    tester,
    width: width,
    height: height,
  );
  final FakePlatformServices platform = h.app.platform as FakePlatformServices;
  platform
    ..isMobile = true
    ..supportsCustomTitleBar = false;
  return h;
}

void main() {
  for (final Size size in const <Size>[Size(390, 844), Size(360, 800)]) {
    testWidgets(
      '书架在 ${size.width.toInt()}x${size.height.toInt()} 紧凑视口隐藏顶栏与标签栏、双列网格无溢出且返回键先收起搜索',
      (WidgetTester tester) async {
        final AppHarness h = await _mobileHarness(
          tester,
          width: size.width,
          height: size.height,
        );
        final List<BookSummary> created = (await tester.runAsync(() async {
          return <BookSummary>[
            await h.app.library.createBook('长安第一卷'),
            await h.app.library.createBook('雪夜归途'),
            await h.app.library.createBook('星海浮沉'),
          ];
        }))!;

        await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
        await finishIo(
          tester,
          until: () => find.text('长安第一卷').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('window-title-bar')), findsNothing);
        expect(find.byKey(const ValueKey('window-tab-strip')), findsNothing);
        expect(find.byType(ShelfPage), findsOneWidget);

        // 紧凑页框全铺画布（无桌面 6px 边距）
        final Rect frameRect = tester.getRect(
          find.byKey(const ValueKey('app-page-frame')),
        );
        expect(frameRect.left, 0);
        expect(frameRect.top, 0);
        expect(frameRect.right, closeTo(size.width, 0.5));
        expect(frameRect.bottom, closeTo(size.height, 0.5));

        // 2 列书卡网格无水平溢出，按展示顺序第 1、2 张同行，第 3 张换行
        final List<Rect> cardRects = h.app.library.books
            .map(
              (BookSummary b) =>
                  tester.getRect(find.byKey(ValueKey('book-cover-${b.id}'))),
            )
            .toList();
        expect(cardRects.length, created.length);
        for (final Rect rect in cardRects) {
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
        // 前两张并排同一行，第三张在第二行
        expect((cardRects[0].top - cardRects[1].top).abs(), lessThan(1.0));
        expect(cardRects[1].left, greaterThan(cardRects[0].right));
        expect(cardRects[2].top, greaterThan(cardRects[0].bottom));

        // 关键操作按钮保持可用
        expect(
          find.byKey(const ValueKey('shelf-search-button')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shelf-sort')), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-button')), findsOneWidget);
        expect(find.byKey(const ValueKey('shelf-create')), findsOneWidget);

        // 点击搜索切换：展开后空查询再点一次应干净收起（含鼠标 TapOutside 路径下验证 TextFieldTapRegion）
        await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
        await tester.pumpAndSettle();
        final Finder searchBox = find.byKey(const ValueKey('shelf-search'));
        expect(searchBox, findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('shelf-search-button')),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shelf-search')), findsNothing);

        // 再次展开并输入过滤
        await tester.tap(find.byKey(const ValueKey('shelf-search-button')));
        await tester.pumpAndSettle();
        expect(searchBox, findsOneWidget);

        await tester.enterText(searchBox, '长安');
        await tester.pumpAndSettle();
        expect(find.text('长安第一卷'), findsOneWidget);
        expect(find.text('雪夜归途'), findsNothing);
        expect(
          find.byKey(const ValueKey('shelf-search-clear')),
          findsOneWidget,
        );

        // 系统返回键先清空并收起搜索，仍停留在书架页
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shelf-search')), findsNothing);
        expect(find.text('长安第一卷'), findsOneWidget);
        expect(find.text('雪夜归途'), findsOneWidget);
        expect(find.byType(ShelfPage), findsOneWidget);
        expect(tester.takeException(), isNull);

        await finishWidget(tester, h);
      },
    );
  }

  testWidgets('打开作品进入移动端编辑器：顶栏完整、无溢出、正文水平边距 20px 且返回按钮可回书架', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    await tester.runAsync(() => h.app.library.createBook('山河故人'));

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('山河故人').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('山河故人').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(EditorPage), findsOneWidget);
    expect(find.byKey(const ValueKey('window-title-bar')), findsNothing);
    expect(find.byKey(const ValueKey('window-tab-strip')), findsNothing);
    expect(find.byKey(const ValueKey('mobile-editor-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobile-editor-catalog')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('editor-compact-status')), findsNothing);

    // 正文水平边距 20.0
    final Rect titleRect = tester.getRect(
      find.byKey(const ValueKey('chapter-title')),
    );
    expect(titleRect.left, closeTo(20.0, 0.5));
    expect(titleRect.right, closeTo(390.0 - 20.0, 0.5));

    // 点击移动端返回按钮回到书架
    await tester.tap(find.byKey(const ValueKey('mobile-editor-back')));
    await finishIo(
      tester,
      until: () => find.byType(ShelfPage).evaluate().isNotEmpty,
    );
    expect(find.byType(EditorPage), findsNothing);
    expect(find.byType(ShelfPage), findsOneWidget);

    await finishWidget(tester, h);
  });

  testWidgets('紧凑编辑器目录使用浮层抽屉：画布保持 left==0、遮罩出现且点击遮罩收起抽屉', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    await tester.runAsync(() => h.app.library.createBook('抽屉测试'));

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('抽屉测试').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('抽屉测试').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('mobile-sidebar-scrim')), findsNothing);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

    // 打开抽屉前聚焦正文输入框，打开抽屉后正文应失去焦点（ExcludeFocus 收起软键盘并防背后泄漏输入）
    final Finder bodyField = find.byKey(const ValueKey('chapter-body'));
    await tester.tap(bodyField);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(bodyField).focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('mobile-sidebar-scrim')), findsOneWidget);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    expect(tester.widget<TextField>(bodyField).focusNode!.hasFocus, isFalse);

    // 正文画布不被挤右，保持 left == 0
    final Rect canvasRect = tester.getRect(
      find.byKey(const ValueKey('writing-canvas-layer')),
    );
    expect(canvasRect.left, closeTo(0.0, 0.1));

    // 抽屉宽度 <= min(300, width * 0.82)
    final Rect paneRect = tester.getRect(
      find.byKey(const ValueKey('chapter-pane-frame')),
    );
    expect(paneRect.width, closeTo(math.min(300.0, 390.0 * 0.82), 0.5));

    // 点击右侧遮罩露出的区域关闭抽屉
    await tester.tapAt(const Offset(360, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-sidebar-scrim')), findsNothing);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(tester.takeException(), isNull);

    // 移动模式下点击遮罩先退出移动模式、不遗留隐藏移动态，再点遮罩收起抽屉，随后返回键直接回书架
    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();
    final String volumeId = h.app.editor.book!.volumes.first.id;
    await tester.tap(find.byKey(ValueKey('volume-menu-$volumeId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动'));
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsOneWidget);

    await tester.tapAt(const Offset(360, 400));
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsNothing);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    await tester.tapAt(const Offset(360, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(find.byKey(const ValueKey('mobile-sidebar-scrim')), findsNothing);

    await tester.binding.handlePopRoute();
    await finishIo(
      tester,
      until: () => find.byType(ShelfPage).evaluate().isNotEmpty,
    );
    expect(find.byType(ShelfPage), findsOneWidget);
    expect(find.byType(EditorPage), findsNothing);

    await finishWidget(tester, h);
  });

  testWidgets('紧凑模式下在抽屉中点选章节会自动关闭抽屉并切换正文', (WidgetTester tester) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    late Volume volume;
    late ChapterMeta secondChapter;
    await tester.runAsync(() async {
      final BookSummary s = await h.app.library.createBook('选章自动收起');
      final BookIndex loaded = await h.app.library.openBook(s);
      volume = loaded.volumes.first;
      secondChapter = await h.app.library.structure.appendChapter(
        loaded,
        volume,
        title: '第二章',
      );
    });

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('选章自动收起').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('选章自动收起').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    // 打开抽屉
    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    // 展开卷并点选第二章
    await tester.tap(find.byKey(ValueKey('toggle-volume-${volume.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('select-chapter-${secondChapter.id}')),
    );
    await finishIo(
      tester,
      until: () =>
          h.app.editor.chapter?.id == secondChapter.id && editorReady(tester),
    );
    await tester.pumpAndSettle();

    expect(h.app.editor.chapter?.id, secondChapter.id);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);
    expect(find.byKey(const ValueKey('mobile-sidebar-scrim')), findsNothing);

    // 移动模式下点选章节行不应关闭抽屉（避免遗留隐藏移动态）
    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('chapter-menu-${secondChapter.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动'));
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('select-chapter-${volume.chapters.first.id}')),
    );
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsOneWidget);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    await finishWidget(tester, h);
  });

  testWidgets('Android 系统返回优先级：移动模式先退出移动、抽屉展开先收起抽屉、抽屉关闭则保存并返回书架', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    late Volume volume;
    await tester.runAsync(() async {
      final BookSummary s = await h.app.library.createBook('返回栈测试');
      final BookIndex loaded = await h.app.library.openBook(s);
      volume = loaded.volumes.first;
    });

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('返回栈测试').evaluate().isNotEmpty,
    );

    await tester.tap(find.text('返回栈测试').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    // 输入正文内容以验证返回时落盘
    await tester.enterText(
      find.byKey(const ValueKey('chapter-body')),
      '返回前自动保存的正文内容',
    );
    await tester.pump();

    // 1. 打开抽屉并进入卷移动模式 -> 第一次返回退出移动模式，抽屉仍保持展开
    await tester.tap(find.byKey(const ValueKey('mobile-editor-catalog')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('volume-menu-${volume.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动'));
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('完成移动'), findsNothing);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsOneWidget);
    expect(find.byType(EditorPage), findsOneWidget);

    // 2. 抽屉展开时再按系统返回 -> 关闭抽屉，仍留在编辑器
    await tester.binding.handlePopRoute();
    await finishIo(tester);
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    expect(find.byKey(const ValueKey('chapter-pane-frame')), findsNothing);

    // 3. 抽屉已关闭时再按系统返回 -> 保存并返回书架
    await tester.binding.handlePopRoute();
    await finishIo(
      tester,
      until: () => find.byType(ShelfPage).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsNothing);
    expect(find.byType(ShelfPage), findsOneWidget);

    // 验证已保存回磁盘
    final BookIndex reopened = (await tester.runAsync(() async {
      final BookSummary summary = h.app.library.books.first;
      return h.app.library.openBook(summary);
    }))!;
    final String? savedBody = await tester.runAsync<String?>(
      () => h.app.chapterStore.readText(
        reopened.id,
        reopened.volumes.first.id,
        reopened.volumes.first.chapters.first.id,
      ),
    );
    expect(savedBody, '返回前自动保存的正文内容');

    await finishWidget(tester, h);
  });

  testWidgets('系统栏样式 AnnotatedRegion<SystemUiOverlayStyle> 随浅色/深色主题自动切换', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 390, height: 844);
    h.app.settings.setThemeMode('light');

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await tester.pumpAndSettle();

    AnnotatedRegion<SystemUiOverlayStyle> region = tester.widget(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarColor, Colors.transparent);
    expect(region.value.statusBarIconBrightness, Brightness.dark);
    expect(region.value.statusBarBrightness, Brightness.light);
    expect(
      region.value.systemNavigationBarColor,
      AppThemeData.light.background,
    );
    expect(region.value.systemNavigationBarIconBrightness, Brightness.dark);

    h.app.settings.setThemeMode('dark');
    await tester.pumpAndSettle();

    region = tester.widget(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarColor, Colors.transparent);
    expect(region.value.statusBarIconBrightness, Brightness.light);
    expect(region.value.statusBarBrightness, Brightness.dark);
    expect(region.value.systemNavigationBarColor, AppThemeData.dark.background);
    expect(region.value.systemNavigationBarIconBrightness, Brightness.light);

    await finishWidget(tester, h);
  });

  testWidgets('Android 横屏 (844x390) 工作区外壳遵守 SafeArea、零溢出且弹出软键盘时释放底部安全区无双倍留白', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await _mobileHarness(tester, width: 844, height: 390);
    await tester.runAsync(() => h.app.library.createBook('横屏安全区'));

    const FakeViewPadding systemPadding = FakeViewPadding(
      top: 28,
      left: 44,
      right: 44,
      bottom: 20,
    );
    tester.view.viewPadding = systemPadding;
    tester.view.padding = systemPadding;
    addTearDown(() {
      tester.view.resetViewPadding();
      tester.view.resetPadding();
    });

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('横屏安全区').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Finder titleBarFinder = find.byKey(
      const ValueKey('window-title-bar'),
    );
    expect(titleBarFinder, findsOneWidget);
    final Rect shelfTitleBarRect = tester.getRect(titleBarFinder);
    expect(shelfTitleBarRect.top, greaterThanOrEqualTo(28.0));
    expect(shelfTitleBarRect.left, greaterThanOrEqualTo(44.0));
    expect(shelfTitleBarRect.right, lessThanOrEqualTo(844.0 - 44.0));

    // 进入编辑器并验证键盘收起态的顶部/左右/底部安全区
    await tester.tap(find.text('横屏安全区').first);
    await finishIo(tester, until: () => editorReady(tester));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(EditorPage), findsOneWidget);
    final Rect editorTitleBarRect = tester.getRect(titleBarFinder);
    expect(editorTitleBarRect.top, greaterThanOrEqualTo(28.0));
    expect(editorTitleBarRect.left, greaterThanOrEqualTo(44.0));
    expect(editorTitleBarRect.right, lessThanOrEqualTo(844.0 - 44.0));
    expect(find.byKey(const ValueKey('editor-keyboard-toolbar')), findsNothing);
    final Rect closedFrameRect = tester.getRect(
      find.byKey(const ValueKey('app-page-frame')),
    );
    expect(closedFrameRect.bottom, lessThanOrEqualTo(390.0 - 20.0));

    // 弹出 180px 软键盘（保留 padding.bottom = 20 以明确验证底部 SafeArea 已被释放而非叠加）
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Rect keyboardTitleBarRect = tester.getRect(titleBarFinder);
    expect(keyboardTitleBarRect.top, greaterThanOrEqualTo(28.0));
    expect(keyboardTitleBarRect.left, greaterThanOrEqualTo(44.0));
    expect(keyboardTitleBarRect.right, lessThanOrEqualTo(844.0 - 44.0));

    final Finder toolbarFinder = find.byKey(
      const ValueKey('editor-keyboard-toolbar'),
    );
    expect(toolbarFinder, findsOneWidget);
    final Rect toolbarRect = tester.getRect(toolbarFinder);
    // 底部 SafeArea 释放后，快捷条应紧贴键盘顶部（390 - 180 = 210），无 20px 双倍底部留白
    expect(toolbarRect.bottom, closeTo(390.0 - 180.0, 0.5));
    expect(toolbarRect.left, greaterThanOrEqualTo(44.0));
    expect(toolbarRect.right, lessThanOrEqualTo(844.0 - 44.0));

    await finishWidget(tester, h);
  });

  testWidgets('宽屏 1280x820 桌面视口保持 window-title-bar 与 window-tab-strip 不变', (
    WidgetTester tester,
  ) async {
    final AppHarness h = await widgetHarness(tester, width: 1280, height: 820);
    await tester.runAsync(() => h.app.library.createBook('桌面端回归'));

    await tester.pumpWidget(NoWhiteWriterApp(app: h.app));
    await finishIo(
      tester,
      until: () => find.text('桌面端回归').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('window-title-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('window-tab-strip')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-home')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await finishWidget(tester, h);
  });
}
