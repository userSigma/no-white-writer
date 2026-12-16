import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/state/settings_controller.dart';
import 'package:no_white_writer/ui/settings/custom_theme_section.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/widget_harness.dart';

void main() {
  testWidgets('主题分区协调模态状态并创建后应用自定义主题', (tester) async {
    final h = await widgetHarness(tester);
    final modalChanges = <bool>[];
    String? notice;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: CustomThemeSection(
            settings: h.app.settings,
            blocked: false,
            onModalChanged: modalChanges.add,
            notice: (text, {error = false}) => notice = text,
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('theme-card-system')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-light')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-card-dark')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-card-light')));
    await tester.pumpAndSettle();
    expect(h.app.settings.themeMode, 'light');
    final lightCard = find.byKey(const ValueKey('theme-card-light'));
    expect(
      find.descendant(
        of: lightCard,
        matching: find.byIcon(FluentIcons.check_mark),
      ),
      findsOneWidget,
    );

    final lightDecor =
        tester
                .widget<AnimatedContainer>(
                  find
                      .descendant(
                        of: find.byKey(const ValueKey('theme-card-light')),
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect((lightDecor.border! as Border).top.color, AppThemeData.light.accent);
    expect((lightDecor.border! as Border).top.width, 1.5);

    await tester.tap(find.byKey(const ValueKey('settings-theme-create')));
    await tester.pumpAndSettle();
    expect(modalChanges, [true]);
    expect(find.text('正文预览 Aa'), findsOneWidget);

    await tester.enterText(find.byType(TextBox).at(0), '纸色');
    await tester.tap(find.text('创建并应用'));
    await tester.pumpAndSettle();

    expect(modalChanges, [true, false]);
    expect(h.app.settings.settings.customThemes, hasLength(1));
    final theme = h.app.settings.settings.customThemes.single;
    expect(theme.name, '纸色');
    expect(h.app.settings.themeMode, 'custom:${theme.id}');
    final customCardFinder = find.byKey(
      ValueKey('theme-card-custom-${theme.id}'),
    );
    expect(customCardFinder, findsOneWidget);
    expect(
      find.descendant(
        of: customCardFinder,
        matching: find.byIcon(FluentIcons.check_mark),
      ),
      findsNothing,
      reason: '自定义主题选中后不再显示对号',
    );
    expect(
      tester.getSize(customCardFinder),
      tester.getSize(lightCard),
      reason: '自定义主题卡片尺寸应与默认主题一致',
    );
    final customDecor =
        tester
                .widget<AnimatedContainer>(
                  find
                      .descendant(
                        of: customCardFinder,
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(
      (customDecor.border! as Border).top.width,
      (lightDecor.border! as Border).top.width,
    );
    expect(customDecor.borderRadius, lightDecor.borderRadius);
    expect(notice, contains('纸色'));
    expect(tester.takeException(), isNull);

    var extra = 1;
    while (h.app.settings.settings.customThemes.length <
        SettingsController.customThemeLimit) {
      h.app.settings.settings.customThemes.add(
        CustomTheme(
          id: 'limit-${extra++}',
          background: 0xFFFAF9F5,
          accent: 0xFF006D87,
          name: '更多主题 $extra',
        ),
      );
    }
    h.app.settings.setThemeMode('system');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-theme-create')), findsNothing);
    await finishWidget(tester, h);
  });

  testWidgets('主题色卡与新建卡片支持键盘聚焦激活，自定义操作暴露独立语义与提示', (tester) async {
    final h = await widgetHarness(tester);
    final custom = CustomTheme(
      id: 'focus-custom',
      background: 0xFFF6F1E7,
      accent: 0xFF006D87,
      name: '竹青纸色',
    );
    h.app.settings.settings.customThemes.add(custom);
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: CustomThemeSection(
            settings: h.app.settings,
            blocked: false,
            onModalChanged: (_) {},
            notice: (_, {error = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final darkCard = find.byKey(const ValueKey('theme-card-dark'));
    final darkFocus = tester.widget<Focus>(
      find.descendant(of: darkCard, matching: find.byType(Focus)).first,
    );
    darkFocus.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    expect(darkFocus.focusNode!.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(h.app.settings.themeMode, 'dark');

    final lightCard = find.byKey(const ValueKey('theme-card-light'));
    final lightFocus = tester.widget<Focus>(
      find.descendant(of: lightCard, matching: find.byType(Focus)).first,
    );
    lightFocus.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(h.app.settings.themeMode, 'light');

    final customCard = find.byKey(ValueKey('theme-card-custom-${custom.id}'));
    final customFocus = tester.widget<Focus>(
      find.descendant(of: customCard, matching: find.byType(Focus)).first,
    );
    customFocus.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    final actionOpacity = tester.widget<AnimatedOpacity>(
      find
          .descendant(of: customCard, matching: find.byType(AnimatedOpacity))
          .first,
    );
    expect(actionOpacity.opacity, 1);

    final menuBtn = find.byKey(ValueKey('custom-theme-menu-${custom.id}'));
    expect(menuBtn.hitTestable(), findsOneWidget);
    expect(find.byTooltip('主题选项'), findsOneWidget);

    final cardSemantics = find.descendant(
      of: customCard,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == custom.name,
      ),
    );
    expect(cardSemantics, findsOneWidget);
    expect(
      find.descendant(of: cardSemantics, matching: menuBtn),
      findsNothing,
      reason: '自定义三点选项按钮不能与外层色卡点击合并为同一按钮语义',
    );

    await tester.tap(menuBtn);
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('编辑自定义主题'), findsOneWidget);
    await tester.enterText(find.byType(TextBox).first, '松烟纸色');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(h.app.settings.settings.customThemes.single.name, '松烟纸色');

    await tester.tap(menuBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(h.app.settings.settings.customThemes, isEmpty);

    final createCard = find.byKey(const ValueKey('settings-theme-create'));
    final createFocus = tester.widget<Focus>(
      find.descendant(of: createCard, matching: find.byType(Focus)).first,
    );
    createFocus.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await finishWidget(tester, h);
  });

  testWidgets('右键自定义主题卡片弹出选项菜单，默认主题右键不弹菜单', (tester) async {
    final h = await widgetHarness(tester);
    final custom = CustomTheme(
      id: 'rc-custom',
      background: 0xFFF6F1E7,
      accent: 0xFF006D87,
      name: '右键自定',
    );
    h.app.settings.settings.customThemes.add(custom);
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: CustomThemeSection(
            settings: h.app.settings,
            blocked: false,
            onModalChanged: (_) {},
            notice: (_, {error = false}) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认主题卡片右键不弹出选项菜单。
    final lightGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('theme-card-light'))),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await lightGesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsNothing);

    // 自定义主题卡片右键弹出包含编辑与删除的选项菜单，并可执行编辑。
    final customGesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('theme-card-custom-${custom.id}'))),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await customGesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('context-menu')), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('编辑自定义主题'), findsOneWidget);
    await tester.enterText(find.byType(TextBox).first, '右键改名');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(h.app.settings.settings.customThemes.single.name, '右键改名');

    await finishWidget(tester, h);
  });
}
