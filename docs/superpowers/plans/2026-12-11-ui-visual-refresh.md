# 0.3.5 现代温润书卷风 UI 视觉重塑实施计划 (UI Visual Refresh Implementation Plan)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 按照已归档的 [0.3.5 现代温润书卷风 UI 视觉设计规范](../specs/2026-12-11-ui-visual-refresh-design.md)，在 `feature/ui-visual-refresh` 分支（版本 `0.3.5+1`）上分 5 个可独立验证的阶段完成全应用视觉与排版升级，同时 100% 保持现有本地存储格式、输入法组词守卫、自动保存与导出可靠性不变。

**Architecture:** 在不引入新运行时第三方包、不破坏页面显式依赖边界（禁止向 UI 层传入 `AppContext`）的前提下，自底向上推进：**阶段一**重构 `AppColors` / `AppThemeData`（软翠 `#006D87`、法翠 `#108B96`、暖纸与缁墨/螺青三层表面、三级文字明度、6 款青绿传统色书脊）并接入内置 `HarmonyOS Sans SC`；**阶段二**升级 `40px` 画布连通式多标签顶栏；**阶段三**重塑 `1180px` 居中画廊书架、常驻圆角胶囊搜索与左直右圆微拟物书册卡片；**阶段四**将编辑页升级为宽屏并排推开（Push）异色无阴影目录栏、左上角静谧开关、三段圆角目录树与一体流动长卷文楷稿纸；**阶段五**落地清朗细线设置浮窗、可视化主题色卡网格、描边右键菜单及全量门禁回归。

**Tech Stack:** Flutter 3.50.2 / Dart ^3.14.2, `fluent_ui` ^4.17.0, `material_ui` ^1.8.0, `window_manager` ^0.5.2, `flutter_test`, 内置字体 `LXGWWenKaiGB` + `HarmonyOSSansSC`。

---

## 文件职责与变更全景图（File Structure Map）

### 阶段一：色彩体系与字体资产（Foundation）
- **Modify** `lib/ui/theme/tokens.dart`：定义软翠/法翠品牌色、浅/深三层表面色（暖纸 `#F2F0EA/#FAF9F5/#FFFFFF`、缁色 `#181515`/螺青 `#292A2F`/浮层 `#33353C`）、三级文字色、语义状态色（法翠/栀子琥珀/朱膘红）、6 款青绿山水书脊色板及便捷访问函数（新增 `troughSurfaceColor`、`hintTextColor`、`dangerColor`）。
- **Modify** `lib/ui/theme/app_theme.dart`：升级 `AppThemeData.light` / `AppThemeData.dark` 及自定义主题派生逻辑，提供 `troughSurface`、`hintText`、法翠/软翠 `AccentColor` 色板，保持自定义灰阶矩阵可读性。
- **Modify** `lib/main.dart` 与 `lib/ui/settings/custom_theme_dialog.dart`：将旧 `AppColors.cinnabar` 默认引用切换至 `AppColors.ruanCui` / 新表面常量。
- **Modify** `lib/core/i18n/builtin_packs.dart`：内置主题名更新为 `'浅色'` / `'深色'`（`'Light'` / `'Dark'`），补充侧栏切换与空状态词条。
- **Create** `assets/fonts/HarmonyOS_Sans_SC_Regular.ttf`、`assets/fonts/HarmonyOS_Sans_SC_Medium.ttf`、`assets/fonts/HarmonyOS_Sans_SC_Bold.ttf`、`assets/fonts/LICENSE-HarmonyOS-Sans.txt`（自仓库根目录临时解压的 `HarmonyOS Sans/HarmonyOS_Sans_SC/` 提取后清理临时目录）。
- **Modify** `pubspec.yaml`、`lib/ui/theme/app_font.dart`、`README.md`：注册 `HarmonyOSSansSC` 多字重字体族，声明 `kSystemUiFontFamily = 'HarmonyOSSansSC'` 与 `kLiteraryFontFamily = 'LXGWWenKaiGB'`。
- **Test** `test/theme_contrast_test.dart`、`test/monochrome_test.dart`、`test/ui_font_test.dart`。

### 阶段二：40px 画布连通式顶栏与标签栏（Window Chrome）
- **Modify** `lib/ui/window_title_bar.dart`：`windowTitleBarHeight` 升至 `40`，窗口关闭按钮悬停/按压改用朱膘红语义色。
- **Modify** `lib/ui/window_tab_strip.dart`：实现顶部 `6px` 留空、上圆角 `8px`、底部直通压盖分割线的画布连通式激活页签；移除左侧 `3px` 竖条；非激活标签常态隐藏关闭叉号（悬停/激活显现）；左侧固定主页标签改为紧凑「书架图标 + 书架」连通页签。
- **Test** `test/tabbed_workspace_test.dart`、`test/custom_titlebar_test.dart`、`test/titlebar_close_test.dart`。

### 阶段三：居中画廊书架与微拟物青绿书封（Shelf & Book Cards）
- **Modify** `lib/ui/shelf_page.dart`：收敛至 `maxWidth: 1180px` 居中容器并移除满宽横线；移除 `OverlayPortal` 补丁式浮动搜索与滚轮误关逻辑，改为常驻 `210px` 圆角细描边胶囊搜索框；右上角 `shelf-create` 升级为软翠实底 `+ 新建作品` 主按钮；移除末尾粗虚线新建大卡并提供 0 作品居中书卷空状态；重绘左 `3px` 右 `9px` 书册卡片、`9px` 窄书脊 + `1px` 书槽折痕、`17px` 文楷书名、两行精简统计及“仅键盘导航聚焦描边”。
- **Test** `test/shelf_layout_feedback_test.dart`、`test/shelf_review_feedback_test.dart`。

### 阶段四：宽屏推开式异色目录栏与一体流动长卷稿纸（Editor & Catalog）
- **Create** `lib/ui/sidebar_toggle_button.dart` & **Delete** `lib/ui/sidebar_edge_handle.dart`：以画布左上角 `12px` 静谧 `side_panel` 折叠图标按钮（`ValueKey('sidebar-toggle')`，点击不抢夺 IME 焦点）替换原右缘居中 `4×36px` 小竖条。
- **Modify** `lib/ui/editor_page.dart`：宽屏（`≥ 1200px`）改为 `264px` 底槽色无阴影并排推开（Push）分栏，使右侧 `760px` 稿纸在剩余画布内真居中（窄窗 `< 1200px` 保持 L2 浮层抽屉 + 轻遮罩）；补充 `Ctrl+\` 侧栏快捷键；正文区升级为一体连续滚动 `SingleChildScrollView`（`52px` 天头 → `14px` 文楷章号 → `26px` 文楷大标题 → `32px` 纯留白无分割线 → 文楷正文 + `35%` 视口高度可点击底部缓冲留白，`1.6px` 法翠光标，`Tertiary` 占位词）。
- **Modify** `lib/ui/chapter_pane.dart`：改为固定顶栏（书名/统计/`+` 新建卷 `add-volume`/`…` 菜单 + 底细线）、中间圆角目录树（去卷头直角冷灰块、章节缩进 `22px` + `6px` 圆角柔翠胶囊选中态、非当前章常态隐藏字数）、固定底栏（顶细线 + 设置按钮 + 法翠状态点与字数）。
- **Test** `test/sidebar_edge_handle_test.dart`（迁移为左上角切换按钮与推开居中回归）、`test/sidebar_transition_test.dart`、`test/sidebar_footer_test.dart`、`test/sidebar_status_test.dart`、`test/catalog_revision_test.dart`、`test/editor_text_feedback_test.dart`。

### 阶段五：清朗细线设置浮窗、可视化主题色卡与全量门禁（Settings, Menus & Gates）
- **Modify** `lib/ui/menu_surface.dart`：外圆角 `8px` + `1px` `hairline` 描边，菜单项 `5px` 圆角。
- **Modify** `lib/ui/numbering_settings_dialog.dart`、`lib/ui/export_notice.dart`、各删除确认对话框：增加 L1 画布底色 + `1px` 细描边预览框，报错文字与所有危险删除确认主按钮统一使用朱膘红 `#C03F32`。
- **Modify** `lib/ui/settings_menu.dart`、`lib/ui/settings/settings_categories.dart`、`lib/ui/settings/settings_row.dart`、`lib/ui/settings/custom_theme_section.dart`、`lib/ui/settings/data_directory_section.dart`、`lib/ui/settings/system_directories_section.dart`、`lib/ui/settings/appearance_preview.dart`：`10px` 圆角 + `1px` 描边设置浮窗、主色标题、移除底部「完成」栏、左侧柔翠胶囊分类、右侧细线分隔行 + `160px` 定宽垂直居中控件、可视化主题色卡网格、合并文件页重复的「打开数据目录」按钮。
- **Test** `test/settings_menu_test.dart`、`test/custom_theme_section_test.dart`、`test/settings_review_feedback_test.dart`、`test/data_directory_test.dart`、`test/menu_revision_test.dart`、`test/numbering_surfaces_test.dart`、`test/p2_boundaries_test.dart` 及全量套件。

