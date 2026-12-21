# Android 平台适配与构建设计规范

日期：2026-12-16  
分支：`feature/android-platform-build`（自 `develop` 签出）  
适用仓库：`no-white-writer`（Flutter 3.50.2 / Dart ^3.14.2）

---

## 1. 目标与边界

### 1.1 里程碑定位
打造**手机端日常可用版** Android 应用，一次完成四块能力闭环：
1. **Android 宿主工程与品牌规格**：`android/` 工程、包名、最低系统版本、多语言应用名、Adaptive Icon、文件分享 `FileProvider` 与轻量原生通道。
2. **手机端日常写作体验**：沿用现有 `FluentApp` 极简书卷风与 4 套自定义主题体系，针对 `< 600dp` 手机竖屏改造单页栈导航、覆盖式目录抽屉、底部操作面板、全屏设置页、软键盘避让与键盘上方快捷写作条，以及 Android 系统返回手势/状态栏明暗跟随。
3. **Android 公共存储与零阻力导出**：作品主数据直存手机公共目录 `/storage/emulated/0/Documents/No White Writer`（卸载保留数据、支持第三方同步工具与桌面互通），首次启动强制引导授权；导出 TXT/EPUB 直存 `/storage/emulated/0/Download/不白写作` 并支持 Android 系统分享。
4. **规范签名与自动化 CI/CD**：Gradle 规范签名、`arm64-v8a` + `armeabi-v7a` 分包与 `.sha256` 校验、接入 `ci.yml` 构建门禁与 `release.yml` 同版发布。

### 1.2 明确不做（本轮范围边界）
- 不引入第二套 Material 3 页面壳或维护双份独立 UI 树；
- 不以 Google Play 商店上架为目标（因采用 `MANAGE_EXTERNAL_STORAGE` 公共目录直写方案，面向 GitHub Releases 直接分发）；
- 不修改现有桌面端（Windows / macOS / Linux）存储目录格式、多标签布局、交互快捷键与安装包流程。

---

## 2. 应用身份与系统兼容规格

| 项目 | 规格 | 说明 |
| :--- | :--- | :--- |
| `applicationId` / `namespace` | `io.github.usersigma.nowhitewriter` | 反向 GitHub 域名，发布后永久固定，保证后续覆盖升级 |
| `minSdk` | `26`（Android 8.0） | 兼顾老旧备用机与现代 Flutter 生态 |
| `compileSdk` / `targetSdk` | 跟随 Flutter 3.50.2 默认（SDK 36） | Android 15/16 Edge-to-Edge 与预测性返回兼容 |
| 应用名称 | 默认 `No White Writer`，`values-zh` 为 `不白写作` | 跟随系统语言显示 |
| 版本映射 | `versionName` = `X.Y.Z`，`versionCode` = `N` | 直接读取 `pubspec.yaml` 的 `version: X.Y.Z+N` |
| 屏幕方向 | 竖屏 + 横屏自由旋转 | 手机竖屏走 `compact (< 600dp)`，横屏/平板走 `medium/expanded` |
| 启动模式 | `android:launchMode="singleTop"` | 配合 `android:windowSoftInputMode="adjustResize"` 保证软键盘精确压缩视口 |
| 桌面图标 | Adaptive Icon（前景 + 暖白背景）+ 传统 `mipmap-*` | 扩展 [generate_app_icon.py](../../../tool/generate_app_icon.py) 从 [app_icon.svg](../../../assets/branding/app_icon.svg) 一键生成，确保双端视觉同源 |

### Android 权限清单（`AndroidManifest.xml`）
- `android.permission.INTERNET`：仅用于设置「关于 → 检查更新」按需请求 GitHub Releases API（不后台静默联网）。
- `android.permission.MANAGE_EXTERNAL_STORAGE`：Android 11+（API 30+）读写公共目录 `/storage/emulated/0/Documents/No White Writer` 及用户自定义公共目录。
- `android.permission.READ_EXTERNAL_STORAGE`（`maxSdkVersion="32"`）与 `android.permission.WRITE_EXTERNAL_STORAGE`（`maxSdkVersion="29"`）：Android 8–10（API 26–29）读写公共目录兼容。
- `android:requestLegacyExternalStorage="true"`：Android 10（API 29）兼容直接文件访问。
- `FileProvider`（`authorities="${applicationId}.fileprovider"`）：安全向微信/QQ/网盘/阅读器等外部应用分享导出的 TXT/EPUB 与日志文件，避免 `FileUriExposedException`。

