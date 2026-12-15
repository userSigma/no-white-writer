import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/i18n/i18n.dart';
import 'package:no_white_writer/core/models.dart';
import 'package:no_white_writer/state/settings_controller.dart';
import 'package:no_white_writer/ui/settings/custom_theme_section.dart';
import 'package:no_white_writer/ui/theme/tokens.dart';

import 'support/page_harness.dart';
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
    await tester.tap(find.byKey(const ValueKey('custom-color-add-background')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '170');
    await tester.enterText(find.byKey(const ValueKey('color-picker-g')), '187');
    await tester.enterText(find.byKey(const ValueKey('color-picker-b')), '204');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-confirm')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('custom-color-add-accent')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('color-picker-r')), '18');
    await tester.enterText(find.byKey(const ValueKey('color-picker-g')), '52');
    await tester.enterText(find.byKey(const ValueKey('color-picker-b')), '86');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-picker-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('创建并应用'));
    await tester.pumpAndSettle();

    expect(modalChanges, [true, false]);
    expect(h.app.settings.settings.customThemes, hasLength(1));
    final theme = h.app.settings.settings.customThemes.single;
    expect(theme.name, '纸色');
    expect(theme.background, 0xFFAABBCC);
    expect(theme.accent, 0xFF123456);
    expect(h.app.settings.themeMode, 'custom:${theme.id}');
    expect(
      find.byKey(ValueKey('theme-card-custom-${theme.id}')),
      findsOneWidget,
    );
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

  for (final size in [const Size(360, 640), const Size(600, 480)]) {
    for (final language in ['zh-CN', 'en']) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
          '主题管理窄双栏 ${size.width.toInt()}x${size.height.toInt()} $language ${scale}x',
          (tester) async {
            final h = await widgetHarness(
              tester,
              width: size.width,
              height: size.height,
            );
            expect(h.app.i18n.setLanguage(language), isTrue);
            h.app.settings.setLanguage(language);
            final themes = [
              for (var index = 1; index <= 4; index++)
                CustomTheme(
                  id: 'existing-theme-$index',
                  background: 0xFFF6F1E7,
                  accent: 0xFF356858,
                  name: language == 'en'
                      ? 'Custom reading theme with paper and pine colors $index'
                      : '纸色与松绿的长名称自定义主题在窄双栏中仍然完整换行并保持清晰可读 $index',
                ),
            ];
            h.app.settings.settings.customThemes.addAll(themes);
            await tester.pumpWidget(
              FluentApp(
                locale: localeOfLanguageCode(language),
                localizationsDelegates:
                    FluentLocalizations.localizationsDelegates,
                supportedLocales: FluentLocalizations.supportedLocales,
                builder: (context, child) => I18nScope(
                  controller: h.app.i18n,
                  languageCode: language,
                  child: MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
                ),
                home: ScaffoldPage(
                  content: Align(
                    alignment: Alignment.topLeft,
                    child: settingsMenuButton(app: h.app),
                  ),
                ),
              ),
            );
            await tester.tap(find.byKey(const ValueKey('settings-button')));
            await finishIo(
              tester,
              until: () => find
                  .byKey(const ValueKey('settings-menu'))
                  .evaluate()
                  .isNotEmpty,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final content = find.byKey(
              const ValueKey('settings-category-content'),
            );
            final navigation = find.byKey(
              const ValueKey('settings-categories'),
            );
            expect(
              tester.getRect(navigation).right,
              lessThan(tester.getRect(content).left),
            );
            expect(tester.takeException(), isNull, reason: '展开已有主题色卡网格');

            for (final theme in themes) {
              final label = find.descendant(
                of: find.byType(CustomThemeSection),
                matching: find.text(theme.name),
              );
              expect(label, findsOneWidget);
              await tester.ensureVisible(label);
              await tester.pumpAndSettle();
              expect(label.hitTestable(), findsOneWidget);
              final paragraph = tester.renderObject<RenderParagraph>(label);
              expect(paragraph.didExceedMaxLines, isFalse);
              final lines = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: theme.name.length),
              );
              expect(lines.length, greaterThan(1), reason: '长主题名称应完整换行');
              // Line selections include trailing spaces beyond the wrap edge;
              // check the visible glyphs rather than those whitespace boxes.
              for (var offset = 0; offset < theme.name.length; offset++) {
                if (theme.name[offset].trim().isEmpty) continue;
                final glyphs = paragraph.getBoxesForSelection(
                  TextSelection(baseOffset: offset, extentOffset: offset + 1),
                );
                expect(glyphs, isNotEmpty);
                for (final glyph in glyphs) {
                  expect(glyph.left, greaterThanOrEqualTo(-0.01));
                  expect(
                    glyph.right,
                    lessThanOrEqualTo(paragraph.size.width + 0.01),
                  );
                }
              }
              final nameBounds = tester.getRect(label);
              final contentBounds = tester.getRect(content);
              expect(nameBounds.left, greaterThanOrEqualTo(contentBounds.left));
              expect(nameBounds.right, lessThanOrEqualTo(contentBounds.right));
              for (final action in ['rename', 'delete']) {
                final bounds = tester.getRect(
                  find.byKey(ValueKey('custom-theme-$action-${theme.id}')),
                );
                expect(bounds.top, greaterThanOrEqualTo(nameBounds.bottom));
                expect(bounds.left, greaterThanOrEqualTo(contentBounds.left));
                expect(bounds.right, lessThanOrEqualTo(contentBounds.right));
              }
              expect(tester.takeException(), isNull);
            }

            final theme = themes.last;
            final rename = find.byKey(
              ValueKey('custom-theme-rename-${theme.id}'),
            );
            await tester.ensureVisible(rename);
            await tester.pumpAndSettle();
            expect(rename.hitTestable(), findsOneWidget);
            await tester.tap(rename);
            await tester.pumpAndSettle();
            expect(find.byType(TextBox), findsOneWidget);
            expect(tester.takeException(), isNull);
            final renamed = language == 'en' ? 'Pine' : '松绿';
            await tester.enterText(find.byType(TextBox), renamed);
            await tester.tap(
              find.widgetWithText(
                FilledButton,
                h.app.i18n.translate('common.confirm'),
              ),
            );
            await tester.pumpAndSettle();
            expect(h.app.settings.settings.customThemes.last.name, renamed);
            expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
            expect(tester.takeException(), isNull);

            final delete = find.byKey(
              ValueKey('custom-theme-delete-${theme.id}'),
            );
            await tester.ensureVisible(delete);
            await tester.pumpAndSettle();
            expect(delete.hitTestable(), findsOneWidget);
            await tester.tap(delete);
            await tester.pumpAndSettle();
            final confirmDelete = find.widgetWithText(
              FilledButton,
              h.app.i18n.translate('common.delete'),
            );
            expect(confirmDelete.hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(confirmDelete);
            await tester.pumpAndSettle();
            expect(h.app.settings.settings.customThemes, hasLength(3));
            expect(
              h.app.settings.settings.customThemes.any(
                (item) => item.id == theme.id,
              ),
              isFalse,
            );
            expect(find.byKey(const ValueKey('settings-menu')), findsOneWidget);
            expect(tester.takeException(), isNull);
            await finishWidget(tester, h);
          },
        );
      }
    }
  }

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

    final renameBtn = find.byKey(ValueKey('custom-theme-rename-${custom.id}'));
    final deleteBtn = find.byKey(ValueKey('custom-theme-delete-${custom.id}'));
    expect(renameBtn.hitTestable(), findsOneWidget);
    expect(deleteBtn.hitTestable(), findsOneWidget);
    expect(find.byTooltip('重命名'), findsOneWidget);
    expect(find.byTooltip('删除'), findsOneWidget);

    final cardSemantics = find.descendant(
      of: customCard,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == custom.name,
      ),
    );
    expect(cardSemantics, findsOneWidget);
    expect(
      find.descendant(of: cardSemantics, matching: renameBtn),
      findsNothing,
      reason: '自定义重命名/删除操作不能与外层色卡点击合并为同一按钮语义',
    );
    expect(
      find.descendant(of: cardSemantics, matching: deleteBtn),
      findsNothing,
    );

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
}