---

## 阶段一：视觉基石——色彩体系与内置字体资产

### Task 1: 色彩令牌与三层表面主题引擎重构

**Files:**
- Modify: `lib/ui/theme/tokens.dart`
- Modify: `lib/ui/theme/app_theme.dart`
- Modify: `lib/main.dart`
- Modify: `lib/ui/settings/custom_theme_dialog.dart`
- Modify: `lib/core/i18n/builtin_packs.dart`
- Test: `test/theme_contrast_test.dart`
- Test: `test/monochrome_test.dart`

- [ ] **Step 1: 在 `test/theme_contrast_test.dart` 中编写 0.3.5 色彩契约的失败测试**

在 `test/theme_contrast_test.dart` 顶部添加对新令牌、三层表面明度顺序、三级文字阶梯及 6 款青绿传统色书脊的断言：

```dart
  test('0.3.5 内置暖纸/缁墨螺青三层表面、软翠法翠品牌色与 6 色青绿书脊契约', () {
    expect(AppColors.ruanCui, const Color(0xFF006D87));
    expect(AppColors.faCui, const Color(0xFF108B96));
    expect(AppColors.saveClean, AppColors.faCui);
    expect(AppColors.saveDirty, const Color(0xFFC6923A));
    expect(AppColors.danger, const Color(0xFFC03F32));

    const light = AppThemeData.light;
    expect(light.troughSurface, const Color(0xFFF2F0EA));
    expect(light.background, const Color(0xFFFAF9F5));
    expect(light.cardSurface, const Color(0xFFFFFFFF));
    expect(light.hairline, const Color(0xFFE4E1DA));
    expect(light.bodyText, const Color(0xFF262522));
    expect(light.mutedText, const Color(0xFF6E6A63));
    expect(light.hintText, const Color(0xFFA39E95));
    expect(
      contrastRatio(light.hintText, light.background),
      inInclusiveRange(2.4, 3.6),
    );

    const dark = AppThemeData.dark;
    expect(dark.troughSurface, const Color(0xFF181515)); // 缁色
    expect(dark.background, const Color(0xFF292A2F)); // 螺青
    expect(dark.cardSurface, const Color(0xFF33353C));
    expect(dark.hairline, const Color(0xFF3F414A));
    expect(dark.bodyText, const Color(0xFFECE8E1));
    expect(dark.mutedText, const Color(0xFF9E9D99));
    expect(dark.hintText, const Color(0xFF6B6C72));
    expect(
      dark.cardSurface.computeLuminance(),
      greaterThan(dark.background.computeLuminance()),
    );
    expect(
      dark.background.computeLuminance(),
      greaterThan(dark.troughSurface.computeLuminance()),
    );

    expect(AppColors.spinePalette, const <Color>[
      Color(0xFF003460), // 帝释青
      Color(0xFF006D87), // 软翠
      Color(0xFF108B96), // 法翠
      Color(0xFF2A6E3F), // 官绿
      Color(0xFF698E6A), // 菉竹
      Color(0xFF4EA865), // 青翠
    ]);
  });
```

- [ ] **Step 2: 运行单测确认新契约在旧代码上失败**

Run: `flutter test test/theme_contrast_test.dart`
Expected: FAIL（缺少 `AppColors.ruanCui`、`troughSurface`、`hintText`、`spinePalette` 等符号）。

- [ ] **Step 3: 实现 `lib/ui/theme/tokens.dart` 与 `lib/ui/theme/app_theme.dart` 完整色彩体系**

重写 `lib/ui/theme/tokens.dart`：