---

## 3. 原生平台能力与存储架构

### 3.1 轻量 Android 原生通道（无重三方依赖）
在 `android/app/src/main/kotlin/io/github/usersigma/nowhitewriter/MainActivity.kt` 中注册 `MethodChannel('io.github.usersigma.nowhitewriter/platform')`，仅封装 6 个最小原子方法：

| 方法名 | 入参 | 返回值 | Android 实现要点 |
| :--- | :--- | :--- | :--- |
| `hasStoragePermission` | 无 | `bool` | API ≥ 30 查 `Environment.isExternalStorageManager()`；API 26–29 查 `READ/WRITE_EXTERNAL_STORAGE` |
| `requestStoragePermission` | 无 | `bool` | API ≥ 30 拉起 `ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION`（失败回退 `ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION`）；API 26–29 走 `ActivityCompat.requestPermissions` 并在回调完成后返回最终授权态 |
| `getPublicDocumentsPath` | 无 | `String` | `Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS).absolutePath`（如 `/storage/emulated/0/Documents`） |
| `getPublicDownloadsPath` | 无 | `String` | `Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath`（如 `/storage/emulated/0/Download`） |
| `shareFile` | `{path, mimeType, subject}` | `bool` | 通过 `FileProvider.getUriForFile` 构造 `content://` URI，调用 `Intent.ACTION_SEND` + `FLAG_GRANT_READ_URI_PERMISSION` + `Intent.createChooser` |
| `openExternalUrl` | `{url}` | `bool` | 仅放行 `https://`，调用 `Intent(Intent.ACTION_VIEW, Uri.parse(url))` |

> **零额外 pub 插件原则**：上述能力由 `MainActivity.kt` 内 ~140 行 Kotlin 实现，避免引入 `permission_handler`、`share_plus`、`url_launcher`、`file_picker` 等多套跨版本 Gradle 依赖冲突。

### 3.2 `PlatformServices` 抽象扩展
在 [platform_services.dart](../../../lib/core/platform/platform_services.dart) 中新增语义清晰的能力位与方法（桌面端与 `FakePlatformServices` 提供安全默认实现，不破坏现有任何桌面行为与测试）：

- `bool get isMobile` / `bool get requiresStoragePermission`：Android 为 `true`，桌面为 `false`。
- `bool get usesDirectExport`：Android 为 `true`（导出跳过选目录直存公共下载目录），桌面为 `false`。
- `bool get supportsShareFile`：Android 为 `true`，桌面为 `false`。
- `bool get supportsRevealInFileManager`：桌面为 `true`，Android 为 `false`（UI 据此决定展示「打开文件夹」还是「分享 / 复制路径」）。
- `bool get usesInstanceLockFile`：桌面为 `true`，Android 为 `false`（Android 已由系统保证 `singleTop` 单实例，避免 `/storage/emulated/0` FUSE 分区上 `flock` 异常及多端同步锁文件冲突）。
- `Future<bool> hasStoragePermission()` / `Future<bool> requestStoragePermission()`：桌面直接返回 `true`。
- `Future<Directory> exportDefaultRoot()`：Android 返回 `<PublicDownloads>/不白写作`（如 `/storage/emulated/0/Download/不白写作`），桌面保持 `<documentsRoot>/不白写作`。
- `Future<bool> shareFile(String path, {String? mimeType, String? subject})`：Android 调用原生系统分享，桌面返回 `false`。

### 3.3 Android 目录布局与权限启动流

```
/storage/emulated/0/
├── Documents/
│   └── No White Writer/          ← 默认数据根（dataRoot，卸载保留，可 Syncthing 同步）
│       ├── library.json
│       ├── settings.json
│       ├── books/<bookId>/...
│       ├── trash/...
│       ├── languages/...
│       └── logs/...
└── Download/
    └── 不白写作/                  ← 手机端默认导出目录（TXT / EPUB 直存此处）

/data/user/0/io.github.usersigma.nowhitewriter/files/  ← configRoot（应用私有）
└── storage_location.json         ← 启动期自定义数据目录指针
```

