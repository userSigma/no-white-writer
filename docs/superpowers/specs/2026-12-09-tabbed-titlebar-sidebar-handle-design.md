# 浏览器式标签顶栏与侧栏边缘触发器设计

日期：2026-12-09  
分支：`feature/tabbed-titlebar-sidebar-handle`（自 `develop` 签出）

## 目标与需求

1. **顶栏浏览器式标签页布局**：
   - 将应用合并式自绘顶栏升级为浏览器式标签页栏，沿用单一 `36px` 顶栏与右侧 `WindowControls`（`— □ ×`）。
   - 主页左上角应用 Logo（`assets/branding/app_icon.png`）与「不白写作」标题固定为最左侧不可关闭标签页，点击可从任意书籍工作区返回主页（书架）。
   - 每开启一本新书，在标签栏追加并激活一个对应的新标签页；已打开的书再次从书架打开时直接切换到其已有标签页（单书单标签，避免双写冲突）。
   - 同一本书内切换章节、新建卷/章、重命名或移动目录均在当前书籍标签页内完成，不新建标签页。
   - 冷启动仅打开固定的「不白写作」主页标签页（延续既有“启动进书架”行为）。

2. **取消编辑页左上角侧栏按钮并改为侧栏右边缘居中触发器**：
   - 移除编辑界面顶栏左上角原侧栏展开/收起按钮及返回书架按钮（消除与标签页布局的冲突）。
   - 在编辑区内容层新增窄短竖条样式的侧栏触发器，垂直居中于侧栏右边缘：
     - 侧栏展开时紧贴侧栏右边界正中，点击收起；
     - 侧栏收起时随过渡动画停靠在编辑区左边界正中，点击展开；
     - 默认低存在感浅色常驻，悬停或键盘聚焦时高亮并显示提示；支持鼠标点击与键盘触发。
   - 侧栏收起后的轻量保存状态与字数反馈（状态点 + 字数 + Tooltip）移至编辑区右下角轻量悬浮显示；侧栏展开后隐藏，继续由侧栏底部 `sidebar-footer` 承接。

## 架构方案

采用**统一外壳 `WorkspaceShell` + `WorkspaceTabsController` + 复用单 `EditorController`（切标签即保存）**：

- **`WorkspaceTabsController`（`lib/state/workspace_tabs_controller.dart`）**：
  - 维护已打开书籍标签列表 `List<BookTab>`（`bookId` + `title`）与当前激活标识 `activeBookId`（`null` 表示激活固定主页标签）。
  - 提供 `openOrActivate`（去重打开或激活）、`activateHome`、`activateBook`、`closeBook`（关闭激活标签时优先切至右侧相邻标签，其次左侧标签，无书籍标签时回退主页）、`syncFromLibrary`（同步书名修改与删除移除）。
  - 仅管理纯内存标签状态，不直接读写磁盘；冷启动始终为空书籍标签且主页激活。

- **`WorkspaceShell`（`lib/ui/workspace_shell.dart`）**：
  - 显式接收各控制器与服务依赖（不持有 `AppContext`，延续既有页面边界约定）。
  - 顶部渲染单一 `WindowTitleBar`（包含 `WindowTabStrip` 标签栏 + 空白可拖动区 + 托管窗口控制占位）。
  - 下方内容区按当前激活状态直接挂载 `ShelfPage` 或以 `ValueKey('editor-tab-${book.id}')` 区分的 `EditorPage`（内嵌模式，不重复绘制 `WindowTitleBar`），不使用 `Offstage` 保活含 `OverlayPortal` 的 `ShelfPage`，避免桌面端语义树重挂导致 `flutter_windows.dll` 访问冲突；同时记录首帧恢复提示与自动设置消费状态，避免往返主页重复弹窗。
  - 串行化处理一切标签切换与关闭操作，复用既有数据安全守卫：
    - 导出进行中（`exporter.busy`）、输入法组词中（`editor.isComposing`）或界面内联草稿提交失败（`!await uiGuards.flush()`）时拒绝切换/关闭，且不抢夺输入框焦点；
    - 切往其他书籍标签前先 `editor.flush()`，切往主页或关闭激活书籍标签前先 `editor.close()`；保存失败时停留在当前标签并保留错误提示，绝不丢字；
    - 切换到已打开书籍标签时通过 `library.openBook(summary)` 加载最新索引，并由 `WorkspaceController` 自动定位到 `lastOpenedChapterId`。
  - 监听 `LibraryController`：在 `!library.loading` 时调用 `tabs.syncFromLibrary(library.books)`，同步书架改名并自动移除已删除书籍的标签；同步更新窗口标题（主页为「不白写作」，书籍页为「不白写作 — 书名 · 章名」）。
  - 支持 `Ctrl+W` 关闭当前激活的书籍标签（主页标签无操作）；支持点击关闭按钮或鼠标中键关闭任意书籍标签（非激活标签直接移除，不抢占当前编辑态）。