```dart
import 'package:fluent_ui/fluent_ui.dart';

import 'app_theme.dart';
import 'live_theme_scope.dart';

export 'app_theme.dart' show AppThemeData, buildFluentTheme;

/// 0.3.5 现代温润书卷风色彩令牌。
class AppColors {
  const AppColors._();

  // 对比度计算的极值黑白锚点（不直接用作内置画布底色）。
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color pureBlack = Color(0xFF000000);

  // 品牌双翠（《中国传统色》标准值）。
  /// 软翠（C90 M50 Y40 K0）：浅色主按钮实底、浅色可读强调字、键盘焦点描边。
  static const Color ruanCui = Color(0xFF006D87);

  /// 法翠（C80 M30 Y40 K0）：柔化提亮档、写作光标、深色品牌点缀、已保存圆点。
  static const Color faCui = Color(0xFF108B96);

  /// 深色表面可读小字强调色（法翠同色相提亮，对螺青/浮层对比度 ≥ 5.5:1）。
  static const Color faCuiOnDark = Color(0xFF3DB0BA);

  // 内置浅色三层表面（暖纸映翠）。
  static const Color lightTrough = Color(0xFFF2F0EA);
  static const Color paper = Color(0xFFFAF9F5);
  static const Color lightElevated = Color(0xFFFFFFFF);
  static const Color hairlineOnPaper = Color(0xFFE4E1DA);
  static const Color textOnPaper = Color(0xFF262522);
  static const Color mutedOnPaper = Color(0xFF6E6A63);
  static const Color hintOnPaper = Color(0xFFA39E95);

  // 内置深色三层表面（缁墨映螺青）。
  static const Color ziInk = Color(0xFF181515);
  static const Color ink = Color(0xFF292A2F);
  static const Color darkElevated = Color(0xFF33353C);
  static const Color hairlineOnInk = Color(0xFF3F414A);
  static const Color textOnInk = Color(0xFFECE8E1);
  static const Color mutedOnInk = Color(0xFF9E9D99);
  static const Color hintOnInk = Color(0xFF6B6C72);

  // 语义状态色。
  /// 已保存（复用品牌法翠圆点，消除双绿撞色）。
  static const Color saveClean = faCui;

  /// 未保存 / 警告（栀子琥珀黄）。
  static const Color saveDirty = Color(0xFFC6923A);

  /// 错误 / 危险删除主色（朱膘红）。
  static const Color danger = Color(0xFFC03F32);
  static const Color dangerPressed = Color(0xFFA33226);
  static const Color saveFailed = danger;
  static const Color windowDangerHover = danger;
  static const Color windowDangerPressed = dangerPressed;

  /// 6 款同宗「东方青绿山水」中国传统色书脊色板。
  static const List<Color> spinePalette = <Color>[
    Color(0xFF003460), // 帝释青 (C100 M85 Y40 K20)
    Color(0xFF006D87), // 软翠   (C90 M50 Y40 K0)
    Color(0xFF108B96), // 法翠   (C80 M30 Y40 K0)
    Color(0xFF2A6E3F), // 官绿   (C85 M50 Y95 K0)
    Color(0xFF698E6A), // 菉竹   (C65 M35 Y65 K0)
    Color(0xFF4EA865), // 青翠   (C67 M7 Y71 K0)
  ];
}

AppThemeData appThemeOf(BuildContext context) =>
    LiveFluentThemeScope.appThemeOf(context);

/// L0 底槽表面（顶栏 + 宽屏并排目录侧栏）。
Color troughSurfaceColor(BuildContext context) =>
    appThemeOf(context).troughSurface;

/// 兼容既有调用名：顶栏底槽表面等同于 [troughSurfaceColor]。
Color tabBarSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabBarSurface;

/// L1 主画布表面（书架背景、写作稿纸、连通激活标签、内嵌预览底色）。
Color paperOrInk(BuildContext context) => appThemeOf(context).background;

/// L2 浮起卡片表面。
Color cardSurfaceColor(BuildContext context) => appThemeOf(context).cardSurface;

/// L2 浮起菜单与弹窗表面。
Color menuSurfaceColor(BuildContext context) => appThemeOf(context).menuSurface;

/// Primary 主文字色。
Color bodyTextColor(BuildContext context) => appThemeOf(context).bodyText;

/// Secondary 次要元数据文字色。
Color mutedTextColor(BuildContext context) => appThemeOf(context).mutedText;

/// Tertiary 弱占位与辅助文字色。
Color hintTextColor(BuildContext context) => appThemeOf(context).hintText;

/// 发丝分割线与细描边色。
Color hairlineColor(BuildContext context) => appThemeOf(context).hairline;

/// 品牌强调填充色。
Color accentColor(BuildContext context) => appThemeOf(context).accent;

/// 品牌强调柔化色（法翠档 / 写作光标 / 保存中圆点基底）。
Color accentSoftColor(BuildContext context) => appThemeOf(context).accentSoft;

/// 可读强调文字色。
Color accentTextColor(BuildContext context) => appThemeOf(context).accentText;

/// 危险语义实底色（朱膘红）。
Color dangerColor(BuildContext context) => AppColors.danger;

/// 实体选区填充色。
Color selectionFillColor(BuildContext context) =>
    appThemeOf(context).selectionColor;

/// 悬停表面。
Color hoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).hoverSurface;

/// 非激活标签悬停表面。
Color tabHoverSurfaceColor(BuildContext context) =>
    appThemeOf(context).tabHoverSurface;

/// 激活胶囊表面。
Color activeSurfaceColor(BuildContext context) =>
    appThemeOf(context).activeSurface;

/// 书脊同色相微立体渐变：按作品封面种子稳定映射至 6 款青绿山水传统色。
LinearGradient spineGradient(int seed) {
  final Color base =
      AppColors.spinePalette[seed.abs() % AppColors.spinePalette.length];
  final HSLColor hsl = HSLColor.fromColor(base);
  final Color top = hsl
      .withLightness((hsl.lightness + 0.04).clamp(0.0, 1.0))
      .toColor();
  final Color bottom = hsl
      .withLightness((hsl.lightness - 0.05).clamp(0.0, 1.0))
      .toColor();
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[top, bottom],
  );
}
```

在 `lib/ui/theme/app_theme.dart` 中更新 `AppThemeData` 与 `buildFluentTheme`：
- `AppThemeData.light`：`background: AppColors.paper`、`accent: AppColors.ruanCui`、`builtin: true`。
- `AppThemeData.dark`：`background: AppColors.ink`、`accent: AppColors.faCui`、`builtin: true`。
- `brightness` 与 `_bestForegroundForSurfaces`、`buildFluentTheme` 使用 `AppColors.pureBlack` / `AppColors.pureWhite` 作为极值对比参考。
- `troughSurface`（及别名 `tabBarSurface`）：`builtin ? _pick(AppColors.lightTrough, AppColors.ziInk) : _surfaceFromBackground(0.055)`。
- `cardSurface` 与 `menuSurface`：`builtin ? _pick(AppColors.lightElevated, AppColors.darkElevated) : _surfaceFromBackground(0.04)`。
- `bodyText` / `mutedText` 保持 `≥ 4.5:1` 可读保证；新增 `hintText`：内置主题直接取 `_pick(AppColors.hintOnPaper, AppColors.hintOnInk)`，自定义主题取 `Color.lerp(background, bodyText, 0.46)!`。
- `accentText`：内置深色优先取 `AppColors.faCuiOnDark`，内置浅色取 `AppColors.ruanCui`，自定义主题沿用 `_readableForegroundOnSurfaces(accent, [background, menuSurface, activeSurface])`。
- `activeSurface`：内置浅色为 `Color.alphaBlend(AppColors.ruanCui.withValues(alpha: 0.10), troughSurface)`，内置深色为 `Color.alphaBlend(AppColors.faCui.withValues(alpha: 0.16), troughSurface)`，自定义主题沿用 `_legibleFill(menuSurface, accent, 0.14, bodyText)`。
- `selectionColor`：内置浅色 `Color.alphaBlend(AppColors.faCui.withValues(alpha: 0.18), background)`，内置深色 `Color.alphaBlend(AppColors.ruanCui.withValues(alpha: 0.45), background)`，自定义主题沿用 `_legibleFill`。
- `accentSoft`：内置主题返回 `AppColors.faCui`，自定义主题返回 `Color.lerp(accent, background, 0.22)!`。
- `_jadeSwatch`：为内置软翠/法翠提供精确 5 档 `AccentColor.swatch`。

同步更新：
- `lib/main.dart`（`_AlreadyRunningApp`）：`AppColors.paper` 与 `AppColors.textOnPaper` 已自动指向新暖纸与主墨色。
- `lib/ui/settings/custom_theme_dialog.dart`：将 `_accent` 初始值改为 `AppColors.ruanCui`，并在 `_accentPresets` 首两位放入 `AppColors.ruanCui` 与 `AppColors.faCui`，`_backgroundPresets` 纳入 `#FAF9F5`、`#F2F0EA`、`#292A2F`、`#181515`。
- `lib/core/i18n/builtin_packs.dart`：将 `'settings.theme.light'` 改为 `'浅色'`（英文 `'Light'`），`'settings.theme.dark'` 改为 `'深色'`（英文 `'Dark'`）。
- 更新 `test/monochrome_test.dart` 中对旧 `#FFFFFF/#000000/#8C3A2B` 及 `'浅色（纯白）'` 的旧版契约断言，使其匹配 0.3.5 色彩契约。

- [ ] **Step 4: 运行主题与对比度测试确认全绿**

Run: `flutter test test/theme_contrast_test.dart test/monochrome_test.dart test/selection_contrast_test.dart test/menu_contrast_test.dart`
Expected: All tests passed!

---

### Task 2: 内置 `HarmonyOS Sans SC` 字体接入与「纸上文楷、器上无衬线」排印边界

**Files:**
- Create: `assets/fonts/HarmonyOS_Sans_SC_Regular.ttf`
- Create: `assets/fonts/HarmonyOS_Sans_SC_Medium.ttf`
- Create: `assets/fonts/HarmonyOS_Sans_SC_Bold.ttf`
- Create: `assets/fonts/LICENSE-HarmonyOS-Sans.txt`
- Delete: `HarmonyOS Sans/`（提取所需 3 个字重与许可证至 `assets/fonts/` 后清理仓库根目录未跟踪的完整解压包）
- Modify: `pubspec.yaml`
- Modify: `lib/ui/theme/app_font.dart`
- Modify: `README.md`
- Test: `test/ui_font_test.dart`