**启动权限门禁（`StoragePermissionGate`）**：
1. `_bootstrap()` 在初始化存储前检查 `platform.requiresStoragePermission`。
2. 若为 `true` 且 `await platform.hasStoragePermission()` 为 `false`：
   - 暂不创建 `AppPaths`、不加载书架、不写私有兜底数据，直接渲染 `StoragePermissionScreen`（复用当前浅/深主题与内置字体）。
   - 页面简洁说明数据存放位置（`Documents/No White Writer`）、卸载保留与跨设备同步价值，提供主按钮「前往系统设置授权」与次按钮「退出应用」。
   - 用户点击授权跳转系统设置后，监听 `AppLifecycleListener.onResume` 自动重新检测权限；一旦检测到已授权，无缝继续执行完整数据初始化并进入 `WorkspaceShell`（不产生任何私有目录孤儿数据）。
   - 若用户被系统回收权限后再次重启应用，同样会平稳落回引导页，原公共目录数据丝毫不受损。

---

## 4. 手机端 UI 架构与交互规范

### 4.1 统一外观、安全区与系统栏适配
- **继续使用 `FluentApp` + `LiveFluentThemeScope`**：保留暖纸/缁墨螺青三层表面、软翠 `#006D87` / 法翠 `#108B96`、6 色青绿书脊、霞鹜文楷 GB + HarmonyOS Sans SC 与 4 套自定义主题。
- **状态栏 / 导航栏明暗自动跟随**：在 [app.dart](../../../lib/app.dart) 中根据 `effective.background.computeLuminance()` 动态包裹 `AnnotatedRegion<SystemUiOverlayStyle>`（透明底栏 + 浅纸黑字 / 暗墨白字图标）。
- **紧凑模式画布全铺**：在 `Breakpoints.isCompact(context)`（`< 600dp`）下，[page_frame.dart](../../../lib/ui/page_frame.dart) 去除桌面端 `6px` 外边距与 `8px` 圆角发丝框，画布满屏铺开，由页面顶栏与底栏通过 `SafeArea` 精确避让刘海/状态栏与底部手势条。

### 4.2 单页栈导航与返回手势（`< 600dp` vs `≥ 600dp`）
- **宽屏（`≥ 600dp`，桌面 / 平板 / 手机横屏）**：维持现有 [WorkspaceShell](../../../lib/ui/workspace_shell.dart) 顶部 `WindowTitleBar` + `WindowTabStrip` 多标签工作区不变。
- **手机窄屏（`< 600dp`）**：
  - 隐藏桌面式 `WindowTitleBar` 与 `WindowTabStrip`；
  - 书架页（`ShelfPage`）渲染紧凑移动顶栏（`SafeArea(bottom: false)` + 标题「全部作品」+ 统计 + 展开式搜索按钮 + 排序 + 设置 + 主操作按钮），书籍卡片维持双列网格（自动计算间距，触摸热区 ≥ 48dp）；
  - 编辑页（`EditorPage`）渲染紧凑移动顶栏（`SafeArea(bottom: false)` + 返回书架按钮 + 目录抽屉按钮 + 当前书名/章节名省略显示 + 紧凑保存状态点 + 设置按钮）；
  - **Android 系统返回键 / 预测性侧滑返回优先级**（由 `PopScope` 逐层承接）：
    1. 存在打开的弹窗 / Bottom Sheet / 全屏设置页 → 先关闭弹层（设置页先 flush 保存）；
    2. 编辑页且目录抽屉打开或处于移动模式 → 先退出移动模式 / 关闭目录抽屉；
    3. 编辑页且抽屉已关闭 → 执行现有 `uiGuards.flush()` + `editor.close()`（确保停笔落盘与输入法组词守卫），返回书架页；
    4. 书架页且搜索栏展开/有搜索词 → 先清空收起搜索；否则交回系统退出/退至后台。

### 4.3 编辑页覆盖式抽屉与稿纸排版
- **覆盖式抽屉（Compact `< 600dp`）**：目录栏宽度为 `math.min(300.0, width * 0.82)`，覆盖在画布上方并附带半透明暗色遮罩（点击遮罩或向左轻扫关闭），不再把写作画布向右挤压；选择章节后在紧凑模式下自动收起抽屉进入正文写作。
- **宽屏保持原状**：`≥ 600dp` 维持原有并排推开/过渡逻辑不变。
- **稿纸留白自适应**：紧凑模式下正文左右边距由 `44px` 收敛为 `20px`，顶部留白由 `52px` 收敛为 `20px`，保证 360dp 屏幕下正文每行仍可舒适排布 18–21 个汉字。

