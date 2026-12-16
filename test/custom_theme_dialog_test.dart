import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/ui/settings/custom_theme_dialog.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

void main() {
  Future<void> openThemeDialog(
    WidgetTester tester,
    void Function(CustomThemeDraft?) onResult,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) {
            return Button(
              onPressed: () async {
                onResult(
                  await showDialog<CustomThemeDraft>(
                    context: context,
                    builder: (_) => const CustomThemeDialog(),
                  ),
                );
              },
              child: const Text('open'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('取消内联 RGB/HEX 输入框并展示同尺寸虚线加号按钮，支持色相环/色深/RGB实时双向联动及新建替换', (
    tester,
  ) async {
    CustomThemeDraft? result;
    await openThemeDialog(tester, (v) => result = v);

    expect(find.text('正文预览 Aa'), findsOneWidget);
    // 仅保留主题名称输入框，不再有背景/强调色两个内联 HEX 输入框。
    expect(find.byType(TextBox), findsOneWidget);

    final Finder bgAdd = find.byKey(
      const ValueKey('custom-color-add-background'),
    );
    final Finder accentAdd = find.byKey(
      const ValueKey('custom-color-add-accent'),
    );
    expect(bgAdd, findsOneWidget);
    expect(accentAdd, findsOneWidget);
    expect(tester.getSize(bgAdd), const Size(26, 26));
    expect(tester.getSize(accentAdd), const Size(26, 26));
    expect(
      find.descendant(of: bgAdd, matching: find.byIcon(FluentIcons.add)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bgAdd, matching: find.byType(CustomPaint)),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('custom-color-swatch-background')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('custom-color-swatch-accent')),
      findsNothing,
    );

    await tester.enterText(find.byType(TextBox).first, '纸色');
    await tester.pump();

    // 1. 打开背景自定义颜色对话框，校验色相环+色深滑块实时联动 RGB
    await tester.tap(bgAdd);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('color-picker-dialog')), findsOneWidget);

    final Finder wheel = find.byKey(const ValueKey('color-picker-wheel'));
    final Offset wheelCenter = tester.getCenter(wheel);
    // 向正右（Hue = 0° 红色高饱和处）点触并拖动
    await tester.dragFrom(
      wheelCenter + const Offset(60, 0),
      const Offset(20, 0),
    );
    await tester.pump();
    final TextBox rBox = tester.widget(
      find.byKey(const ValueKey('color-picker-r')),
    );
    final TextBox gBox = tester.widget(
      find.byKey(const ValueKey('color-picker-g')),
    );
    final TextBox bBox = tester.widget(
      find.byKey(const ValueKey('color-picker-b')),
    );
    expect(int.parse(rBox.controller!.text), greaterThan(200));
    expect(
      int.parse(bBox.controller!.text),
      lessThan(int.parse(rBox.controller!.text)),
    );

    // 拖动色深滑块到较深位置（偏右），检查 RGB 明显降低
    final Finder slider = find.byKey(
      const ValueKey('color-picker-depth-slider'),
    );
    final Rect sliderRect = tester.getRect(slider);
    await tester.dragFrom(
      Offset(sliderRect.left + 20, sliderRect.center.dy),
      Offset(sliderRect.width * 0.55, 0),
    );
    await tester.pump();
    expect(int.parse(rBox.controller!.text), lessThan(180));

    // 输入非法 RGB 时用 dangerColor 提示并禁用确认
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '300');
    await tester.pump();
    final Finder invalidFinder = find.text('请输入 0–255 的整数');
    expect(invalidFinder, findsOneWidget);
    final Text invalidText = tester.widget<Text>(invalidFinder);
    expect(
      invalidText.style?.color,
      dangerColor(tester.element(invalidFinder)),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('color-picker-confirm')),
          )
          .onPressed,
      isNull,
    );

    // 填写合法 RGB：170, 187, 204 (#AABBCC) -> 预览与 HEX 实时同步
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '170');
    await tester.enterText(find.byKey(const ValueKey('color-picker-g')), '187');
    await tester.enterText(find.byKey(const ValueKey('color-picker-b')), '204');
    await tester.pump();
    expect(find.text('#AABBCC'), findsOneWidget);
    final BoxDecoration firstPreview =
        tester
                .widget<Container>(
                  find.byKey(const ValueKey('color-picker-preview')),
                )
                .decoration!
            as BoxDecoration;
    expect(firstPreview.color, const Color(0xFFAABBCC));
    expect(gBox.controller!.text, '187');

    // 确认：之前没有自定义颜色 -> 新建一个自定义色格在加号前
    await tester.tap(find.byKey(const ValueKey('color-picker-confirm')));
    await tester.pumpAndSettle();
    final Finder customBg = find.byKey(
      const ValueKey('custom-color-swatch-background'),
    );
    expect(customBg, findsOneWidget);
    expect(
      tester.getTopLeft(customBg).dx,
      lessThan(tester.getTopLeft(bgAdd).dx),
    );
    final BoxDecoration customBgDecor =
        tester
                .widget<Container>(
                  find.descendant(
                    of: customBg,
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(customBgDecor.color, const Color(0xFFAABBCC));

    // 2. 再次点击背景加号并确认新 RGB -> 替换已有自定义颜色，不额外新增第二个方格
    await tester.tap(bgAdd);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '240');
    await tester.enterText(find.byKey(const ValueKey('color-picker-g')), '235');
    await tester.enterText(find.byKey(const ValueKey('color-picker-b')), '225');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-confirm')));
    await tester.pumpAndSettle();
    expect(customBg, findsOneWidget);
    final BoxDecoration replacedBgDecor =
        tester
                .widget<Container>(
                  find.descendant(
                    of: customBg,
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(replacedBgDecor.color, const Color(0xFFF0EBE1));

    // 3. 为提示颜色选择自定义颜色 (18, 52, 86 -> #123456)
    await tester.tap(accentAdd);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '18');
    await tester.enterText(find.byKey(const ValueKey('color-picker-g')), '52');
    await tester.enterText(find.byKey(const ValueKey('color-picker-b')), '86');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('custom-color-swatch-accent')),
      findsOneWidget,
    );

    // 验证整体创建返回草稿
    await tester.tap(find.text('创建并应用'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.background, 0xFFF0EBE1);
    expect(result!.accent, 0xFF123456);
    expect(result!.name, '纸色');
    expect(tester.takeException(), isNull);
  });

  testWidgets('选色器支持触屏拖动色相环和色深滑块实时更新 RGB', (tester) async {
    await openThemeDialog(tester, (_) {});
    await tester.tap(find.byKey(const ValueKey('custom-color-add-accent')));
    await tester.pumpAndSettle();

    final Finder wheel = find.byKey(const ValueKey('color-picker-wheel'));
    final TestGesture touch = await tester.startGesture(
      tester.getCenter(wheel),
      kind: PointerDeviceKind.touch,
    );
    await touch.moveBy(const Offset(0, 75));
    await tester.pump();
    await touch.up();
    await tester.pump();

    final TextBox rBox = tester.widget(
      find.byKey(const ValueKey('color-picker-r')),
    );
    final TextBox gBox = tester.widget(
      find.byKey(const ValueKey('color-picker-g')),
    );
    final TextBox bBox = tester.widget(
      find.byKey(const ValueKey('color-picker-b')),
    );
    expect(
      int.parse(gBox.controller!.text),
      greaterThan(int.parse(rBox.controller!.text)),
    );
    expect(
      int.parse(gBox.controller!.text),
      greaterThan(int.parse(bBox.controller!.text)),
    );

    // 触屏把色深滑块向左滑到极亮区，验证亮度与 RGB 同步升高
    final Rect sliderRect = tester.getRect(
      find.byKey(const ValueKey('color-picker-depth-slider')),
    );
    final TestGesture sliderTouch = await tester.startGesture(
      sliderRect.center,
      kind: PointerDeviceKind.touch,
    );
    await sliderTouch.moveTo(Offset(sliderRect.left + 8, sliderRect.center.dy));
    await tester.pump();
    await sliderTouch.up();
    await tester.pump();
    expect(int.parse(gBox.controller!.text), greaterThan(220));

    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('独立重命名对话框禁用空白名称，确认时修剪名称', (tester) async {
    String? result;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) {
            return Button(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => const RenameThemeDialog(initial: '旧主题'),
                );
              },
              child: const Text('open'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextBox), '   ');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextBox), '  新主题  ');
    await tester.pump();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(result, '新主题');
    expect(tester.takeException(), isNull);
  });

  testWidgets('编辑自定义主题对话框预填颜色与名称，空白名称禁用保存', (tester) async {
    final initial = CustomTheme(
      id: 'edit-1',
      background: 0xFF123456,
      accent: 0xFF654321,
      name: '旧自定',
    );
    CustomThemeDraft? result;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            onPressed: () async {
              result = await showDialog<CustomThemeDraft>(
                context: context,
                builder: (_) => CustomThemeDialog(initialTheme: initial),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('编辑自定义主题'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('custom-color-swatch-background')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('custom-color-swatch-accent')),
      findsOneWidget,
    );
    expect(
      tester.widget<TextBox>(find.byType(TextBox)).controller!.text,
      '旧自定',
    );

    await tester.enterText(find.byType(TextBox), '   ');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextBox), '  新自定  ');
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.name, '新自定');
    expect(result!.background, 0xFF123456);
    expect(result!.accent, 0xFF654321);
    expect(tester.takeException(), isNull);
  });
}