- [ ] **Step 1: 在 `test/ui_font_test.dart` 中编写新字体边界失败测试**

更新 `test/ui_font_test.dart` 以断言：
1. `kSystemUiFontFamily == 'HarmonyOSSansSC'`，`kLiteraryFontFamily == 'LXGWWenKaiGB'`；
2. 界面工具控件（书架页头「全部作品」、统计、菜单项）渲染字体族为 `'HarmonyOSSansSC'`；
3. 纸面与书封样式常量 `kLiteraryTextStyle` 字体族为 `'LXGWWenKaiGB'`，合并入 `kSystemUiTextStyle` 时不被覆盖。

- [ ] **Step 2: 运行字体单测确认失败**

Run: `flutter test test/ui_font_test.dart`
Expected: FAIL（当前 `kSystemUiFontFamily` 仍为 `'Segoe UI Variable Text'` 且缺少 `kLiteraryFontFamily`）。

- [ ] **Step 3: 拷入 `HarmonyOS Sans SC` 字体资产并更新 `pubspec.yaml` 与 `app_font.dart`**

执行 PowerShell 拷入所需的三个核心字重及许可证，并清理根目录临时解压文件夹：

```powershell
Copy-Item "HarmonyOS Sans\HarmonyOS_Sans_SC\HarmonyOS_Sans_SC_Regular.ttf" "assets\fonts\HarmonyOS_Sans_SC_Regular.ttf" -Force
Copy-Item "HarmonyOS Sans\HarmonyOS_Sans_SC\HarmonyOS_Sans_SC_Medium.ttf" "assets\fonts\HarmonyOS_Sans_SC_Medium.ttf" -Force
Copy-Item "HarmonyOS Sans\HarmonyOS_Sans_SC\HarmonyOS_Sans_SC_Bold.ttf" "assets\fonts\HarmonyOS_Sans_SC_Bold.ttf" -Force
Copy-Item "HarmonyOS Sans\HarmonyOS_Sans_SC\LICENSE.txt" "assets\fonts\LICENSE-HarmonyOS-Sans.txt" -Force
Remove-Item "HarmonyOS Sans" -Recurse -Force
```

在 `pubspec.yaml` 的 `flutter:` 段注册许可证与 `HarmonyOSSansSC` 字体族：

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/fonts/OFL-LXGWWenKai.txt
    - assets/fonts/LICENSE-HarmonyOS-Sans.txt
    - assets/branding/app_icon.png
  fonts:
    - family: LXGWWenKaiGB
      fonts:
        - asset: assets/fonts/LXGWWenKaiGB-Regular.ttf
    - family: HarmonyOSSansSC
      fonts:
        - asset: assets/fonts/HarmonyOS_Sans_SC_Regular.ttf
          weight: 400
        - asset: assets/fonts/HarmonyOS_Sans_SC_Medium.ttf
          weight: 500
        - asset: assets/fonts/HarmonyOS_Sans_SC_Medium.ttf
          weight: 600
        - asset: assets/fonts/HarmonyOS_Sans_SC_Bold.ttf
          weight: 700
```

更新 `lib/ui/theme/app_font.dart`：

```dart
import 'package:flutter/painting.dart';

/// 软件器物外壳层统一内置字体：HarmonyOS Sans SC。
const String kSystemUiFontFamily = 'HarmonyOSSansSC';

/// 极端缺字字符的系统无衬线回退链。
const List<String> kSystemUiFontFallback = <String>[
  'Segoe UI Variable Text',
  'Segoe UI',
  'Microsoft YaHei UI',
];

/// 纸面与书封层（书封书名、章节序号、章节标题、章节正文）统一内置字体：霞鹜文楷 GB。
const String kLiteraryFontFamily = 'LXGWWenKaiGB';

/// 外壳界面默认文本样式。
const TextStyle kSystemUiTextStyle = TextStyle(
  fontFamily: kSystemUiFontFamily,
  fontFamilyFallback: kSystemUiFontFallback,
);