### 4.4 手机端底部操作面板（Bottom Sheet）
- 在 [context_menu.dart](../../../lib/ui/context_menu.dart) 的 `showContextMenu(...)` 入口内按 `Breakpoints.isCompact(context)` 自动分流（所有调用方如书架卡片菜单、书名菜单、卷菜单、章菜单无需重复写分支）：
  - **桌面 / 宽屏**：继续渲染现有指针锚定 `_MenuTree` 级联浮层。
  - **手机窄屏（`< 600dp`）**：弹出底部圆角 `L2` 面板（`SafeArea(top: false)` + 顶部拖条 + 每项高度 ≥ 48dp + 危险项朱膘红）；带子菜单项（如「导出 → TXT / EPUB」）在面板内展开二级分组或原地钻入二级列表（带返回头），避免手指遮挡或二级浮层溢出屏幕。

### 4.5 手机端全屏设置页
- 在 [settings_menu.dart](../../../lib/ui/settings_menu.dart) 中，当 `Breakpoints.isCompact(context)` 为 `true` 时，不再使用固定 `800×468` `ContentDialog`：
  - 改为全屏模态容器（`SafeArea` + 顶部标题栏与关闭按钮 + 顶部横向可滚动分类胶囊条「外观 / 编辑器 / 文件 / 关于」+ 下方全宽滚动内容区）；
  - 保留全部现有 `ValueKey`（`settings-menu`、`settings-close`、`settings-category-content` 等）与 `PopScope` 失焦保存守卫，保证桌面与移动测试契约统一；
  - 内部控件行（`SettingsRow`、`ComboBox`、`CustomThemeSection`、`DataDirectorySection`）在紧凑宽度下取消硬编码大宽度挤压，自适应全宽。

### 4.6 软键盘避让与键盘上方写作快捷条（`EditorKeyboardToolbar`）
- Android 配置 `windowSoftInputMode="adjustResize"`，Flutter 自动通过 `MediaQuery.viewInsetsOf(context).bottom` 上推底部区域。
- 在 [editor_page.dart](../../../lib/ui/editor_page.dart) 中为正文 `TextField` 绑定独立的 `UndoHistoryController`（切换章节时重置），并在输入区下方条件渲染 `EditorKeyboardToolbar`（当 `platform.isMobile` 或紧凑触控态且键盘可见 `viewInsets.bottom > 0` 时显示，高 `44dp`，贴合键盘上缘）：
  - **左侧快速标点组**（可横向轻滑，点击向当前光标位置插入并自动将光标置入成对符号中间）：`“”`、`……`、`——`、`，`、`。`；
  - **右侧操作组**：
    - `撤销` / `重做` 图标按钮（实时监听 `UndoHistoryController.value.canUndo / canRedo`）；
    - 当前章字数精简徽标 + 保存状态圆点；
    - `收起键盘` 图标按钮（显式 `FocusManager.instance.primaryFocus?.unfocus()`）。
  - 所有工具条按钮均设置 `canRequestFocus: false`，点击时**不抢夺正文焦点、不打断输入法组词态**（组词中禁用符号插入以防破坏 IME 缓冲区）。

### 4.7 导出、自定义目录选择器与系统目录交互
- **直存导出 + 系统分享（Android）**：
  - [export_actions.dart](../../../lib/ui/export_actions.dart) 检测 `platform.usesDirectExport`：为 `true` 时跳过 `pickOutputDirectory`，直接写入 `await platform.exportDefaultRoot()`（`/storage/emulated/0/Download/不白写作`）；
  - [export_notice.dart](../../../lib/ui/export_notice.dart) 扩展可选 `shareFile` 回调：Android 导出完成后，弹窗展示文件完整路径并提供「分享文件」（调用 `platform.shareFile` 拉起系统 Share Sheet）与「知道了」按钮；桌面保持「打开文件夹」+「知道了」。
- **Android 外部存储目录选择器（`AndroidDirectoryPickerDialog`）**：
  - 供设置「文件 → 更改数据目录」使用；基于真实文件系统从 `/storage/emulated/0` 浏览子目录，支持返回上一级、新建文件夹与确认选择当前目录；完全摆脱 `file_selector_android` 不支持 `getDirectoryPath` 的限制。
- **日志与外部链接**：
  - 关于页「检查更新 → 前往下载」通过 `platform.openExternalUrl` 拉起 Android 系统浏览器打开 GitHub Releases；
  - 设置「系统目录 → 日志目录」在 Android 上改为展示日志路径并提供「分享最新日志」/「复制路径」（替代不可用的桌面「打开文件管理器」）。

---

## 5. Android 构建、签名与 CI/CD 规范