- **浏览器式标签顶栏（`lib/ui/window_title_bar.dart`、`lib/ui/window_tab_strip.dart`、`lib/ui/theme/app_theme.dart`、`lib/ui/theme/tokens.dart`）**：
  - 在 `AppThemeData` 新增 `tabBarSurface`（内置浅色 `#F4F0E8`、内置深色 `#141518`、自定义主题按背景派生并由 `_legibleFill` 保证对比度），同时确保 `bodyText` 与 `mutedText` 在 `tabBarSurface` 上维持 WCAG ≥ 4.5:1 可读性。
  - `WindowControls` 底色同步适配顶栏表面色，全屏隐藏及模态窗口可关闭能力不变；多实例提示窗口 `_AlreadyRunningApp` 沿用现有 `WindowBrand` 顶栏。
  - `WindowTabStrip` 布局：
    - 最左侧固定主页入口（`ValueKey('tab-home')`，内含 `ValueKey('window-brand')` 的 `22×22` Logo 与「不白写作」文字，不可关闭）：承担主页标签页点击返回功能，但视觉保持扁平标题栏品牌样式（无标签卡片框、无顶部强调条、顶栏底部分隔线连续贯通），位于书籍页时悬停给出柔和反馈；右侧分隔槽位始终保留固定宽度，仅在隐藏时切换透明色，避免切换激活标签时书籍页签发生横向位移；
    - 右侧依次排列书籍标签（`ValueKey('tab-book-<id>')`，内含单行省略书名与关闭按钮 `ValueKey('tab-close-<id>')`）；每个书籍标签宽在 `112–168px` 间自适应，溢出时支持横向滚动（含鼠标滚轮横滚）；激活与非激活态维持同一节点结构且选区与关闭按钮为平级语义节点，避免语义树重挂；
    - 激活书籍标签与未激活悬停高亮形态保持完全相同的胶囊尺寸与圆角（`5px` 圆角、`Clip.antiAlias` 裁切、四周内边距与书名左缩进一致、无外框线），采用 `paperOrInk(context)` 底色（浅色白底）并在距左边界 `6px` 处绘制竖向圆角强调提示条（宽 `3px`、高 `16px`，不侵占圆角区域）；非激活书籍标签悬停显现主题柔和底色；
    - 所有标签右侧至窗口控制按钮之间始终保留至少 `48px` 宽的 `ValueKey('window-drag-area')` 可拖动/双击最大化空白区。
  - 点击标签或关闭按钮不主动 `requestFocus()`，确保组词期间误点顶栏不会中断中文输入法候选。

- **错误日志与崩溃捕获（`lib/core/logging/app_logger.dart`、`lib/core/logging/error_reporting.dart`、`lib/main.dart`、`lib/app.dart`、`windows/runner/main.cpp`）**：
  - `AppLogger` 在日志目录内除 `app.log` 外独立维护滚动 `error.log`（`512 KB × 5` 份），通过 `recordError` 同步落盘时间戳、进程 PID、异常类型与消息、上下文及完整多行堆栈。
  - `main.dart` 通过 `runZonedGuarded` + `installGlobalErrorHandlers` 接管 `FlutterError.onError`、`PlatformDispatcher.instance.onError` 及未捕获 Zone 异常，Release 模式配置安全回退 `ErrorWidget.builder`；`NoWhiteWriterApp` 监听未捕获异常并弹出非阻塞提示条（含「打开日志目录」按钮）。
  - `windows/runner/main.cpp` 注册 `SetUnhandledExceptionFilter`，发生原生崩溃（如 `0xC0000005`）时直接向 `<dataRoot>\logs\error.log` 追加异常码、故障模块+偏移与回溯栈帧。