/// 文学内容基础文本样式（单字重文楷不主动合成粗体）。
const TextStyle kLiteraryTextStyle = TextStyle(
  fontFamily: kLiteraryFontFamily,
  fontFamilyFallback: kSystemUiFontFallback,
);
```

同步在 `README.md` 末尾补充 HarmonyOS Sans 字体许可说明。

- [ ] **Step 4: 运行 `flutter pub get` 与字体测试验证通过**

Run: `flutter pub get; flutter test test/ui_font_test.dart; flutter analyze`
Expected: All tests passed, `No issues found!`.

---

## 阶段二：窗口外壳——`40px` 画布连通式多标签顶栏

### Task 3: `40px` 底槽顶栏、画布连通页签、悬停显隐关闭按钮与紧凑「书架」首标签

**Files:**
- Modify: `lib/ui/window_title_bar.dart`
- Modify: `lib/ui/window_tab_strip.dart`
- Test: `test/tabbed_workspace_test.dart`
- Test: `test/custom_titlebar_test.dart`
- Test: `test/titlebar_close_test.dart`

- [ ] **Step 1: 在 `test/tabbed_workspace_test.dart` 中编写 `40px` 连通页签与关闭叉号显隐失败测试**

更新/新增断言：
1. `windowTitleBarHeight == 40`，`tester.getSize(find.byKey(const ValueKey('window-title-bar'))).height == 40`；
2. 固定主页标签 `ValueKey('tab-home')` 包含紧凑书架图标与 `'书架'` 文本，主页激活时 `ValueKey('tab-home-surface')` 底色等于 `paperOrInk(context)` 并向下延伸至 `y == 40`（压盖顶栏底边分割线）；
3. 书籍标签**不再包含** `ValueKey('tab-book-indicator-<id>')` 左侧竖条；激活书籍标签 `ValueKey('tab-book-surface-<id>')` 顶部留 `6px`、左右上角圆角 `8px`、底边直达 `40px` 且底色为 `paperOrInk(context)`；
4. 非激活且未悬停的书籍标签，其关闭按钮对用户隐藏（`AnimatedOpacity` `opacity == 0` 且 `IgnorePointer(ignoring: true)`，保持语义/节点树不重挂），鼠标移入该标签或该标签处于激活态时 `opacity == 1` 且可点击关闭。

- [ ] **Step 2: 运行顶栏测试确认失败**

Run: `flutter test test/tabbed_workspace_test.dart test/custom_titlebar_test.dart`
Expected: FAIL（当前高度为 `36px`，仍存在 `tab-book-indicator` 且主页仍为 `window-brand`）。

- [ ] **Step 3: 实现 `window_title_bar.dart` 与 `window_tab_strip.dart` 连通页签布局**

1. 在 `lib/ui/window_title_bar.dart` 中将 `const double windowTitleBarHeight = 40;`（保留 `WindowBrand` 供 `_AlreadyRunningApp` 多实例提示窗独立使用）。
2. 在 `lib/ui/window_tab_strip.dart` 中：
   - 新增共享连通页签装饰构造 `_connectedTabSurface`：
     - **激活态**：`margin: const EdgeInsets.only(top: 6)`，填充 `paperOrInk(context)`，顶部圆角 `BorderRadius.vertical(top: Radius.circular(8))`，左、上、右三边 `1px` `hairlineColor(context)` 细描边（底边无描边，直通 `y = 40` 覆盖 `WindowTitleBar` 底部分割线，实现与下方画布无缝连通）。
     - **非激活态**：`margin: const EdgeInsets.fromLTRB(2, 6, 2, 4)`，圆角 `BorderRadius.circular(6)`，悬停填充 `tabHoverSurfaceColor(context)`，常态透明。
   - 重写 `_PinnedHomeTab`：内部渲染 `Icon(FluentIcons.library, size: 14)` + `6px` 间距 + `Text('书架', style: TextStyle(fontSize: 12.5, fontWeight: active ? FontWeight.w600 : FontWeight.w400))`，复用连通激活态与悬停态。
   - 重写 `_BookTabTile`：
     - 删除 `tab-book-indicator-${widget.tab.bookId}` 竖条，`selectArea` 左内边距收紧为 `12px`；
     - 关闭按钮外包 `IgnorePointer(ignoring: !(active || _hovered || _closeHovered))` + `AnimatedOpacity(opacity: (active || _hovered || _closeHovered) ? 1.0 : 0.0, duration: const Duration(milliseconds: 120))`，保证节点结构在激活/悬停切换间零重挂，杜绝 Windows 语义树崩溃，同时常态视觉完全隐去叉号。

- [ ] **Step 4: 运行顶栏与多标签测试套件验证全绿**

Run: `flutter test test/tabbed_workspace_test.dart test/custom_titlebar_test.dart test/titlebar_close_test.dart`
Expected: All tests passed!

---

## 阶段三：书架主页——居中画廊、常驻搜索、软翠主按钮与微拟物青绿书封

### Task 4: `1180px` 居中画廊、常驻圆角胶囊搜索、软翠主按钮与温润空状态

**Files:**
- Modify: `lib/ui/shelf_page.dart`
- Modify: `lib/core/i18n/builtin_packs.dart`
- Test: `test/shelf_layout_feedback_test.dart`
- Test: `test/shelf_review_feedback_test.dart`

- [ ] **Step 1: 在 `test/shelf_layout_feedback_test.dart` 中编写书架画廊版式失败测试**

更新书架布局断言：
1. 在 `1600px` 宽窗口下，页头与网格内容区的水平跨度受 `1180px` 居中约束，左右留白对称（误差 `< 1px`），且不存在横贯全屏的 `Divider`；
2. 常驻搜索框 `ValueKey('shelf-search')` 首帧即在页头右侧可见（不再需要点击 `shelf-search-button` 展开），输入过滤词后触发 `PointerScrollEvent` 滚动网格**不会关闭或清空** `_query`；
3. `ValueKey('shelf-create')` 为软翠实底主按钮（含图标与 `'新建作品'` 文案）；
4. 有作品时网格 `itemCount == books.length`（**不存在** `ValueKey('shelf-new-book-tile')` 末尾虚线框）；0 部作品时居中显示空状态引导文案与 `ValueKey('shelf-empty-create')` 主按钮。

- [ ] **Step 2: 运行书架布局测试确认失败**

Run: `flutter test test/shelf_layout_feedback_test.dart`
Expected: FAIL。

- [ ] **Step 3: 重构 `ShelfPage` 居中画廊、常驻搜索与空状态**

在 `lib/ui/shelf_page.dart` 中：
1. 删除 `_searchOverlay`（`OverlayPortalController`）、`_floatingSearch`、`_DashedBorderPainter`、`_NewBookTile` 以及 `build()` 里 `onPointerSignal` 滚轮自动清空搜索的监听器（保留 `Escape` 在搜索框聚焦且非组词时清空搜索或失焦）。
2. 页头与主体内容统一包裹在 `Center -> ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180))` 内，外留 `horizontal: 32` 边距；移除页头下方的 `Divider`。
3. 页头工具区 `_shelfToolbar`：
   - 左侧：`Text('全部作品', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: bodyTextColor(context)))` + `4px` 间距 + `Text(_shelfSummary(library), style: TextStyle(fontSize: 12, color: mutedTextColor(context)))`。
   - 右侧：
     - 常驻轻胶囊搜索框 `SizedBox(width: compact ? 156 : 210, height: 32, child: TextBox(key: const ValueKey('shelf-search'), ...))`：前缀 `Padding(left: 10, child: Icon(FluentIcons.search, size: 13, color: mutedTextColor(context)))`，有输入时后缀一键清除小按钮，占位词样式 `TextStyle(color: hintTextColor(context), fontSize: 12.5)`，圆角 `8px`，底色 `cardSurfaceColor(context)`，`1px` `hairlineColor(context)` 细描边（聚焦时切换为 `accentColor(context)` 描边）。
     - 排序图标按钮 `ValueKey('shelf-sort')` 与设置图标按钮 `_settingsKey`（`32×32` 圆角 `6px` 轻量按钮）。
     - 软翠实底主按钮 `FilledButton(key: const ValueKey('shelf-create'), ...)`：圆角 `8px`，内含 `Icon(FluentIcons.add, size: 13)` + `6px` + `Text('新建作品')`。
4. 主体区域：
   - `library.books.isEmpty`：渲染居中书卷风空状态（温和提示「书斋尚空，落笔开启第一部作品」+ 软翠主按钮 `ValueKey('shelf-empty-create')` 调用 `_createBook`）。
   - `books.isEmpty`（搜索无结果）：居中次要灰字「未找到匹配的作品」。
   - 有作品时：居中对称网格展示 `_BookCard`（`itemCount: books.length`）。

- [ ] **Step 4: 运行书架工具栏与搜索测试**

Run: `flutter test test/shelf_layout_feedback_test.dart test/shelf_review_feedback_test.dart`
Expected: 工具栏、居中画廊与常驻搜索用例通过（卡片装帧断言在 Task 5 一并完成）。

---

### Task 5: 微拟物书册卡片装帧、6 款青绿传统色书脊与仅键盘聚焦环

**Files:**
- Modify: `lib/ui/shelf_page.dart`
- Test: `test/shelf_layout_feedback_test.dart`
- Test: `test/monochrome_test.dart`

- [ ] **Step 1: 补充书册非对称圆角、文楷书名、书槽折痕与仅键盘焦点环测试**

在 `test/shelf_layout_feedback_test.dart` 中断言：
1. 卡片基准宽度 `_bookCardWidth == 176.0`，`3:4` 比例，封面容器 `BorderRadius` 为左上下 `3px`、右上下 `9px`；
2. 书封内书名 `Text` 字体族为 `kLiteraryFontFamily`（`'LXGWWenKaiGB'`），字号 `17`；底部统计精简为 2 行（`X 卷 · Y 章 · Z 字` 与相对时间）；
3. 书架首帧打开（未使用键盘方向键）时，第 0 本卡片底色严格等于 `cardSurfaceColor(context)`（无预染色）；按下 `ArrowDown` / `ArrowUp` 进入键盘导航后，当前选中卡片显现 `1.5px` `accentColor(context)` 描边环，鼠标点击或移入交互时退出键盘描边态。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/shelf_layout_feedback_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `_BookCard` 微拟物书册装帧与 `_keyboardNavigating` 状态**

在 `lib/ui/shelf_page.dart` 中：
1. 在 `_ShelfPageState` 新增 `bool _keyboardNavigating = false;`：仅在 `_key` 处理 `ArrowUp` / `ArrowDown` / `ArrowLeft` / `ArrowRight` 时置为 `true`（同时支持左右上下四向网格键盘移动！），指针按下时置回 `false`；传给 `_BookCard(keyboardSelected: _keyboardNavigating && index == _selected)`。
2. 重构 `_BookCard`：
   - 非对称圆角 `const BorderRadius bookRadius = BorderRadius.only(topLeft: Radius.circular(3), bottomLeft: Radius.circular(3), topRight: Radius.circular(9), bottomRight: Radius.circular(9));`。
   - 外框描边：`keyboardSelected ? Border.all(color: accentColor(context), width: 1.5) : Border.all(color: hairlineColor(context), width: 1)`；卡片底色始终为纯净 `cardSurfaceColor(context)`。
   - 左侧书脊：宽 `9px`，填充 `spineGradient(widget.summary.coverSeed)`；紧邻右侧绘制 `1px` 书槽折痕线（`Colors.black.withValues(alpha: light ? 0.08 : 0.28)`）与 `1px` 微弱反光带（`Colors.white.withValues(alpha: light ? 0.45 : 0.06)`），塑造真实书册压槽质感。
   - 封面内容区：`Padding(fromLTRB(15, 18, 13, 13))`：
     - 书名：`Text(widget.summary.title, maxLines: 4, overflow: TextOverflow.ellipsis, style: kLiteraryTextStyle.copyWith(fontSize: 17, height: 1.45, color: bodyTextColor(context)))`。
     - 底部两行元数据（`HarmonyOS Sans` `Secondary` 色）：第 1 行为完整 `widget.stats`（`11.5px`，单行省略），第 2 行为左侧 `relativeTime(widget.summary.updatedAt)`（`11px`，`hintTextColor` / `mutedTextColor`）与右侧 `HoverAction` `28×28` `…` 菜单按钮。

- [ ] **Step 4: 运行阶段三全部书架测试**

Run: `flutter test test/shelf_layout_feedback_test.dart test/shelf_review_feedback_test.dart test/library_flow_test.dart test/m1_flow_test.dart`
Expected: All tests passed!

---

## 阶段四：写作工作区——宽屏推开式异色侧栏、三段圆角目录树与一体流动长卷稿纸

### Task 6: 宽屏推开式（Push）异色无阴影目录栏、左上角静谧切换按钮与三段圆角目录树

**Files:**
- Create: `lib/ui/sidebar_toggle_button.dart`
- Delete: `lib/ui/sidebar_edge_handle.dart`
- Modify: `lib/ui/editor_page.dart`
- Modify: `lib/ui/chapter_pane.dart`
- Test: `test/sidebar_edge_handle_test.dart`
- Test: `test/sidebar_transition_test.dart`
- Test: `test/sidebar_footer_test.dart`
- Test: `test/sidebar_status_test.dart`
- Test: `test/catalog_revision_test.dart`

- [ ] **Step 1: 更新侧栏空间与目录树回归测试为 0.3.5 契约**

在 `test/sidebar_edge_handle_test.dart` 与 `test/sidebar_transition_test.dart` 中编写失败断言：
1. 原 `ValueKey('sidebar-edge-handle')` 窄竖条不复存在；画布左上角存在 `ValueKey('sidebar-toggle')` 静谧图标按钮，且快捷键 `Ctrl+\` 可开关目录侧栏；点击 `sidebar-toggle` 不抢夺正文输入框焦点（保护 IME 组词）；
2. 宽屏（`1280px`）展开侧栏（`264px` 宽，底色为 `troughSurfaceColor(context)`，无 `BoxShadow`）时，右侧写作正文容器在剩余空间 `[264, 1280]` 内水平居中（即正文中心 `dx == 264 + (1280 - 264) / 2`）；收起侧栏后正文平滑过渡至全窗口水平中心（`dx == 640`）；
3. 窄屏（`900px`）展开侧栏（`248px` 宽，底色为 `menuSurfaceColor(context)`）时仍采用覆盖抽屉 + `ValueKey('chapter-pane-barrier')` 轻遮罩，不挤压正文宽度；
4. `ChapterPane` 顶部固定区含书名、统计、`ValueKey('add-volume')` 与 `ValueKey('book-menu-button')`；卷标题无直角冷灰满宽色块；章节缩进为 `22px`、激活章采用 `6px` 圆角 `activeSurfaceColor` 胶囊；非激活章节常态不渲染字数文本，仅当前激活章节渲染右侧字数。

- [ ] **Step 2: 运行侧栏与目录测试确认失败**

Run: `flutter test test/sidebar_edge_handle_test.dart test/sidebar_transition_test.dart test/catalog_revision_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `SidebarToggleButton`、宽屏 Push 分栏与三段式 `ChapterPane`**

