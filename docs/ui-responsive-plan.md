# 响应式 / 窄屏适配方案

**状态**：设计方案，未落地代码。

**目标**：为未来移动端 / 窄屏形态预留可行路径，在不破坏当前桌面体验的前提下，定义统一断点、布局策略与组件适配清单。

---

## 一、现状与问题

### 1.1 当前断点（分散且语义不一）

项目现已为 **桌面优先** 设计，窗口最小尺寸由 900×600 放宽至 **800×600**，现有响应式逻辑散落各处：

| 断点 | 位置 | 用途 |
|------|------|------|
| `< 1000` | `hover_actions.dart:29` | 窄屏时悬浮操作常驻可见（触屏友好） |
| `< 760` | `shelf_page.dart:442` | 书架搜索栏缩短、工具栏紧凑 |
| `< 400` | `settings_row.dart:21` | 设置行标签/控件纵向堆叠 |
| `< 320` | `custom_theme_section.dart:166` | 自定义主题色块单列 |
| `< 260` | `export_directory_section.dart:192` | 导出目录路径截断显示 |

**问题**：
- 无统一断点体系，数值硬编码于各组件。
- 语义混乱：`< 760` 与 `< 400` 都是"紧凑"，但处理粒度不同。
- 部分逻辑（如 `< 1000`）实际服务触屏交互，与窗口宽度耦合过强。

### 1.2 平台检测

`platform_services_io.dart:21` 定义 `_isDesktop`（Windows / macOS / Linux），窗口 API 仅桌面调用。移动端构建通过但未实装 UI 适配。

---

## 二、断点体系（设计 token）

借鉴 Material Design / Tailwind 断点命名，定义 **四档宽度断点**（单位 dp / 逻辑像素）：

| 名称 | 阈值 | 适用场景 | 对应设备 |
|------|------|----------|----------|
| **compact** | < 600 | 单列布局、浮层导航、触屏优先 | 手机竖屏、折叠态 |
| **medium** | 600–839 | 双列、侧栏可折叠 | 手机横屏、小平板竖屏 |
| **expanded** | 840–1199 | 侧栏常驻、多列内容 | 平板横屏、小窗桌面 |
| **large** | ≥ 1200 | 宽屏布局、多区块并列 | 桌面主力屏幕 |

**实现建议**：
```dart
// lib/ui/breakpoints.dart
class Breakpoints {
  const Breakpoints._();
  
  static const double compact = 600;
  static const double medium = 840;
  static const double large = 1200;
  
  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;
  
  static bool isMedium(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= compact && w < medium;
  }
  
  static bool isExpanded(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= medium && w < large;
  }
  
  static bool isLarge(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= large;
}
```

---

## 三、布局策略

### 3.1 书架（ShelfPage）

| 断点 | 布局 |
|------|------|
| **large** (≥1200) | 5 列卡片，搜索/排序/新建平铺顶栏 |
| **expanded** (840–1199) | 3–4 列卡片，搜索栏略缩短 |
| **medium** (600–839) | 2 列卡片，搜索栏折叠为图标按钮、弹出浮层 |
| **compact** (<600) | 2 列卡片（最小列数），标题/统计/操作纵向堆叠 |

**关键决策**：
- 当前 `< 760` 的搜索栏紧凑逻辑保留，但改用 `Breakpoints.isMedium` 判断。
- 新建书按钮始终可见（移动端触屏友好）。

### 3.2 编辑器（EditorPage）

| 断点 | 侧栏 | 标题栏 | 状态栏 |
|------|------|--------|--------|
| **large/expanded** | 宽屏常驻（280dp） | 独立顶栏，标题+字数+保存状态横排 | 底栏显示状态点+标签+字数 |
| **medium** | 浮层抽屉，手势/按钮切换 | 同上，但标题略短 | 同上 |
| **compact** | 全屏编辑模式，目录/卷章通过底部 tab 切换 | 标题/字数纵向堆叠，窗口按钮置于汉堡菜单 | 状态点+精简标签（如"未保存 3字"） |

**关键决策**：
- 当前 `< 1000` 时侧栏已折叠为浮层（`chapter_pane.dart` + `sidebar_transition.dart`），逻辑正确，改用 `Breakpoints.isCompact` 语义化。
- `_compactStatus` 已实现紧凑状态栏（`editor_page.dart:508`），在 `< 600` 时启用。

### 3.3 设置弹窗（SettingsDialog）

| 断点 | 布局 |
|------|------|
| **large/expanded** | 固定 800×430，左侧分类列（144dp）+ 右侧内容区 |
| **medium** | 同上，但弹窗宽度收窄至 600，分类列 88dp |
| **compact** | 全屏模态，顶部 tab 切换分类，内容区单列滚动 |

**当前问题**：
- 设置弹窗锁死 800×430（`settings_menu.dart:268`），已删除永假的 `compact < 500` 分支。
- 未来需真正响应式：`< 600` 时切换为全屏模态 + 顶部导航，而非死守固定宽度。

### 3.4 窗口标题栏（WindowTitleBar）

| 断点 | 策略 |
|------|------|
| **large/expanded** | 标题居左，三按钮（最小化/最大化/关闭）居右 |
| **medium/compact** | 移动端隐藏窗口按钮，标题栏改为 AppBar + 返回导航 |

**平台区分**：
- 桌面（`_isDesktop`）保留自定义标题栏 + 窗口按钮。
- 移动端（iOS / Android）使用原生 AppBar，不绘制窗口控件。