### 5.1 签名配置（`android/app/build.gradle.kts`）
- **密钥严禁入库**：`.gitignore` 显式忽略 `android/key.properties`、`*.jks`、`*.keystore`。
- **双来源加载**：优先读取环境变量（CI 使用：`ANDROID_KEYSTORE_PATH`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`），其次读取本地 `android/key.properties`。
- **硬保护防误发**：通过环境变量 `ANDROID_REQUIRE_RELEASE_SIGNING=true`（`release.yml` 与 `tool/build_android_apk.dart --require-release-signing` 强制开启）要求必须具备完整正式签名配置，缺任一项立即让 Gradle 构建失败；普通 CI PR 验编（`ci.yml`）不设置此环境变量时回退 debug 签名仅验证编译通过。

### 5.2 统一打包脚本（`tool/build_android_apk.dart`）
仿照 [build_windows_installer.dart](../../../tool/build_windows_installer.dart) 建立统一打包与校验入口：
- 解析 `pubspec.yaml` 版本号（去掉 `+N`），支持 `--skip-build` 与 `--require-release-signing`；
- 执行 `flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64`（仅构建需要的两个 ABI，加速 CI 且不产出无用 x86_64 包）；
- 将产物规范复制并重命名至 `build/packages/`（同名已存在即报错拒绝覆盖）：
  - `no-white-writer-<版本>-android-arm64-v8a.apk` + `.sha256`
  - `no-white-writer-<版本>-android-armeabi-v7a.apk` + `.sha256`
- 复用 [installer_checksum.dart](../../../tool/installer_checksum.dart) 生成与 Windows 完全一致格式的 SHA-256 校验文件。

### 5.3 CI / CD 接入
- **[ci.yml](../../../.github/workflows/ci.yml)**：新增 `android-build` Job（`runs-on: ubuntu-latest`，JDK 17 + Flutter `3.50.2`），跑 `dart run tool/build_android_apk.dart` 验证分包构建与 SHA-256 生成，产物保留 7 天备查。
- **[release.yml](../../../.github/workflows/release.yml)**：拆分为 `verify`（格式/分析/测试/版本校验）→ 并行 `windows-release` + `android-release` → 汇总 `publish-release`（一次性上传 Windows 安装包 + 两份 Android APK + 全部 `.sha256` 至同一个 GitHub Release）。
  - `android-release` 从 GitHub Secrets 读取 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`；任一缺失立即显式失败中止发布。
- **操作文档**：新增 `docs/android-release.md`，记录首次生成 keystore（`keytool` 命令）、Base64 编码、配置 GitHub Secrets、本地签发与真机安装校验完整步骤，并同步更新 [版本控制与发布规范.md](../../../docs/版本控制与发布规范.md) 与 [README.md](../../../README.md)。

---

## 6. 验证与测试矩阵

1. **Dart 单元与 Widget 测试（`flutter test`）**：
   - 新增 `test/android_platform_services_test.dart`：验证 Android MethodChannel 契约、权限状态、默认公共目录/导出目录、`usesInstanceLockFile == false`、分享与外链过滤。
   - 新增 `test/storage_permission_gate_test.dart`：验证未授权阻断书架加载、点击授权调用原生入口、切回前台（resume）自动复检进入书架。
   - 新增 `test/mobile_navigation_and_layout_test.dart`：在 `390×844` 手机竖屏下验证隐藏多标签、单页栈切换、覆盖式目录抽屉、Android 返回键逐级关闭与保存、全屏设置页无溢出。
   - 新增 `test/mobile_menus_and_toolbar_test.dart`：验证 `< 600dp` 底部操作面板（含导出二级子菜单）、键盘快捷栏插入中文标点（成对引号光标居中）、组词中禁用插入、撤销/重做与收起键盘。
   - 新增 `test/mobile_export_and_dir_picker_test.dart`：验证直存导出跳过目录选择器、弹窗「分享文件」动作、Android 外部存储目录浏览/新建/选定。
   - 新增 `test/android_build_script_test.dart`：验证 `tool/build_android_apk.dart` 产物命名、防覆盖与 SHA-256 生成。
2. **静态与全量门禁**：`dart format --output=none --set-exit-if-changed .`、`flutter analyze`、全量 `flutter test`（含所有现有桌面回归测试 100% 通过）。
3. **本机实编验证**：`dart run tool/build_android_apk.dart` 在本机 Android SDK 36 环境下成功产出 `arm64-v8a` 与 `armeabi-v7a` Release APK 及 `.sha256`。