1. 新建 `lib/ui/sidebar_toggle_button.dart`（删除 `lib/ui/sidebar_edge_handle.dart`）：
   - `ValueKey('sidebar-toggle')`，`30×30` 热区，`6px` 圆角；常态透明底 + `mutedTextColor(context)` 图标（`FluentIcons.side_panel`，`size: 15`），悬停/键盘聚焦时填充 `hoverSurfaceColor(context)` 并提亮至 `bodyTextColor(context)`；使用 `GestureDetector` + `FocusableActionDetector`（指针点击绝不调用 `requestFocus()`，完整保留组词安全）。
2. 在 `lib/ui/editor_page.dart` 中：
   - 绑定快捷键 `const SingleActivator(LogicalKeyboardKey.backslash, control: true): () { if (_paneOpen) { _closePane(); } else { _openPane(); } }`。
   - 重写 `_body(double width)`：
     - 宽屏（`_wide`，`width >= 1200`，`paneWidth = 264.0`）：使用 `SidebarValueBuilder` 驱动左侧 `SizedBox(width: paneWidth * value)` + `ClipRect` + `OverflowBox(alignment: Alignment.topRight, minWidth: paneWidth, maxWidth: paneWidth)`，侧栏容器背景为 `troughSurfaceColor(context)` + 右侧 `1px` `hairlineColor(context)` 边框、**无阴影**；右侧为 `Expanded(child: Stack(children: [_writingArea(context), Positioned(left: 12, top: 12, child: toggleButton), if (!_paneOpen) Positioned(right: 16, bottom: 12, child: _compactStatus(context))]))`，从而使 `_writingArea` 在剩余画布宽度中天然对称居中！
     - 窄屏（`!_wide`，`paneWidth = math.min(width, 248.0)`）：保持 `Stack` 抽屉覆盖、`menuSurfaceColor(context)` 背景 + 柔和阴影 + `chapter-pane-barrier` 遮罩，左上角 `Positioned(left: 12, top: 12)` 放置同款 `SidebarToggleButton`。
   - `_footer` 顶边加上 `Border(top: BorderSide(color: hairlineColor(context)))`。
3. 在 `lib/ui/chapter_pane.dart` 中改为 `Column` 三段式结构：
   - **固定顶栏**：`Padding(fromLTRB(14, 12, 8, 10))` 展示书名（左）+ `ValueKey('add-volume')` 图标按钮（`FluentIcons.add`，Tooltip `'新建卷'`）+ `ValueKey('book-menu-button')`（`FluentIcons.more`），下方一行 `11px` 全书统计，底边 `1px` `hairlineColor(context)` 分割线；移除原滚动列表末尾的灰框 `Button(key: ValueKey('add-volume'))`。
   - **中间 `Expanded(child: ListView(...))`**：
     - 卷标题行：移除 `ColoredBox(color: subtleFillColorSecondary)`，改为 `Padding(horizontal: 6)` 内的 `6px` 圆角悬停容器，`12.5px FontWeight.w600` 标题。
     - 章节行：外留 `Padding(symmetric(horizontal: 6, vertical: 1))`，`Container(key: ValueKey('chapter-row-${chapter.id}'), height: 34, decoration: BoxDecoration(color: active ? activeSurfaceColor(context) : (_contextChapterId == chapter.id ? hoverSurfaceColor(context) : null), borderRadius: BorderRadius.circular(6)))`；内部 `Button` 内边距由 `42px` 收紧为 `EdgeInsets.fromLTRB(22, 0, 8, 0)`；**仅当 `active` 为真时**在章名右侧渲染当前章字数（非激活章 Tooltip 中附带 `'章名 · X 字'`，彻底释放章名横向空间）。