---

## 四、组件适配清单（优先级排序）

### 高优先级（移动端核心流程）

1. **书架卡片网格**（`shelf_page.dart`）  
   → 单列 / 双列自适应，卡片触摸热区 ≥44dp。

2. **侧栏折叠与浮层**（`chapter_pane.dart` + `sidebar_transition.dart`）  
   → 已实现 `< 1000` 折叠逻辑，改用 `Breakpoints.isCompact/isMedium`。

3. **编辑器状态栏**（`editor_page.dart:508 _compactStatus`）  
   → `< 600` 时启用紧凑布局，已有基础实现。

4. **设置弹窗**（`settings_menu.dart`）  
   → `< 600` 时切换为全屏模态 + 顶部 tab 导航（需重构）。

5. **触屏友好的悬浮操作**（`hover_actions.dart`）  
   → 当前 `< 1000` 常驻可见，逻辑正确，改用断点常量。

### 中优先级（体验优化）

6. **搜索栏折叠**（`shelf_page.dart:442`）  
   → `< 840` 时搜索图标化、弹出浮层输入。

7. **设置行纵向堆叠**（`settings_row.dart:21`）  
   → `< 600` 时标签/控件纵向排列（已有 `< 400` 逻辑，统一到断点）。

8. **自定义主题色块单列**（`custom_theme_section.dart:166`）  
   → `< 600` 时色块单列显示（已有 `< 320` 逻辑，统一）。

9. **导出目录路径截断**（`export_directory_section.dart:192`）  
   → `< 600` 时路径截断 + Tooltip 完整显示。

### 低优先级（边缘场景）

10. **窗口标题栏移动端适配**（`window_title_bar.dart`）  
    → 移动端隐藏窗口按钮，改用原生 AppBar（需平台判断）。

11. **上下文菜单触屏优化**（`context_menu.dart`）  
    → 移动端长按触发，菜单项高度 ≥48dp（Material 触摸标准）。

12. **拖拽交互降级**（`catalog_drag_interaction.dart` / `chapter_drag_interaction.dart`）  
    → 移动端禁用拖拽排序，改用编辑模式 + 上移/下移按钮。

---

## 五、实施路径（分阶段）

### 阶段 0：断点体系建立（技术债偿还）

- 新建 `lib/ui/breakpoints.dart`，定义四档断点常量与判断函数。
- 全局替换散落的 `< 1000` / `< 760` / `< 400` 等硬编码，改用 `Breakpoints.isCompact()` 等语义化调用。
- **不改变行为**，纯重构，测试全绿。

### 阶段 1：书架与编辑器窄屏优化（移动端 MVP）

- 书架卡片 2 列（最小列数，`< 600` 时保持双列布局）。
- 侧栏折叠逻辑精细化（已有浮层，补充全屏编辑模式）。
- 编辑器状态栏紧凑化（已有 `_compactStatus`，补充字数/标题堆叠）。
- **目标**：手机竖屏下书架可浏览、编辑器可写作。

### 阶段 2：设置与导航适配（完整移动端）

- 设置弹窗全屏模态 + 顶部 tab 导航（重构 `settings_menu.dart`）。
- 搜索栏图标化折叠。
- 窗口标题栏移动端降级为原生 AppBar。
- **目标**：移动端完整功能可用，无横向溢出。

### 阶段 3：触屏交互优化（用户体验）

- 所有可点击元素触摸热区 ≥44dp（Material）/ 48dp（iOS HIG）。
- 上下文菜单长按触发，菜单项高度适配触屏。
- 拖拽排序降级为编辑模式按钮。
- **目标**：触屏操作流畅，无误触。

---

## 六、技术约束与风险

### 6.1 FluentUI 移动端支持

`fluent_ui` 包主要面向桌面，部分控件（如 `ComboBox`、`DatePicker`）在移动端表现未知。需：
- 保留 FluentUI 桌面样式。
- 移动端降级为 Material / Cupertino 原生控件（通过 `Platform.is*` 判断）。

### 6.2 测试覆盖

当前测试以 900×600 / 1280×820 两档为主，引入 `< 600` 断点后需补充：
- 480×800（手机竖屏）测试用例。
- 触屏手势测试（长按、滑动）。

### 6.3 性能考量

移动端 GPU / 内存受限，需：
- 避免过度重绘（`RepaintBoundary` 包裹卡片）。
- 长列表使用 `ListView.builder`（书架已实现，编辑器章节列表待确认）。

---

## 七、不做的事（明确排除）

1. **平板专属布局**：不为 iPad 等大屏平板单独设计，统一按 `expanded` / `large` 断点处理。
2. **横屏特殊优化**：手机横屏视为 `medium` 断点，不做旋转特判。
3. **动态字号缩放**：不根据屏幕宽度调整字号，保持用户设置的字号/行距不变（accessibility 优先）。
4. **窄屏桌面窗口**：800×600 是最小尺寸，不为 `< 800` 桌面窗口单独适配（用户可拖宽）。

---

## 八、参考资料

- [Material Design: Applying layout (Breakpoints)](https://m3.material.io/foundations/layout/applying-layout/window-size-classes)
- [Apple HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout)
- [Flutter Adaptive & Responsive Design](https://docs.flutter.dev/ui/layout/responsive/adaptive-responsive)

---

**最后更新**：2026-11-13  
**状态**：设计方案，未落地代码。待用户确认断点数值与优先级后，按阶段实施。
