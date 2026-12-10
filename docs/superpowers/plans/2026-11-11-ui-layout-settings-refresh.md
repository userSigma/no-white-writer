# UI Layout & Categorized Settings Implementation Plan

**Goal:** 在 develop 派生的 feature/ui-layout-settings-refresh 上完成用户指定的五项界面调整，保留写作、设置保存和导出行为。

**Architecture:** 沿用现有 Flutter/Fluent UI、主题 token、依赖注入和 SettingsController。卡片网格共享 165 逻辑像素宽度，3:4 比例保持；标题栏复用已有 PNG Logo。书籍工作区的目录 footer 去掉横线并左对齐。设置仍采用共用的模态 ContentDialog，新增可切换分类的左右布局，目录草稿及退出守卫保持在父 State。

**Tech Stack:** Flutter / Dart、fluent_ui、flutter_test；不新增依赖。

## 设计决定

- 75% 指外框宽高由 220×293⅓ 调整为 165×220；保留字体和点击目标可读性，新建卡片同步缩放。
- 新 Logo 使用 assets/branding/app_icon.png，与现有 Windows ICO 同源。
- “书籍界面侧栏”指打开一本书后的目录侧栏；书架现有工具行设置入口保留。
- 设置左栏为“外观”“编辑器”“文件与导出”“关于”；默认外观。外观容纳语言与主题，编辑器容纳字号/行距/自动缩进/段间空行，目录操作归文件与导出，版本说明归关于。
- 桌面弹窗宽 800、高不超过 640；分类栏约 144 宽，内容区域独立滚动；小窗口仍左右排列，标签及控件改为上下组合。关闭及完成按钮固定可达。
- 分类切换只影响展示，不触发保存、丢弃目录草稿或重建控制器。保存失败/通知在分类外显示，任何分类都可重试。

## Task 1 — 卡片、Logo、侧栏

Files: lib/ui/shelf_page.dart、lib/ui/window_title_bar.dart、lib/ui/editor_page.dart、pubspec.yaml；test/shelf_layout_feedback_test.dart、test/ui_revision_test.dart、test/custom_titlebar_test.dart、test/sidebar_footer_test.dart。

- [x] 先修改尺寸断言为 `165`、`220`，断言 PNG Image.asset、侧栏设置左对齐及 footer 无横线，执行定向测试看到 RED。
- [x] 网格宽度共享常量 `const double _bookCardWidth = 165;`，按宽度加现有间距计算列数。资源加入 flutter.assets，WindowBrand 使用保持比例的 Image.asset。去掉 footer 上方单像素容器及设置前的 Spacer。
- [x] 运行定向测试验证 GREEN，覆盖宽窄侧栏、长标题、菜单及新建卡片。

## Task 2 — 双栏分类设置

Files: lib/ui/settings_menu.dart、lib/ui/settings/settings_categories.dart、lib/core/i18n/builtin_packs.dart；test/settings_menu_test.dart、test/ui_polish_test.dart。

- [x] 新增分类几何/切换测试，覆盖 1280、900、360×640、600×480 和大字布局；确认旧实现 RED。
- [x] 分类以枚举维护，选中项以有 selected 语义的 Button 显示，内容只渲染当前分类；导航及右栏独立滚动，左右栏用细竖线区分。
- [x] 将现有字段按上述分类分组，不修改控制器存储接口及目录关闭保护；标题、关闭和完成仍位于固定区。
- [x] 更新原单列测试，通过真实分类按钮进入编辑器及导出项，回归自定义主题管理、保存失败重试、目录选择阻止关闭、Esc 弹层优先关闭、主题/语言实时更新及设置重开落盘。

## Task 3 — 集成验证

- [x] 对本次涉及的 16 个 Dart 文件执行 `dart format --output=none --set-exit-if-changed`，预期 0 changed。
- [x] `flutter analyze --no-pub` 预期 No issues found。
- [x] `flutter test --reporter expanded` 预期 All tests passed。
- [x] `flutter build windows --release` 验证构建；在具备运行条件时遵循 docs/env.md 的普通启动校验。
- [x] 保留原文件 CRLF/LF 约定，执行 `git -c core.whitespace=blank-at-eol,blank-at-eof,space-before-tab,cr-at-eol diff --check`，检查仅含本需求相关改动，更新 README。

不提交、不推送，不修改用户真实作品数据。

## 验证记录（2026-11-11）

- 测试先 RED：旧卡片/图标/侧栏 33 通过、17 预期失败；旧设置双栏测试实测宽 560，而目标为 800。
- 最终 `flutter test --reporter expanded`：470 项全部通过，含小窗口、1.5/2 倍字号、英文分类、保存失败跨分类重试；无 tap miss 或布局异常。
- `flutter analyze --no-pub`：No issues found；16 个涉及文件格式检查 0 changed。
- `flutter build windows --release`：构建成功。
- `tool/verify_normal_startup.ps1`：普通目录解压启动成功，窗口标题正确、退出码 0；23 个发布文件匹配，8 个已有作品文件哈希不变。
- Flutter 3.47.7 测试资源缓存只看 mtime；CAS 工具保留 mtime 导致新增 Logo 未被识别。仅移除生成的 `build/unit_test_assets/AssetManifest.bin` 后，真实 PNG 资源重建并通过测试；无需清理项目或改依赖。