- [ ] **Step 4: 运行侧栏与目录树回归测试（同步更新其余测试中对旧 `sidebar-edge-handle` 的点击键名为 `sidebar-toggle`）**

Run: `flutter test test/sidebar_edge_handle_test.dart test/sidebar_transition_test.dart test/sidebar_footer_test.dart test/sidebar_status_test.dart test/catalog_revision_test.dart test/catalog_drag_test.dart test/catalog_forms_test.dart test/catalog_interactions_test.dart`
Expected: All tests passed!

---

### Task 7: 左对齐一体流动长卷稿纸（文楷章号与大标题、去硬分割线、`35%` 底部滚动余量）

**Files:**
- Modify: `lib/ui/editor_page.dart`
- Test: `test/ui_font_test.dart`
- Test: `test/editor_text_feedback_test.dart`
- Test: `test/editor_save_test.dart`

- [ ] **Step 1: 在 `test/ui_font_test.dart` 与 `test/editor_text_feedback_test.dart` 编写长卷稿纸失败测试**

断言：
1. `ValueKey('chapter-title')`（及启用编号时的 `ValueKey('chapter-number')`）渲染字体族为 `'LXGWWenKaiGB'`（`26px` 与 `14px`）；
2. 标题与正文之间**不存在** `1px` 横向分割线容器；
3. `chapter-title` 与 `chapter-body` 的空占位词 `hintStyle.color == hintTextColor(context)`（三级弱化色，不等于 `bodyTextColor(context)`），光标宽度 `1.6`；
4. 向下滚动稿纸 `Scrollable` 时，`chapter-title` 随正文一同向上滚出视口顶部（一体流动长卷），且正文下方具备至少 `viewportHeight * 0.30` 的滚动缓冲余量。

- [ ] **Step 2: 运行编辑器排版测试确认失败**

Run: `flutter test test/ui_font_test.dart test/editor_text_feedback_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现 `EditorPage._writingArea` 一体流动长卷与底部可点击缓冲**

在 `lib/ui/editor_page.dart` 中（新增 `final ScrollController _manuscriptScroll = ScrollController();` 并在 `dispose` 释放）：
- 使用 `LayoutBuilder` 获取稿纸视口高度 `viewportHeight`，外层为 `SingleChildScrollView(key: const ValueKey('manuscript-scroll'), controller: _manuscriptScroll)`：
- 居中 `ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760))` + `Padding(fromLTRB(44, 52, 44, 0))`：
  1. 若 `chapterNumberLabel(...)` 非空：`Text(label, key: const ValueKey('chapter-number'), style: kLiteraryTextStyle.copyWith(fontSize: 14, letterSpacing: 1.0, color: mutedTextColor(context)))` + `const SizedBox(height: 10)`；
  2. 章节大标题 `TextField(key: const ValueKey('chapter-title'), maxLines: 1, style: kLiteraryTextStyle.copyWith(fontSize: 26, height: 1.35, color: bodyTextColor(context)), cursorColor: accentSoftColor(context), cursorWidth: 1.6, decoration: InputDecoration.collapsed(hintText: '输入章节标题…', hintStyle: kLiteraryTextStyle.copyWith(fontSize: 26, height: 1.35, color: hintTextColor(context))))`；
  3. **删除原有的 `1px` `hairlineColor` 分割线**，改为纯粹的 `const SizedBox(height: 32)` 呼吸留白；
  4. 正文 `TextField(key: const ValueKey('chapter-body'), maxLines: null, expands: false, scrollPadding: EdgeInsets.only(top: 24, bottom: viewportHeight * 0.35), style: kLiteraryTextStyle.copyWith(fontSize: fontSize, height: lineHeight, letterSpacing: 0.2, color: bodyTextColor(context)), cursorColor: accentSoftColor(context), cursorWidth: 1.6, decoration: InputDecoration.collapsed(hintText: '从这里开始写…', hintStyle: kLiteraryTextStyle.copyWith(fontSize: fontSize, height: lineHeight, color: hintTextColor(context))))`；
  5. 底部留白与可点击热区：包裹 `GestureDetector(behavior: HitTestBehavior.translucent, onTap: () { if (!readOnly && !editor.isComposing) { _bodyFocus.requestFocus(); editor.text.selection = TextSelection.collapsed(offset: editor.text.text.length); } }, child: SizedBox(width: double.infinity, height: math.max(180.0, viewportHeight * 0.35)))`，让点击正文下方空白纸面也能自然落焦到文末，同时提供充裕的底部滚动余量。

- [ ] **Step 4: 运行编辑器排版与保存/缩进全套回归**

Run: `flutter test test/ui_font_test.dart test/editor_text_feedback_test.dart test/editor_save_test.dart test/indent_rules_test.dart test/paragraph_format_test.dart`
Expected: All tests passed!

---

## 阶段五：浮窗与菜单——清朗细线设置浮窗、可视化主题色卡与全量门禁

### Task 8: 右键菜单 `8px` 圆角 + `1px` 细描边、内嵌预览框与朱膘红危险确认按钮

**Files:**
- Modify: `lib/ui/menu_surface.dart`
- Modify: `lib/ui/numbering_settings_dialog.dart`
- Modify: `lib/ui/export_notice.dart`
- Modify: `lib/ui/shelf_page.dart`
- Modify: `lib/ui/chapter_catalog_menus.dart`
- Test: `test/menu_revision_test.dart`
- Test: `test/numbering_surfaces_test.dart`

- [ ] **Step 1: 在 `test/menu_revision_test.dart` 与 `test/numbering_surfaces_test.dart` 补充描边菜单与预览框断言**

断言：
1. `AppMenuSurface` 外层装饰具备 `BorderRadius.circular(8)` 与 `1px` `hairlineColor(context)` 外描边（内部 `ValueKey('context-menu')` 容器保持无自身 `border`，菜单项 `borderlessMenuShape` 圆角为 `5px`）；
2. `NumberingSettingsDialog` 实时预览区与 `showExportNotice` 的文件路径 `ValueKey('export-result-path')` 包裹在 `6px` 圆角、`paperOrInk(context)` 底色 + `1px` `hairlineColor(context)` 描边的内嵌预览框中，编号错误文字颜色为 `AppColors.danger`；
3. 删除作品、删除卷、删除章、删除自定义主题的确认弹窗主按钮底色为朱膘红 `AppColors.danger`（`#C03F32`），与常规软翠保存按钮严格区分。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/menu_revision_test.dart test/numbering_surfaces_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现描边菜单、内嵌预览框与共享 `dangerFilledButtonStyle`**

1. 在 `lib/ui/menu_surface.dart` 中：
   - `borderlessMenuShape` 圆角升至 `Radius.circular(5)`；
   - `AppMenuSurface` 的 `BoxDecoration` 增加 `borderRadius: BorderRadius.circular(8)`、`border: Border.all(color: hairlineColor(context))` 及双层柔和阴影；
   - 新增共享辅助样式 `ButtonStyle dangerFilledButtonStyle()`（常态 `AppColors.danger` `#C03F32`、悬停 `#CE4739`、按压 `AppColors.dangerPressed` `#A33226`、前景纯白），应用到 `shelf_page.dart`、`chapter_catalog_menus.dart`、`custom_theme_section.dart` 的所有删除二次确认 `FilledButton`。
2. 在 `lib/ui/numbering_settings_dialog.dart` 与 `lib/ui/export_notice.dart` 中：
   - 将编号预览 3 行与导出路径 `SelectableText` 包裹进 `Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: paperOrInk(context), borderRadius: BorderRadius.circular(6), border: Border.all(color: hairlineColor(context))))`；
   - 将编号校验 `error` 与 `_failure` 文本设置为 `TextStyle(fontSize: 12, color: dangerColor(context))`。

