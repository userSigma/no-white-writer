# UI Review Remediation Implementation Plan

> Execute incrementally with test-driven-development. Respect existing dirty worktree; never reset, commit or push.

**Goal:** Resolve the approved UI review findings by priority, preserve the quiet writing identity, and verify with tests plus native Windows rendering.

**Architecture:** Extend the existing AppThemeData / LiveFluentThemeScope tokens, reuse the app menu grammar, keep current controllers and draft guards. No new runtime dependencies or broad state-management rewrite.

**Stack:** Flutter 3.47.7 / Dart 3.13.5, fluent_ui 4.17.0, material_ui 1.8.0, flutter_test, Windows native audit helper.

## Task 1 — Contrast and shared surfaces (P1)

Files: [app_theme.dart](<../../../lib/ui/theme/app_theme.dart>), [tokens.dart](<../../../lib/ui/theme/tokens.dart>), [theme_contrast_test.dart](<../../../test/theme_contrast_test.dart>) and [monochrome_test.dart](<../../../test/monochrome_test.dart>).

- [x] Add tests exposing #AAAAAA body contrast, dark accent contrast, selection readability, independent opaque menu/card surfaces and custom accent button text.
- [x] Run the tests and observe behavioral assertion failures on current code.
- [x] Add actual-contrast-based derived colors; keep content background and brand accent unchanged. Expected getters: `menuSurface`, `cardSurface`, `accentText`, `accentForeground`, `selectionColor`, `hoverSurface`, `activeSurface`; token accessors use corresponding Color helpers.
- [x] Keep menu/acrylic background/fallback identical to the new menu surface, not identical to content background. Update old assertions only where the newly approved visual contract replaces them.
- [x] Run theme and monochrome regressions.

## Task 2 — Menu engine and catalog states (P1/P3)

Files: [context_menu.dart](<../../../lib/ui/context_menu.dart>), [menu_surface.dart](<../../../lib/ui/menu_surface.dart>), [chapter_catalog_menus.dart](<../../../lib/ui/chapter_catalog_menus.dart>), [chapter_pane.dart](<../../../lib/ui/chapter_pane.dart>), affected menu/catalog tests.

- [x] Add failing tests for left-aligned labels, pointer-vs-keyboard focus, hover submenu, ArrowRight/ArrowLeft/Escape, destructive grouping, temporary context target and current chapter legibility.
- [x] Preserve existing action identifiers, disabled/checked behavior, edge clamping, focus restoration, live theme behavior and deletion confirmation.
- [x] Implement one neutral menu grammar, bright accessible checked/active accents, delayed hover submenu without modal pointer barriers trapping the parent, and clear temporary context targets when dismissed.
- [x] Add Tooltip to more buttons and clipped titles; respect text scaling and reduced motion.
- [x] Run menu/catalog regression suites.

## Task 3 — Editable-text menus and selection (P1)

Files: [editor_page.dart](<../../../lib/ui/editor_page.dart>), [text_context_menu.dart](<../../../lib/ui/text_context_menu.dart>), [app.dart](<../../../lib/app.dart>), new text-menu regression tests.

- [x] Add failing tests that inspect actual EditableText selection color, opaque menu surface, selectable action states, read-only behavior and clipboard effects.
- [x] Bind selection colors to AppThemeData. Replace transparent Material menu presentation with the shared app grammar while preserving Flutter editable callbacks and anchor placement.
- [x] Test title/body selection in light, dark and mid-gray themes, copy/paste/select-all and menu dismissal.

## Task 4 — Shelf density and compact header (P2)

Files: [shelf_page.dart](<../../../lib/ui/shelf_page.dart>), [hover_actions.dart](<../../../lib/ui/hover_actions.dart>), [shelf_layout_feedback_test.dart](<../../../test/shelf_layout_feedback_test.dart>), focused layout regression tests.

- [x] Add failing tests for full volume/chapter + word metadata in a 165px card, more-button placement, theme-derived card surface, reduced-motion durations, and 900px header layout with full statistics.
- [x] Split card metadata into readable lines without reducing font size or changing the approved card dimensions. Make search/title/stats layout responsive and add full-title tooltips.
- [x] Apply semantic theme surfaces and reduced-motion settings.
- [x] Run shelf, hover, and operation-guard tests.

## Task 5 — Settings, feedback and tooltip (P2/P3)

Files: [settings_menu.dart](<../../../lib/ui/settings_menu.dart>), [settings widgets](<../../../lib/ui/settings/>), [editor_page.dart](<../../../lib/ui/editor_page.dart>), [window_title_bar.dart](<../../../lib/ui/window_title_bar.dart>) only if needed, [builtin_packs.dart](<../../../lib/core/i18n/builtin_packs.dart>) only for new messages, affected tests.

- [x] Add failing tests for theme preview, bounded dropdown height, reduced-size window, read-only path copy menu/button, lower titlebar tooltip and compact collapsed status access.
- [x] Keep settings navigation/actions stable; add preview, bounded menus and semantic category states. Preserve save errors, pending export directory and modal close guards.
- [x] Show compact status access only when the sidebar is hidden; avoid duplicate persistent status bars or duplicate content editors.
- [x] Keep window controls available during modal dialogs.
- [x] Run settings/sidebar/export/titlebar regressions.

## Task 6 — Integration and native acceptance