- **侧栏边缘触发器与角落悬浮状态（`lib/ui/editor_page.dart`、`lib/ui/sidebar_edge_handle.dart`）**：
  - `EditorPage` 新增可选参数 `showTitleBar`（默认 `true`，便于既有独立单测或无壳挂载场景继续工作；在 `WorkspaceShell` 中传 `false`）。独立模式下不再在顶栏放置原侧栏按钮与返回按钮，避免与新交互冲突。
  - 在 `EditorPage` 主体 `Stack` 内（正文与窄窗遮罩之上）放置 `SidebarEdgeHandle`（`ValueKey('sidebar-edge-handle')`）：
    - `left: paneWidth * value`（与 `SidebarValueBuilder` 同一时钟同步，展开停在 `paneWidth`、收起停在 `0`、过渡中平滑跟随）；
    - 垂直居中，点击热区宽 `16px`、高 `56px`；内部可见窄短圆角竖条常态 `4×36px`，悬停/键盘聚焦/按下时轻度变宽提亮（`5×44px`），带 `Tooltip`（「收起目录侧栏」/「展开目录侧栏」）和完整 `Semantics`；
    - 点击同样经过 `_carrierBlocked` 与 `_paneDraft.flush()` 守卫，绝不在组词时抢焦点；宽屏（`≥ 1200`）仍将折叠偏好持久化至 `settings.json`，窄窗（`< 1200`）继续兼容遮罩点击与 `Esc` 收起。
  - 仅在 `!_paneOpen`（侧栏收起）时，于编辑区右下角渲染轻量悬浮胶囊 `ValueKey('editor-compact-status')`（状态色点 + `ValueKey('editor-compact-word-count')` 字数 + `Tooltip` 完整状态描述），与居中 `760px` 正文互不遮挡；侧栏展开后隐藏，由 `sidebar-footer` 显示完整状态与设置入口。

## 边界与兼容性

- `ShelfPage` 支持可选 `showTitleBar` 与 `onOpenBook` 回调：在 `WorkspaceShell` 内由壳打开标签页；独立挂载时保持向后兼容。
- `main.dart` 的 `NWW_DEV_PAGE=editor|catalog` 通过 `WorkspaceShell` 预打开首本书的标签页（或传初始书籍），保证验收入口也能看到完整标签顶栏。
- 不修改磁盘文件格式、索引结构、导出格式、编号逻辑或自动保存防抖时长。

## 验收标准

1. **单元测试**：覆盖 `WorkspaceTabsController` 打开、去重、激活、关闭激活/非激活/相邻回退、书名同步、删除移除与重置。
2. **Widget 回归测试**：
   - 浏览器式顶栏：固定不可关闭主页标签（Logo + 不白写作）、开多本书生成多标签、同书切章不新建标签、重复打开切到已有标签、点主页标签回书架、关闭标签回退与保存/组词/草稿/导出守卫、改名与删书同步、多标签溢出后仍可拖动窗口、浅色/深色/自定义中灰主题对比度达标；
   - 侧栏边缘触发器：编辑页顶栏无侧栏按钮、窄短竖条垂直居中并跟随侧栏右缘（展开在 `paneWidth`、收起在 `0`、过渡中平滑移动）、宽/窄窗均可展开收起、组词与草稿失败守卫有效、折叠偏好落盘；
   - 编辑区右下角紧凑状态：仅收起侧栏时可见、实时更新字数与状态点、展开后隐藏且与页脚不重复。
3. **全量门禁**：`dart format --output=none --set-exit-if-changed .`、`flutter analyze`、`flutter test` 全部通过，且 `flutter build windows --release` 构建成功。