- [ ] **Step 4: 运行菜单与编号弹窗测试**

Run: `flutter test test/menu_revision_test.dart test/context_menu_interaction_test.dart test/numbering_surfaces_test.dart test/numbering_test.dart test/export_flow_test.dart`
Expected: All tests passed!

---

### Task 9: 清朗细线极简式设置浮窗、右对齐定宽控件、可视化主题色卡网格与合并目录操作

**Files:**
- Modify: `lib/ui/settings_menu.dart`
- Modify: `lib/ui/settings/settings_categories.dart`
- Modify: `lib/ui/settings/settings_row.dart`
- Modify: `lib/ui/settings/custom_theme_section.dart`
- Modify: `lib/ui/settings/data_directory_section.dart`
- Modify: `lib/ui/settings/system_directories_section.dart`
- Modify: `lib/ui/settings/appearance_preview.dart`
- Test: `test/settings_menu_test.dart`
- Test: `test/custom_theme_section_test.dart`
- Test: `test/settings_review_feedback_test.dart`
- Test: `test/data_directory_test.dart`

- [ ] **Step 1: 在 `test/settings_menu_test.dart` 与 `test/custom_theme_section_test.dart` 中编写 0.3.5 设置浮窗测试**

更新/新增断言：
1. 设置浮窗标题颜色为 `bodyTextColor(context)`（不再涂强调红），且底部**不存在**多余的 `ValueKey('settings-done')` 按钮栏（通过右上角 `ValueKey('settings-close')`、`Esc` 或点击遮罩关闭并自动刷盘）；
2. 左侧分类栏 `SettingsCategories` 激活项采用 `6px` 圆角 `activeSurfaceColor` 胶囊，**不存在**左侧 `2px` 竖条 `settings-category-marker-*`；
3. `SettingsRow` 采用左标题（含可选副说明）+ 右侧垂直居中对齐定宽控件（下拉框宽度 `160px`，不再 `480px` 拉满整行），行间以 `1px` 轻柔 `hairlineColor` 分隔，无框套框；
4. `CustomThemeSection` 平铺渲染**可视化主题色卡网格**（`ValueKey('theme-card-system')`、`ValueKey('theme-card-light')`、`ValueKey('theme-card-dark')`、`ValueKey('theme-card-custom-<id>')` 及未达上限时的 `ValueKey('settings-theme-create')` `+ 新建` 色卡），点击色卡即时切换主题，自定义色卡提供重命名（`custom-theme-rename-<id>`）与删除（`custom-theme-delete-<id>`）入口；
5. 「文件」页不再重复出现两个「打开数据目录」按钮（`DataDirectorySection` 承载数据目录路径框与更改/打开/复制/恢复默认，`SystemDirectoriesSection` 仅专注提供日志目录快捷打开入口 `ValueKey('settings-system-logs-dir')`）。

- [ ] **Step 2: 运行设置测试套件确认失败**

Run: `flutter test test/settings_menu_test.dart test/custom_theme_section_test.dart`
Expected: FAIL。

- [ ] **Step 3: 实现清朗细线设置浮窗与可视化主题色卡网格**

1. `lib/ui/settings_menu.dart`：
   - `ContentDialog` 样式配置 `10px` 圆角、`1px` `hairlineColor(context)` 描边、`menuSurfaceColor(context)` 背景；标题文字色改为 `bodyTextColor(context)`；移除 `actions: [Button(key: ValueKey('settings-done')...)]`（传 `actions: null`），将纵向空间释放给内容区（高 `468px`）；
   - 语言、字号、行距 `ComboBox` 外包 `SizedBox(width: 168)`（取消满行拉伸）。
2. `lib/ui/settings/settings_categories.dart`：移除 `2px` 竖条 `Container`，激活态使用 `activeSurfaceColor(context)` 底色 + `accentTextColor(context)` `FontWeight.w600` 文本。
3. `lib/ui/settings/settings_row.dart`：升级为无框细线行（支持可选 `String? subtitle` 與 `bool showDivider = true`；宽屏下 `Row(crossAxisAlignment: CrossAxisAlignment.center)`，左侧 `Expanded` 放标题与副说明，右侧自然包裹定宽控件；需要全宽展开的多块区域如主题色卡网格与数据路径支持 `stacked: true` 纵向模式）。
4. `lib/ui/settings/custom_theme_section.dart`：
   - 保持独立文件与组件边界（满足 `test/p2_boundaries_test.dart`）；
   - 以 `Wrap(spacing: 10, runSpacing: 10)` 渲染 `132×74` 圆角 `8px` 微缩主题预览色卡：直观绘制对应主题的顶栏底槽条、画布底色、两行模拟文字色条与右下角强调色圆点，底部标注主题名称；选中卡带 `1.5px` `accentColor(context)` 描边与勾选徽标；自定义色卡右上角悬停（或聚焦）浮现小巧的重命名与删除图标按钮；未满 4 套上限时末尾渲染一张 `+ 新建` 色卡（`ValueKey('settings-theme-create')`）。
5. `lib/ui/settings/appearance_preview.dart`：章节预览标题改用 `kLiteraryTextStyle`（霞鹜文楷），与真实稿纸一致。
6. `lib/ui/settings/system_directories_section.dart`：移除与上方 `DataDirectorySection` 重复的 `settings-system-data-dir` 按钮，专注承载运行日志目录快捷打开按钮 `ValueKey('settings-system-logs-dir')`。

- [ ] **Step 4: 运行设置与架构边界测试**

Run: `flutter test test/settings_menu_test.dart test/custom_theme_section_test.dart test/settings_review_feedback_test.dart test/custom_theme_dialog_test.dart test/data_directory_test.dart test/about_update_test.dart test/p2_boundaries_test.dart`
Expected: All tests passed!

---

### Task 10: 全量回归对齐与发布级本地门禁验证

**Files:**
- Modify: 其余仅因旧视觉字面量（如 `36px` 顶栏高度、`sidebar-edge-handle` 键名、`settings-done` 关闭按钮）需要同步新契约的存量 Widget 测试（`test/ui_polish_test.dart`、`test/ui_review_test.dart`、`test/ui_revision_test.dart`、`test/export_exit_test.dart`）。

- [ ] **Step 1: 运行全量测试定位剩余旧视觉契约断言并逐一对齐**

Run: `flutter test`
将残留引用旧 `sidebar-edge-handle`、`shelf-search-button`、`settings-done` 的少量辅助回归步骤切换至 `sidebar-toggle`、常驻 `shelf-search`、`settings-close`，严禁削弱任何数据保存、组词门禁、崩溃恢复或导出校验断言。

- [ ] **Step 2: 执行代码格式化与静态分析门禁（`docs/版本控制与发布规范.md` §5.1）**

Run:
```powershell
dart format .
dart format --output=none --set-exit-if-changed .
flutter analyze
```
Expected: 格式 0 变化，`No issues found!`。

- [ ] **Step 3: 执行全量单元与 Widget 测试门禁**

Run: `flutter test`
Expected: 全量测试 100% 通过，0 失败。

- [ ] **Step 4: 执行 Windows Release 编译与安装包版本校验**

Run:
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tool/fix_plugin_symlinks.ps1
flutter build windows --release
```
Expected: 编译成功生成 `build\windows\x64\runner\Release\no_white_writer.exe`（产品版本 `0.3.5`）。

- [ ] **Step 5: 检查 Git 工作树纯净度（确认无未清理的临时字体解压目录或多余构建杂项）**

Run: `git status`
Expected: 分支为 `feature/ui-visual-refresh`，无多余未跟踪垃圾文件，准备就绪可提交并发起合入 `develop` 的 PR。