- [x] Run `flutter test` and `flutter analyze`; diagnose every fresh failure before changing unrelated code.
- [x] Run `flutter build windows --release --no-pub`.
- [x] Launch only owned audit processes with independent NWW_DATA_ROOT. Capture light/dark/gray selected text and menus, hover/focus/submenus, shelf at 900px, preview/settings/dropdowns, readonly path copy and collapsed feedback.
- [x] Inspect screenshots, ensure process cleanup, review the incremental diff and verify the user's original changes remain.
- [x] Update this checklist with actual command outcomes, artifact paths and remaining limitations; complete the goal only after the acceptance evidence is collected.

## 实际交付与验证（2026-11-12）

### 已完成的修复

- P1：正文、表单和只读路径使用统一选区配色及不透明菜单；深色弹层与黑色内容区分层，自定义主题文字及危险态按实际对比度适配。颜色回归覆盖 16 个灰阶背景 × 6 个强调色，共 96 种组合。
- P2：165×220 书卡保持原尺寸和字号，卷章／字数拆行，更多按钮移出统计行；900px 书架标题统计完整、搜索弹性排列；增加实时写作预览、限高下拉及收起侧栏后的轻量保存／字数反馈。
- P3：菜单统一左对齐、表面和行高，区分鼠标与键盘进入，支持 240ms 悬停子菜单及左右／Esc 返回；右键章节目标临时标记、完整标题及更多操作提示、下置设置 Tooltip、只读路径复制入口、删除危险态和二次确认。
- 原生复验发现书架删除项漏接危险态，补充两个真实失败回归后修复，并验证书架键盘菜单入口的初始焦点；随后重新运行全部门禁。

### 最终门禁

| 命令／检查 | 结果 | 本机证据 |
|---|---|---|
| `flutter test --no-pub --reporter expanded` | 560 项通过，72 秒 | [测试日志](<../../../.devdata/ui-style-review-20261112/fixed-full-test.log#L567>) |
| `flutter analyze --no-pub` | No issues found，8.3 秒 | [静态检查日志](<../../../.devdata/ui-style-review-20261112/fixed-analyze.log#L3>) |
| `flutter build windows --release --no-pub` | 构建成功，69.4 秒 | [构建日志](<../../../.devdata/ui-style-review-20261112/fixed-build.log>) · [可执行文件](<../../../build/windows/x64/runner/Release/no_white_writer.exe>) |
| `git -c core.whitespace=cr-at-eol diff --check` | 通过 | Windows 换行按文件原格式保留 |

保留当前分支原有未提交修改；未创建 Git 提交或推送，未引入新的运行依赖。

### 原生视觉证据

截图按本轮场景分别保存在本机忽略目录，修前图与修后图分开；以下均已打开检查。最后补丁构建完成后再次复验了书架危险项和键盘入口。

| 场景 | 证据 |
|---|---|
| 浅色选区与不透明正文菜单 | [选区／菜单](<../../../.devdata/ui-style-review-20261112/fixed-editor-light-final/a04-right.png>) |
| 深色目录子菜单与正文选区 | [子菜单](<../../../.devdata/ui-style-review-20261112/fixed-editor-dark-final/a04-key.png>) · [正文菜单](<../../../.devdata/ui-style-review-20261112/fixed-editor-dark-final/a13-right.png>) |
| 中灰自定义主题 | [选区／菜单](<../../../.devdata/ui-style-review-20261112/fixed-editor-gray-final/a04-right.png>) |
| 900px 书架、拆行统计与危险分组 | [最终书架菜单](<../../../.devdata/ui-style-review-20261112/fixed-shelf-delete-final/a02-hover.png>) |
| 书架键盘菜单首项高亮 | [键盘入口](<../../../.devdata/ui-style-review-20261112/fixed-shelf-keyboard-final-v2/a02-key.png>) |
| 设置提示避开窗口控制 | [下置 Tooltip](<../../../.devdata/ui-style-review-20261112/fixed-shelf-dark-final/a01-hover.png>) |
| 900px 设置写作预览、完成按钮可达 | [设置预览](<../../../.devdata/ui-style-review-20261112/fixed-settings-small-final/00-initial.png>) |
| 字号下拉限高滚动 | [字号弹层](<../../../.devdata/ui-style-review-20261112/fixed-settings-dark-dropdown-final/a02-click.png>) |
| 只读导出路径选区及复制菜单 | [只读复制](<../../../.devdata/ui-style-review-20261112/fixed-settings-path-selected-final/a05-dright.png>) |
| 侧栏隐藏后的轻量反馈 | [保存点／字数](<../../../.devdata/ui-style-review-20261112/fixed-editor-light-final/a06-click.png>) |

### 验收方法与覆盖边界

- 使用独立 `NWW_DATA_ROOT` 合成作品及设置，只启动、操控和关闭本轮拥有的进程；所有原生验收进程正常退出。
- 原生截图为 Windows DPI120（125%）下 900／1100／1280 逻辑宽度。本轮未重跑完整的多屏、150%／200% 原生矩阵、IME 与撤销重做人工体验；Widget 回归包含文本放大与菜单行高保护。
- 交互采用限定当前验收窗口的消息投递，截图前校验窗口归属与遮挡；选区通过实际菜单“全选”形成，非硬件拖选验证。剪切、复制、粘贴、全选回调及正文不变／变化语义另有 Clipboard mock 回归覆盖。
- 保留自动保存、IME 组合态、跨章／卷操作、导出目录草稿、关闭守卫、窗口控件及错误反馈的既有回归；本次全套 560 项包含这些保护。

