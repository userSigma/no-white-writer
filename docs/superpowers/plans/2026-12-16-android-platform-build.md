# Android 平台适配与构建实施计划 (Android Platform Build Implementation Plan)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 按照已归档的 [Android 平台适配与构建设计规范](../specs/2026-12-16-android-platform-build-design.md)，在 `feature/android-platform-build` 分支（自 `develop` 签出）上分 6 个可独立验证的阶段，交付面向手机日常写作的 Android 应用、公共存储与系统分享能力、以及规范签名和 GitHub Actions CI/Release 自动化管线。

**Architecture:** 坚持零额外重型 pub 插件与单一 UI 视觉体系原则：**阶段一**初始化 `android/` 宿主工程、包名 `io.github.usersigma.nowhitewriter`、`minSdk 26`、多语言名称、Adaptive Icon 与 `MainActivity.kt` 轻量原生 `MethodChannel`（权限、公共目录、`FileProvider` 分享、外链拉起）及 `PlatformServices` 扩展契约；**阶段二**落地 Android 公共目录路径、跳过 FUSE 单实例文件锁与启动前强制权限引导页 `StoragePermissionGate`；**阶段三**落地 `< 600dp` 手机单页栈导航、状态栏明暗自动跟随、`SafeArea` 全铺画布、紧凑书架/编辑页顶栏、覆盖式目录抽屉与 Android 返回键优先级；**阶段四**落地手机端底部操作面板（Bottom Sheet）、全屏设置页、Android 外部存储目录选择器与带 `UndoHistoryController` 的键盘上方快捷写作条；**阶段五**落地手机端直存公共下载目录导出、系统分享与日志分享；**阶段六**落地 Gradle 规范签名、`tool/build_android_apk.dart`（`arm64-v8a` + `armeabi-v7a` 与 `.sha256`）、`ci.yml` / `release.yml` 集成与操作文档。

**Tech Stack:** Flutter 3.50.2 / Dart ^3.14.2, Kotlin / Gradle KTS (Android SDK 36, `minSdk 26`), `fluent_ui` ^4.17.0, `material_ui` ^1.8.0, `path_provider` ^2.1.6, `crypto` ^3.0.7, `flutter_test`, Python Pillow (`tool/generate_app_icon.py`)。

---

## 文件职责与变更全景图（File Structure Map）

### 阶段一：Android 宿主工程、品牌图标与原生桥接（Android Host & Bridge）
- **Create** `android/**`（`flutter create --platforms=android --org io.github.usersigma --project-name no_white_writer .` 生成后精修）
- **Modify** `android/app/build.gradle.kts`：锁定 `applicationId = "io.github.usersigma.nowhitewriter"`、`namespace = "io.github.usersigma.nowhitewriter"`、`minSdk = 26`，配置规范 Release 签名逻辑与 `ANDROID_REQUIRE_RELEASE_SIGNING=true` 门禁。
- **Modify** `android/app/src/main/AndroidManifest.xml`：声明 `INTERNET`、`MANAGE_EXTERNAL_STORAGE`、API ≤ 29 读写权限、`requestLegacyExternalStorage="true"`、`windowSoftInputMode="adjustResize"`、`FileProvider` 与多语言 `@string/app_name`。
- **Create** `android/app/src/main/res/xml/file_paths.xml`、`android/app/src/main/res/values/strings.xml`、`android/app/src/main/res/values-zh/strings.xml`、`android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`、`android/app/src/main/res/values/colors.xml`。
- **Modify** `android/app/src/main/kotlin/io/github/usersigma/nowhitewriter/MainActivity.kt`：实现 `io.github.usersigma.nowhitewriter/platform` MethodChannel（6 个原子方法）。
- **Modify** `tool/generate_app_icon.py`：扩展 `--android` 模式，从 `assets/branding/app_icon.svg` 一并输出 Android `mipmap-*` 图标与 Adaptive Icon 前景图。
- **Modify** `.gitignore`：显式忽略 `android/key.properties`、`*.jks`、`*.keystore`。
- **Modify** `lib/core/platform/platform_services.dart`、`lib/core/platform/platform_services_stub.dart`、`lib/core/platform/platform_services_io.dart`、`test/support/fake_platform.dart`：新增 Android 能力位（`isMobile`、`requiresStoragePermission`、`usesDirectExport`、`supportsShareFile`、`supportsRevealInFileManager`、`usesInstanceLockFile`）与异步方法（`hasStoragePermission`、`requestStoragePermission`、`exportDefaultRoot`、`shareFile`），并通过可注入 `MethodChannel` 封装 `AndroidPlatformBridge`。
- **Test** `test/android_platform_services_test.dart`。

### 阶段二：公共存储路径、FUSE 锁避坑与首次启动权限引导（Storage & Permission Gate）
- **Create** `lib/ui/storage_permission_screen.dart`：首次启动 / 权限被回收时的引导页（展示 `Documents/No White Writer` 说明、跳转系统设置按钮、`AppLifecycleListener.onResume` 自动复检并回调进入主启动流程）。
- **Modify** `lib/main.dart`：拆分「阶段 A：平台与权限门禁」和「阶段 B：初始化目录/存储/书架并挂载 `NoWhiteWriterApp`」；`platform.usesInstanceLockFile == false` 时跳过外部目录文件锁。
- **Modify** `lib/core/i18n/builtin_packs.dart`：新增权限引导、移动端导航、键盘工具条、底部菜单、直存分享与目录选择器词条（中英双语）。
- **Test** `test/storage_permission_gate_test.dart`。

### 阶段三：手机端单页栈导航、安全区、覆盖抽屉与系统返回（Mobile Shell & Layout）
- **Modify** `lib/app.dart`：新增基于主题背景亮度的 `AnnotatedRegion<SystemUiOverlayStyle>`，让状态栏/导航栏图标随浅色/深色/自定义主题自动明暗切换。
- **Modify** `lib/ui/page_frame.dart`：`Breakpoints.isCompact(context)` 时去除 6px 边距与圆角框，满屏铺开。
- **Modify** `lib/ui/workspace_shell.dart`：`Breakpoints.isCompact(context)` 隐藏 `WindowTitleBar` + `WindowTabStrip`，外层增加 `PopScope` 协调「编辑页返回书架（带 flush 守卫）」与「书架页退出」语义。
- **Modify** `lib/ui/shelf_page.dart`：紧凑模式增加 `SafeArea(bottom: false)` 移动顶栏、双列卡片自适应间距与展开式搜索（返回键可先收起搜索）。
- **Modify** `lib/ui/editor_page.dart`：紧凑模式增加移动顶栏（返回书架 / 目录按钮 / 标题 / 保存点 / 设置）、目录改为覆盖式抽屉 + 暗色遮罩（点选章节自动收起）、正文边距收敛为 `20px`、返回键按「移动模式 → 目录抽屉 → 保存回书架」逐级处理。
- **Test** `test/mobile_navigation_and_layout_test.dart`。

### 阶段四：底部操作面板、全屏设置页、目录选择器与键盘快捷写作条（Mobile Interactions）
- **Modify** `lib/ui/context_menu.dart`：`showContextMenu` 在 `Breakpoints.isCompact(context)` 时分流至底部圆角操作面板（每项 ≥ 48dp、支持带子菜单钻入与返回头）。
- **Modify** `lib/ui/settings_menu.dart`：`Breakpoints.isCompact(context)` 时渲染全屏 `SafeArea` 模态页（顶部标题+关闭+横向可滚动分类胶囊+全宽滚动区）。
- **Create** `lib/ui/android_directory_picker_dialog.dart`：基于 `dart:io` 的 `/storage/emulated/0` 目录浏览/新建/选定对话框（Android 端 `selectDirectory` 专用）。
- **Create** `lib/ui/editor_keyboard_toolbar.dart`：软键盘上方 `44dp` 快捷写作条（成对/常用中文标点插入、不抢焦点、组词中禁插、`UndoHistoryController` 撤销/重做、字数/状态点、收起键盘）。
- **Modify** `lib/ui/editor_page.dart`：接入 `UndoHistoryController`（切章重置）与 `EditorKeyboardToolbar`（键盘弹起时在输入区底部呈现）。
- **Test** `test/mobile_menus_and_toolbar_test.dart`、`test/android_directory_picker_test.dart`。

### 阶段五：直存公共导出、Android 系统分享与日志分享（Export & Share）
- **Modify** `lib/ui/export_actions.dart`：支持 `directExportDirectory`（`platform.usesDirectExport` 时跳过选目录直接导出）与 `shareFile` 回调注入。
- **Modify** `lib/ui/export_notice.dart`：新增可选 `shareFile` 回调与「分享文件」主操作按钮（`ValueKey('export-share-file')`）。
- **Modify** `lib/ui/shelf_page.dart`、`lib/ui/chapter_pane.dart`、`lib/ui/chapter_catalog_menus.dart`、`lib/ui/editor_page.dart`：将 `platform.usesDirectExport` / `platform.exportDefaultRoot` / `platform.shareFile` / Android 目录选择器贯通各导出与数据目录入口。
- **Modify** `lib/ui/settings/data_directory_section.dart`、`lib/ui/settings/system_directories_section.dart`、`lib/ui/settings_menu.dart`：在 `!platform.supportsRevealInFileManager` 时隐藏无效「打开文件夹」按钮，日志区提供「分享最新日志」与「复制路径」。
- **Test** `test/mobile_export_and_share_test.dart`。

### 阶段六：分包打包脚本、CI/Release 自动化与发布文档（Packaging & CI/CD）
- **Create** `tool/android_package_config.dart` 与 `tool/build_android_apk.dart`：复用 `tool/installer_config.dart` 与 `tool/installer_checksum.dart`，产出 `arm64-v8a` / `armeabi-v7a` APK 与 `.sha256`（防覆盖校验）。
- **Modify** `.github/workflows/ci.yml`：新增 `android-build` Job（`ubuntu-latest` 验证分包 Release 编译与校验文件）。
- **Modify** `.github/workflows/release.yml`：拆为 `verify` → 并行 `windows-release` + `android-release` → `publish-release`（验证 4 个 Android 签名 Secrets、统一上传双平台产物至同一 Release）。
- **Create** `docs/android-release.md`；**Modify** `docs/版本控制与发布规范.md`、`README.md`。
- **Test** `test/android_build_script_test.dart` + 全量门禁 + 本机 `dart run tool/build_android_apk.dart`。

---

## 准备步骤：从 `develop` 创建功能分支

- [ ] **Step 0: 切出功能分支**

Run:
```powershell
git checkout -b feature/android-platform-build
```
Expected: `Switched to a new branch 'feature/android-platform-build'`，工作树干净。

---

## 阶段一：Android 宿主工程、品牌图标与原生桥接

### Task 1: 生成 Android 宿主工程并配置包名、权限、`FileProvider` 与多语言名称

**Files:**
- Create: `android/**`
- Modify: `android/app/build.gradle.kts`
- Modify: `android/app/src/main/AndroidManifest.xml`
- Create: `android/app/src/main/res/xml/file_paths.xml`
- Create: `android/app/src/main/res/values/strings.xml`
- Create: `android/app/src/main/res/values-zh/strings.xml`
- Modify: `.gitignore`

- [ ] **Step 1: 生成 Flutter Android 宿主目录**

Run:
```powershell
flutter create --platforms=android --org io.github.usersigma --project-name no_white_writer .
```
Expected: 仅创建 `android/` 目录且不改动 `lib/` / `test/` / `windows/` 已有业务代码（如 `git status` 显示 `.metadata` 变动则保留正常平台登记，检查无意外改动）。

- [ ] **Step 2: 配置 `.gitignore` 防止签名密钥入库**

在 `.gitignore` 末尾追加：
```gitignore
# Android release signing secrets (never commit)
android/key.properties
*.jks
*.keystore
```

- [ ] **Step 3: 配置 `android/app/build.gradle.kts`（包名、`minSdk 26`、双来源签名与硬门禁）**

将 `android/app/build.gradle.kts` 中 `android { ... }` 相关块配置为：
```kotlin
import java.io.FileInputStream
import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun signingProp(envKey: String, propKey: String): String? =
    System.getenv(envKey)?.takeIf { it.isNotBlank() }
        ?: keystoreProperties.getProperty(propKey)?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingProp("ANDROID_KEYSTORE_PATH", "storeFile")
val releaseStorePassword = signingProp("ANDROID_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingProp("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingProp("ANDROID_KEY_PASSWORD", "keyPassword")
val hasReleaseSigning = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { !it.isNullOrBlank() }
val requireReleaseSigning =
    (System.getenv("ANDROID_REQUIRE_RELEASE_SIGNING")?.equals("true", ignoreCase = true) == true) ||
        (project.findProperty("requireReleaseSigning")?.toString()?.toBoolean() == true)

android {
    namespace = "io.github.usersigma.nowhitewriter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "io.github.usersigma.nowhitewriter"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            if (requireReleaseSigning && !hasReleaseSigning) {
                throw GradleException(
                    "Release signing is required (ANDROID_REQUIRE_RELEASE_SIGNING=true), " +
                        "but ANDROID_KEYSTORE_* env vars or android/key.properties are incomplete."
                )
            }
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}
```

- [ ] **Step 4: 配置多语言应用名、`file_paths.xml` 与 `AndroidManifest.xml`**

创建 `android/app/src/main/res/values/strings.xml`：
```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">No White Writer</string>
</resources>
```

创建 `android/app/src/main/res/values-zh/strings.xml`：
```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">不白写作</string>
</resources>
```

创建 `android/app/src/main/res/xml/file_paths.xml`：
```xml
<?xml version="1.0" encoding="utf-8"?>
<paths>
    <external-path name="external_storage" path="." />
    <files-path name="app_files" path="." />
    <cache-path name="app_cache" path="." />
</paths>
```

更新 `android/app/src/main/AndroidManifest.xml`：
- 添加 `<uses-permission android:name="android.permission.INTERNET" />`
- 添加 `<uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE" tools:ignore="ScopedStorage" />`（根 `<manifest>` 声明 `xmlns:tools="http://schemas.android.com/tools"`）
- 添加 `<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />`
- 添加 `<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" />`
- `<application>` 设置 `android:label="@string/app_name"`、`android:requestLegacyExternalStorage="true"`
- `<activity>` 保持 `android:launchMode="singleTop"` 与 `android:windowSoftInputMode="adjustResize"`
- 在 `<application>` 内注册 `androidx.core.content.FileProvider`：
```xml
<provider
    android:name="androidx.core.content.FileProvider"
    android:authorities="${applicationId}.fileprovider"
    android:exported="false"
    android:grantUriPermissions="true">
    <meta-data
        android:name="android.support.FILE_PROVIDER_PATHS"
        android:resource="@xml/file_paths" />
</provider>
```

- [ ] **Step 5: 扩展 `tool/generate_app_icon.py` 生成 Android Adaptive Icon 与传统 `mipmap-*` 图标**

在 `tool/generate_app_icon.py` 中新增 `--android` 开关（或在默认/可选路径输出）：
- 以 1024×1024 SVG 渲染为基础，生成：
  - 传统 `mipmap-{mdpi:48, hdpi:72, xhdpi:96, xxhdpi:144, xxxhdpi:192}/ic_launcher.png`
  - 自适应前景 `mipmap-{mdpi:108, hdpi:162, xhdpi:216, xxhdpi:324, xxxhdpi:432}/ic_launcher_foreground.png`（主体居中占 `66%` 安全区，避免圆形/圆角裁切）
  - `res/values/colors.xml`（`ic_launcher_background` = `#FAF9F5` 暖纸底色）
  - `res/mipmap-anydpi-v26/ic_launcher.xml` 引用 `@color/ic_launcher_background` 与 `@mipmap/ic_launcher_foreground`。

Run:
```powershell
python tool/generate_app_icon.py --android
```
Expected: 输出 `Generated Android launcher icons from assets/branding/app_icon.svg`，所有 `mipmap-*` 文件存在且非空。

- [ ] **Step 6: 提交宿主工程与图标基线**

Run:
```powershell
git add android .gitignore .metadata tool/generate_app_icon.py
git commit -m "chore(android): scaffold Android host, manifest permissions, signing config and adaptive icons"
```

---

### Task 2: 实现 Android 原生桥接 `MainActivity.kt` 与 `PlatformServices` 扩展契约

**Files:**
- Modify: `android/app/src/main/kotlin/io/github/usersigma/nowhitewriter/MainActivity.kt`
- Modify: `lib/core/platform/platform_services.dart`
- Modify: `lib/core/platform/platform_services_stub.dart`
- Modify: `lib/core/platform/platform_services_io.dart`
- Create: `lib/core/platform/android_platform_bridge.dart`
- Modify: `test/support/fake_platform.dart`
- Create: `test/android_platform_services_test.dart`

- [ ] **Step 1: 编写 `test/android_platform_services_test.dart` 失败测试**

```dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_white_writer/core/platform/android_platform_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AndroidPlatformBridge', () {
    const channel = MethodChannel(AndroidPlatformBridge.channelName);
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return switch (call.method) {
              'hasStoragePermission' => true,
              'requestStoragePermission' => true,
              'getPublicDocumentsPath' => '/storage/emulated/0/Documents',
              'getPublicDownloadsPath' => '/storage/emulated/0/Download',
              'shareFile' => true,
              'openExternalUrl' => true,
              _ => null,
            };
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('forwards storage permission and public directories over channel', () async {
      const bridge = AndroidPlatformBridge();
      expect(await bridge.hasStoragePermission(), isTrue);
      expect(await bridge.requestStoragePermission(), isTrue);
      expect(
        await bridge.getPublicDocumentsPath(),
        '/storage/emulated/0/Documents',
      );
      expect(
        await bridge.getPublicDownloadsPath(),
        '/storage/emulated/0/Download',
      );
      expect(
        calls.map((c) => c.method).toList(),
        <String>[
          'hasStoragePermission',
          'requestStoragePermission',
          'getPublicDocumentsPath',
          'getPublicDownloadsPath',
        ],
      );
    });

    test('rejects non-https URLs before invoking native openExternalUrl', () async {
      const bridge = AndroidPlatformBridge();
      expect(await bridge.openExternalUrl(Uri.parse('http://example.com')), isFalse);
      expect(calls, isEmpty);
      expect(
        await bridge.openExternalUrl(Uri.parse('https://github.com/userSigma/no-white-writer/releases')),
        isTrue,
      );
      expect(calls.single.method, 'openExternalUrl');
    });

    test('infers MIME type for shareFile when omitted', () async {
      const bridge = AndroidPlatformBridge();
      expect(
        await bridge.shareFile('/storage/emulated/0/Download/不白写作/a.epub'),
        isTrue,
      );
      final args = calls.single.arguments as Map<Object?, Object?>;
      expect(args['mimeType'], 'application/epub+zip');
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/android_platform_services_test.dart`
Expected: FAIL（`android_platform_bridge.dart` 尚不存在）。

- [ ] **Step 3: 创建 `lib/core/platform/android_platform_bridge.dart`**

```dart
import 'package:flutter/services.dart';

/// 轻量 Android 原生桥接：仅封装存储权限、公共目录路径、FileProvider 分享与外链拉起。
class AndroidPlatformBridge {
  const AndroidPlatformBridge({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  static const String channelName = 'io.github.usersigma.nowhitewriter/platform';

  final MethodChannel _channel;

  Future<bool> hasStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasStoragePermission') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> requestStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> getPublicDocumentsPath() async {
    try {
      final String? path = await _channel.invokeMethod<String>(
        'getPublicDocumentsPath',
      );
      return (path != null && path.trim().isNotEmpty) ? path.trim() : null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> getPublicDownloadsPath() async {
    try {
      final String? path = await _channel.invokeMethod<String>(
        'getPublicDownloadsPath',
      );
      return (path != null && path.trim().isNotEmpty) ? path.trim() : null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> shareFile(
    String path, {
    String? mimeType,
    String? subject,
  }) async {
    if (path.trim().isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('shareFile', <String, Object?>{
            'path': path,
            'mimeType': mimeType ?? _inferMimeType(path),
            'subject': subject,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openExternalUrl(Uri uri) async {
    if (uri.scheme != 'https' || uri.host.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openExternalUrl',
            <String, Object?>{'url': uri.toString()},
          ) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  static String _inferMimeType(String path) {
    final String lower = path.toLowerCase();
    if (lower.endsWith('.epub')) return 'application/epub+zip';
    if (lower.endsWith('.txt') || lower.endsWith('.log')) return 'text/plain';
    if (lower.endsWith('.json')) return 'application/json';
    return '*/*';
  }
}
```

- [ ] **Step 4: 实现 `MainActivity.kt` 的 6 个原生方法**

编辑 `android/app/src/main/kotlin/io/github/usersigma/nowhitewriter/MainActivity.kt`：
```kotlin
package io.github.usersigma.nowhitewriter

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "io.github.usersigma.nowhitewriter/platform"
        private const val LEGACY_STORAGE_REQUEST_CODE = 4102
    }

    private var pendingLegacyPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasStoragePermission" -> result.success(hasStoragePermission())
                    "requestStoragePermission" -> handleRequestStoragePermission(result)
                    "getPublicDocumentsPath" -> result.success(
                        Environment.getExternalStoragePublicDirectory(
                            Environment.DIRECTORY_DOCUMENTS
                        ).absolutePath
                    )
                    "getPublicDownloadsPath" -> result.success(
                        Environment.getExternalStoragePublicDirectory(
                            Environment.DIRECTORY_DOWNLOADS
                        ).absolutePath
                    )
                    "shareFile" -> {
                        val path = call.argument<String>("path")
                        val mimeType = call.argument<String>("mimeType") ?: "*/*"
                        val subject = call.argument<String>("subject")
                        result.success(shareFile(path, mimeType, subject))
                    }
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url")
                        result.success(openExternalUrl(url))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasStoragePermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            val read = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.READ_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
            val write = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.WRITE_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
            read && write
        }
    }

    private fun handleRequestStoragePermission(result: MethodChannel.Result) {
        if (hasStoragePermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val appIntent = Intent(
                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                startActivity(appIntent)
                result.success(true)
            } catch (_: Exception) {
                try {
                    startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
        } else {
            pendingLegacyPermissionResult?.success(false)
            pendingLegacyPermissionResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                ),
                LEGACY_STORAGE_REQUEST_CODE
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == LEGACY_STORAGE_REQUEST_CODE) {
            pendingLegacyPermissionResult?.success(hasStoragePermission())
            pendingLegacyPermissionResult = null
        }
    }

    private fun shareFile(path: String?, mimeType: String, subject: String?): Boolean {
        if (path.isNullOrBlank()) return false
        val file = File(path)
        if (!file.exists() || !file.isFile) return false
        return try {
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file
            )
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(send, subject ?: file.name))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openExternalUrl(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        val uri = Uri.parse(url)
        if (uri.scheme != "https" || uri.host.isNullOrBlank()) return false
        return try {
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }
}
```

- [ ] **Step 5: 扩展 `PlatformServices`、`IoPlatformServices`、`StubPlatformServices` 与 `FakePlatformServices`**

在 `lib/core/platform/platform_services.dart` 接口新增：
```dart
  bool get isMobile;
  bool get requiresStoragePermission;
  bool get usesDirectExport;
  bool get supportsShareFile;
  bool get supportsRevealInFileManager;
  bool get usesInstanceLockFile;
  Future<bool> hasStoragePermission();
  Future<bool> requestStoragePermission();
  Future<Directory> exportDefaultRoot();
  Future<bool> shareFile(String path, {String? mimeType, String? subject});
```
在 `lib/core/platform/platform_services_io.dart` 中：
- `bool get _isAndroid => Platform.isAndroid;`
- `bool get isMobile => Platform.isAndroid || Platform.isIOS;`
- `bool get requiresStoragePermission => _isAndroid;`
- `bool get usesDirectExport => _isAndroid;`
- `bool get supportsShareFile => _isAndroid;`
- `bool get supportsRevealInFileManager => _isDesktop;`
- `bool get usesInstanceLockFile => _isDesktop;`
- `documentsRoot()`：在 `_isAndroid` 时优先通过 `AndroidPlatformBridge.getPublicDocumentsPath()` 返回 `/storage/emulated/0/Documents`（异常时回退 `Directory('/storage/emulated/0/Documents')`）；
- `exportDefaultRoot()`：在 `_isAndroid` 时返回 `Directory(pathJoin(downloadsPath, '不白写作'))`，桌面返回 `Directory(pathJoin((await documentsRoot()).path, '不白写作'))`；
- `openExternalUrl(uri)`：在 `_isAndroid` 时委托 `_androidBridge.openExternalUrl(uri)`；
- `shareFile(...)`：在 `_isAndroid` 时委托 `_androidBridge.shareFile(...)`。
同步更新 `platform_services_stub.dart` 与 `test/support/fake_platform.dart`（默认全部保持桌面语义，测试可按需覆写为 Android 语义）。

- [ ] **Step 6: 运行测试与静态分析验证**

Run:
```powershell
flutter test test/android_platform_services_test.dart
flutter analyze
```
Expected: 全部 PASS，0 analyze issues。

- [ ] **Step 7: 提交原生桥接与平台契约**

Run:
```powershell
git add android/app/src/main/kotlin lib/core/platform test/support/fake_platform.dart test/android_platform_services_test.dart
git commit -m "feat(android): add MainActivity platform channel and extend PlatformServices contract"
```

---

## 阶段二：公共存储路径、FUSE 锁避坑与首次启动权限引导

### Task 3: 实现首次启动权限引导页 `StoragePermissionScreen` 并接入 `main.dart`

**Files:**
- Create: `lib/ui/storage_permission_screen.dart`
- Modify: `lib/main.dart`
- Modify: `lib/core/i18n/builtin_packs.dart`
- Create: `test/storage_permission_gate_test.dart`

- [ ] **Step 1: 编写 `test/storage_permission_gate_test.dart` 失败测试**

验证：
1. 未授权时展示 `ValueKey('storage-permission-screen')`，不调用 `onGranted`；
2. 点击 `ValueKey('storage-permission-grant')` 调用 `platform.requestStoragePermission()`；
3. 模拟切回前台（`AppLifecycleState.resumed`）且权限变为 `true` 后，自动触发 `onGranted` 且仅触发一次；
4. 点击 `ValueKey('storage-permission-exit')` 调用 `platform.quit()`。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/storage_permission_gate_test.dart`
Expected: FAIL（`storage_permission_screen.dart` 尚不存在）。

- [ ] **Step 3: 补充 `lib/core/i18n/builtin_packs.dart` 移动端词条**

在 `zh-CN` 与 `en` 语言包中统一补充本次所需词条：
- `permission.storage.title` / `permission.storage.body` / `permission.storage.pathHint` / `permission.storage.grant` / `permission.storage.recheck` / `permission.storage.exit`
- `mobile.backToShelf` / `mobile.openCatalog` / `mobile.toolbar.undo` / `mobile.toolbar.redo` / `mobile.toolbar.hideKeyboard`
- `export.share` / `export.shareFailed` / `settings.logsShare` / `settings.logsEmpty` / `dirPicker.title` / `dirPicker.newFolder` / `dirPicker.selectHere` / `dirPicker.up`

- [ ] **Step 4: 创建 `lib/ui/storage_permission_screen.dart`**

构建独立轻量的 `FluentApp` 壳（浅/深主题跟随系统，内置 `HarmonyOSSansSC`），监听 `AppLifecycleListener(onResume: _recheck)`：
- 展示品牌印记、标题「需要文件访问权限」、清晰说明作品将存放在手机公共目录 `Documents/No White Writer`（卸载不丢数据、支持与电脑同步）；
- 主按钮 `FilledButton(key: ValueKey('storage-permission-grant'))` 调用 `requestStoragePermission()`，并立即复检（兼容 Android 8–10 对话框直接返回）；
- 若跳转系统设置页，切回 App 时 `onResume` 自动调用 `hasStoragePermission()`，一旦返回 `true` 立即回调 `onGranted()` 移交主启动流程。

- [ ] **Step 5: 修改 `lib/main.dart` 支持权限门禁与 Android 跳过 FUSE 文件锁**

在 `_bootstrap()` 中：
1. `final PlatformServices platform = createPlatformServices();`
2. 若 `platform.requiresStoragePermission && !await platform.hasStoragePermission()`：
   - 挂载 `StoragePermissionScreen(platform: platform, onGranted: () => unawaited(_continueBootstrap(platform)))` 并 `return;`（绝不在未授权时创建目录或读写私有存储）。
3. 否则直接调用 `await _continueBootstrap(platform);`。
4. 在 `_continueBootstrap(platform)` 中：
   - `final InstanceLock lock = InstanceLock(paths.instanceLockFile.path);`
   - 仅当 `platform.usesInstanceLockFile` 为 `true` 时调用 `lock.tryAcquire()`（Android 上直接跳过外部存储 `flock`）。

- [ ] **Step 6: 运行测试与全量现有测试确认无回归**

Run:
```powershell
flutter test test/storage_permission_gate_test.dart
flutter test test/startup_safety_test.dart
```
Expected: 全部 PASS。

- [ ] **Step 7: 提交权限门禁与公共目录启动流**

Run:
```powershell
git add lib/ui/storage_permission_screen.dart lib/main.dart lib/core/i18n/builtin_packs.dart test/storage_permission_gate_test.dart
git commit -m "feat(android): add storage permission onboarding gate and skip FUSE instance lock on Android"
```

---

## 阶段三：手机端单页栈导航、安全区、覆盖抽屉与系统返回

### Task 4: 状态栏明暗跟随、紧凑全铺画布与单页栈导航

**Files:**
- Modify: `lib/app.dart`
- Modify: `lib/ui/page_frame.dart`
- Modify: `lib/ui/workspace_shell.dart`
- Modify: `lib/ui/shelf_page.dart`
- Modify: `lib/ui/editor_page.dart`
- Create: `test/mobile_navigation_and_layout_test.dart`

- [ ] **Step 1: 编写 `test/mobile_navigation_and_layout_test.dart` 失败测试**

在 `390×844` 手机竖屏视口下（使用 `tester.view.physicalSize = const Size(390, 844)` 与 `devicePixelRatio = 1.0`，`FakePlatformServices` 设置 `supportsCustomTitleBar = false`、`isMobile = true`）：
1. 书架页不渲染 `ValueKey('window-title-bar')` 与 `ValueKey('window-tab-strip')`，渲染紧凑书架顶栏，且无 `RenderFlex` 溢出；
2. 点击书籍进入编辑页，渲染紧凑编辑页顶栏（`ValueKey('mobile-editor-back')` 与 `ValueKey('mobile-editor-catalog')`），正文左右留白为 `20px`；
3. 点击 `ValueKey('mobile-editor-catalog')` 打开覆盖式目录抽屉，渲染遮罩 `ValueKey('mobile-sidebar-scrim')`，写作画布 `left == 0` 不被右挤；
4. 触发系统返回（`Navigator.maybePop` / `PopScope`）：抽屉开着时先关抽屉；抽屉关着时保存并返回书架页。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/mobile_navigation_and_layout_test.dart`
Expected: FAIL。

- [ ] **Step 3: 在 `lib/app.dart` 中添加状态栏/导航栏明暗自动跟随**

在 `builder` 中根据 `effective.background.computeLuminance() > 0.5` 计算 `Brightness iconBrightness`（浅底用 `Brightness.dark`，暗底用 `Brightness.light`），用 `AnnotatedRegion<SystemUiOverlayStyle>` 包裹根节点：
```dart
final bool lightSurface = effective.background.computeLuminance() > 0.5;
final SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: lightSurface ? Brightness.dark : Brightness.light,
  statusBarBrightness: lightSurface ? Brightness.light : Brightness.dark,
  systemNavigationBarColor: effective.background,
  systemNavigationBarIconBrightness:
      lightSurface ? Brightness.dark : Brightness.light,
);
```

- [ ] **Step 4: 更新 `lib/ui/page_frame.dart` 与 `lib/ui/workspace_shell.dart`**

- `AppPageFrame`：当 `Breakpoints.isCompact(context)` 为 `true` 时直接返回 `ColoredBox(key: const ValueKey('app-page-frame'), color: paperOrInk(context), child: child)`（无 6px 边距、无圆角发丝框）。
- `WorkspaceShell`：
  - `final bool compact = Breakpoints.isCompact(context);`
  - 当 `!compact` 时保留现有 `WindowTitleBar` + `WindowTabStrip`；
  - 当 `compact` 时隐藏 `WindowTitleBar` + `WindowTabStrip`，整壳以 `paperOrInk(context)` 为底，并在编辑页时提供 `onRequestBack: _selectHome`。

- [ ] **Step 5: 适配 `lib/ui/shelf_page.dart` 紧凑移动布局**

- `Breakpoints.isCompact(context)` 时：
  - 顶栏包裹 `SafeArea(bottom: false)`，外边距收敛为 `EdgeInsets.symmetric(horizontal: 16, vertical: 12)`；
  - 顶部两行轻排或紧凑单行（第一行：标题 + 统计，右侧排序/设置/新建图标；点击搜索图标展开全宽搜索框），避免 360dp 屏幕水平溢出；
  - `PopScope(canPop: !_searchExpanded && _query.isEmpty, ...)` 在搜索展开或有词时按返回键先清空收起搜索；
  - 书封网格在紧凑宽度下使用 2 列弹性布局（`crossAxisSpacing: 14`, `mainAxisSpacing: 16`），确保 360dp 下每卡完整显示无截断。

- [ ] **Step 6: 适配 `lib/ui/editor_page.dart` 紧凑顶栏、覆盖式抽屉、稿纸边距与返回优先级**

- 当 `Breakpoints.isCompact(context)` 为 `true`：
  - 顶部渲染 `SafeArea(bottom: false)` 紧凑顶栏（高 `48dp` + `1px` 底发丝线）：返回书架按钮 `ValueKey('mobile-editor-back')`、目录按钮 `ValueKey('mobile-editor-catalog')`、居中/居左书名或章名（单行省略）、保存状态圆点 + 字数、设置按钮；
  - 侧栏抽屉在紧凑模式下：`paneWidth = math.min(300.0, width * 0.82)`，`canvasLeft = 0`，画布上方叠加半透明暗色遮罩 `ValueKey('mobile-sidebar-scrim')`（点击遮罩调用 `_closePane()`），抽屉滑盖在最上层（隐藏桌面左上角浮空 `SidebarToggleButton` 与右下角 `_compactStatus`，避免与移动顶栏/键盘工具条重叠）；
  - 在紧凑模式下，目录中点击章节打开后自动 `_closePane()`；
  - 正文 `Padding` 在紧凑模式下由 `EdgeInsets.fromLTRB(44, 52, 44, 0)` 收敛为 `EdgeInsets.fromLTRB(20, 20, 20, 0)`；
  - `PopScope` 返回键顺序：若 `workspace.moving` → `workspace.exitMove()`；否则若 `_paneOpen` → `_closePane()`；否则执行现有 `_handleBack()`（保存 flush + 返回书架）。

- [ ] **Step 7: 运行新增测试与全量桌面导航回归测试**

Run:
```powershell
flutter test test/mobile_navigation_and_layout_test.dart test/tabbed_workspace_test.dart test/sidebar_edge_handle_test.dart test/shelf_layout_feedback_test.dart
```
Expected: 全部 PASS。

- [ ] **Step 8: 提交手机端导航与布局改造**

Run:
```powershell
git add lib/app.dart lib/ui/page_frame.dart lib/ui/workspace_shell.dart lib/ui/shelf_page.dart lib/ui/editor_page.dart test/mobile_navigation_and_layout_test.dart
git commit -m "feat(mobile): add single-stack navigation, SafeArea, overlay drawer and Android back handling"
```

---

## 阶段四：底部操作面板、全屏设置页、目录选择器与键盘快捷写作条

### Task 5: 手机端底部操作面板（Bottom Sheet）与全屏设置页

**Files:**
- Modify: `lib/ui/context_menu.dart`
- Modify: `lib/ui/settings_menu.dart`
- Create: `test/mobile_menus_and_toolbar_test.dart`

- [ ] **Step 1: 在 `test/mobile_menus_and_toolbar_test.dart` 编写底部面板与全屏设置页失败测试**

验证：
1. `390×844` 下调用 `showContextMenu` 渲染 `ValueKey('mobile-action-sheet')`，菜单项高度 `>= 48.0`；点击带子项的「导出」钻入二级列表并可选中 `export-txt` 返回；
2. `390×844` 下打开设置页渲染全屏容器 `ValueKey('settings-menu')` 且顶部分类条可切换至「文件」「关于」，无 `RenderFlex` 溢出；
3. `1280×820` 桌面宽屏下仍渲染原指针锚定 `ValueKey('context-menu-tree')` 与 800px 居中设置弹窗。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/mobile_menus_and_toolbar_test.dart`
Expected: FAIL。

- [ ] **Step 3: 改造 `lib/ui/context_menu.dart` 增加紧凑底部操作面板**

在 `showContextMenu(...)` 中判断 `Breakpoints.isCompact(context)`：
- 为 `true` 时推入 `_MobileSheetRoute`（半透明暗色遮罩 + 底部圆角 `L2` 面板 + `SafeArea(top: false)` + 顶部小拖条）；
- 使用栈 `List<({String? title, List<MenuAction> actions})>` 支持带 `children` 的子菜单（如「导出 → TXT / EPUB」）原地钻入二级列表，二级列表顶部显示返回箭头与父级标题；
- 每行高度固定 `minHeight: 48`，`destructive` 项文字用 `dangerColor(context)`。

- [ ] **Step 4: 改造 `lib/ui/settings_menu.dart` 增加紧凑全屏设置页**

在 `_SettingsDialog.build` 中判断 `final bool compact = Breakpoints.isCompact(context);`：
- 当 `compact` 为 `true` 时，返回全屏 `SafeArea` 页面（铺满 `menuSurfaceColor(context)`，`key: const ValueKey('settings-menu')`）：
  - 顶栏：标题 + `IconButton(key: ValueKey('settings-close'))`；
  - 横向可滚动分类条（`SingleChildScrollView(scrollDirection: Axis.horizontal)`），复用 `SettingsCategory.values` 胶囊样式；
  - `Expanded` 包裹 `SingleChildScrollView(key: ValueKey(_category), padding: EdgeInsets.all(16), child: _categoryBody(...))`；
  - 下拉框在紧凑模式下取消 `168px` 固定宽度，改为自适应宽度。
- 当 `!compact` 时保持现有 800×468 `ContentDialog` 一字不改。

- [ ] **Step 5: 运行测试与现有设置/菜单回归测试**

Run:
```powershell
flutter test test/mobile_menus_and_toolbar_test.dart test/settings_menu_test.dart test/menu_revision_test.dart
```
Expected: 全部 PASS。

- [ ] **Step 6: 提交底部操作面板与全屏设置页**

Run:
```powershell
git add lib/ui/context_menu.dart lib/ui/settings_menu.dart test/mobile_menus_and_toolbar_test.dart
git commit -m "feat(mobile): render context menus as bottom sheets and settings full-screen on compact screens"
```

---

### Task 6: 实现键盘上方写作快捷条 `EditorKeyboardToolbar`

**Files:**
- Create: `lib/ui/editor_keyboard_toolbar.dart`
- Modify: `lib/ui/editor_page.dart`
- Modify: `test/mobile_menus_and_toolbar_test.dart`

- [ ] **Step 1: 在 `test/mobile_menus_and_toolbar_test.dart` 补充键盘快捷条失败测试**

验证：
1. 点击 `“”` 按钮向正文光标处插入 `“”` 并将光标落在引号中间（`selection.baseOffset == insertPos + 1`）；
2. 点击 `……` / `——` 插入对应符号并将光标移至符号后；
3. 当 `editor.text.value.composing` 处于有效组词区时，点击标点按钮不改写文本；
4. 点击撤销/重做按钮触发 `UndoHistoryController.undo()` / `redo()`；
5. 点击收起键盘按钮触发 `onDismissKeyboard`。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/mobile_menus_and_toolbar_test.dart`
Expected: FAIL（`editor_keyboard_toolbar.dart` 尚不存在）。

- [ ] **Step 3: 创建 `lib/ui/editor_keyboard_toolbar.dart`**

实现 `EditorKeyboardToolbar`：
- 接收 `TextEditingController controller`、`UndoHistoryController undoController`、`bool disabled`、`bool composing`、`int wordCount`、`Color statusDotColor`、`VoidCallback onDismissKeyboard`；
- 标点插入逻辑封装为纯静态方法 `insertSnippet(TextEditingController controller, String text, {int cursorOffsetFromEnd = 0})`（方便单元测试）：
  - 若 `!controller.value.composing.isCollapsed` 或 `!controller.selection.isValid`，直接返回；
  - 替换选区并把光标精确放到 `start + text.length - cursorOffsetFromEnd`（例如 `“”` 传 `cursorOffsetFromEnd: 1`，光标自动停在双引号之间）；
- 布局：高 `44dp`、`troughSurfaceColor(context)` 背景 + 顶 `1px` `hairline` 边；左侧横向滚动符号按钮（`“”`、`……`、`——`、`，`、`。`），右侧 `ValueListenableBuilder<UndoHistoryValue>` 驱动的撤销/重做图标、字数与状态点、收起键盘按钮；全部按钮所在区域包 `FocusScope(canRequestFocus: false)` 防止抢焦点。

- [ ] **Step 4: 在 `lib/ui/editor_page.dart` 中挂载 `UndoHistoryController` 与 `EditorKeyboardToolbar`**

- 在 `_EditorPageState` 中持有 `UndoHistoryController _bodyUndo = UndoHistoryController();`，当 `_lastChapterId` 变化切章时重建/清空历史（dispose 旧实例，避免跨章误撤销）；
- 将 `undoController: _bodyUndo` 传给正文 `TextField`；
- 当 `(widget.platform.isMobile || Breakpoints.isCompact(context)) && MediaQuery.viewInsetsOf(context).bottom > 0 && workspace.chapter != null` 时，在 `_writingArea` 的 `Column` 底部渲染 `EditorKeyboardToolbar`（外包 `Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom))` 或依赖 `resizeToAvoidBottomInset` 确保精确贴合软键盘上缘，不双重抬升）。

- [ ] **Step 5: 运行测试与编辑器既有测试验证**

Run:
```powershell
flutter test test/mobile_menus_and_toolbar_test.dart test/editor_text_feedback_test.dart test/editor_composing_guard_test.dart
```
Expected: 全部 PASS。

- [ ] **Step 6: 提交键盘快捷写作条**

Run:
```powershell
git add lib/ui/editor_keyboard_toolbar.dart lib/ui/editor_page.dart test/mobile_menus_and_toolbar_test.dart
git commit -m "feat(mobile): add above-keyboard writing toolbar with punctuation, undo/redo and keyboard dismiss"
```

---

### Task 7: 实现 Android 外部存储目录选择器 `AndroidDirectoryPickerDialog`

**Files:**
- Create: `lib/ui/android_directory_picker_dialog.dart`
- Create: `test/android_directory_picker_test.dart`

- [ ] **Step 1: 编写 `test/android_directory_picker_test.dart` 失败测试**

在临时目录构造嵌套子目录结构，验证：
1. 展示当前路径与子目录列表（按字母排序，隐藏点开头目录）；
2. 点击子目录进入下一级，点击返回上一级退回（但不越出 `rootDirectory` 边界）；
3. 点击「新建文件夹」创建真实目录并自动进入；
4. 点击「选择当前目录」返回完整绝对路径字符串，点击取消返回 `null`。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/android_directory_picker_test.dart`
Expected: FAIL。

- [ ] **Step 3: 创建 `lib/ui/android_directory_picker_dialog.dart`**

提供 `Future<String?> showAndroidDirectoryPicker(BuildContext context, {required Directory rootDirectory, String? initialDirectory})`：
- 仅枚举真实目录（`listSync` 捕获单目录权限异常），按名称排序；
- 顶部显示面包屑/当前路径、返回上一级按钮与新建文件夹按钮；
- 底部固定「取消」与 `FilledButton`「选择此目录」；
- 移动端窄屏全屏自适应，绝不溢出。

- [ ] **Step 4: 运行测试确认通过并提交**

Run:
```powershell
flutter test test/android_directory_picker_test.dart
git add lib/ui/android_directory_picker_dialog.dart test/android_directory_picker_test.dart
git commit -m "feat(android): add external storage directory picker dialog for custom data directory"
```

---

## 阶段五：直存公共导出、Android 系统分享与日志分享

### Task 8: 打通直存导出、分享文件与设置页移动端目录/日志动作

**Files:**
- Modify: `lib/ui/export_actions.dart`
- Modify: `lib/ui/export_notice.dart`
- Modify: `lib/ui/shelf_page.dart`
- Modify: `lib/ui/chapter_pane.dart`
- Modify: `lib/ui/chapter_catalog_menus.dart`
- Modify: `lib/ui/editor_page.dart`
- Modify: `lib/ui/settings/data_directory_section.dart`
- Modify: `lib/ui/settings/system_directories_section.dart`
- Modify: `lib/ui/settings_menu.dart`
- Create: `test/mobile_export_and_share_test.dart`

- [ ] **Step 1: 编写 `test/mobile_export_and_share_test.dart` 失败测试**

验证：
1. `usesDirectExport == true` 时触发导出**不会**调用 `selectDirectory`，直接将 TXT/EPUB 写入 `exportDefaultRoot()` 并弹出 `ExportNotice`；
2. 弹窗内展示文件路径与 `ValueKey('export-share-file')`（「分享文件」按钮），点击调用 `platform.shareFile(filePath)`，不展示桌面「打开文件夹」按钮；
3. `supportsRevealInFileManager == false` 时，设置「文件」页隐藏 `ValueKey('settings-open-data-path')`，日志区展示 `ValueKey('settings-share-latest-log')` 并在有日志文件时调用 `platform.shareFile`；
4. Android 端点击「更改数据目录」弹出 `AndroidDirectoryPickerDialog` 而非调用不可用的 `file_selector`。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/mobile_export_and_share_test.dart`
Expected: FAIL。

- [ ] **Step 3: 更新 `lib/ui/export_notice.dart` 与 `lib/ui/export_actions.dart`**

- `showExportNotice` 新增可选参数 `Future<void> Function(String path)? shareFile`；存在时渲染主操作或次操作按钮 `ValueKey('export-share-file')`（「分享文件」），异常时在弹窗内柔和提示失败原因。
- `runInteractiveExport` 新增可选参数 `Future<String> Function()? resolveDirectDirectory` 与 `Future<bool> Function(String path)? shareFile`：
  - 若 `preselectedDirectory == null && resolveDirectDirectory != null`：直接 `targetDir = await resolveDirectDirectory()`（跳过 `pickOutputDirectory`）；
  - 导出完成后，若 `shareFile != null` 将分享回调注入 `showExportNotice`；若 `revealPath` 可用则保持「打开文件夹」。

- [ ] **Step 4: 贯通 `ShelfPage`、`EditorPage`、`ChapterPane`、`ChapterCatalogMenus` 与设置页**

- 书架/目录的导出调用统一根据 `platform.usesDirectExport` 传入 `resolveDirectDirectory: () async => (await platform.exportDefaultRoot()).path`，根据 `platform.supportsShareFile` 传入 `shareFile: platform.shareFile`，根据 `platform.supportsRevealInFileManager` 决定是否传 `revealPath`。
- `SettingsMenu` / `DataDirectorySection`：
  - `selectDirectory` 在 `platform.isMobile` 时改为调用 `showAndroidDirectoryPicker(context, rootDirectory: Directory('/storage/emulated/0'), initialDirectory: initialDirectory)`；
  - `DataDirectorySection` 新增 `bool supportsOpenDirectory = true`，Android 传 `false` 隐藏「打开文件夹」按钮（保留「复制路径」「更改」「恢复默认」）。
- `SystemDirectoriesSection`：
  - 新增 `bool supportsOpenDirectory = true` 与 `Future<void> Function()? onShareLatestLog`；
  - Android 上显示日志路径说明 +「分享最新日志」按钮（扫描 `paths.logsDir` 下最新修改的 `.log` 文件调用 `platform.shareFile`）。

- [ ] **Step 5: 运行新增测试与现有导出/数据目录回归测试**

Run:
```powershell
flutter test test/mobile_export_and_share_test.dart test/export_dialog_test.dart test/data_directory_test.dart
```
Expected: 全部 PASS。

- [ ] **Step 6: 提交直存导出与分享链路**

Run:
```powershell
git add lib/ui/export_actions.dart lib/ui/export_notice.dart lib/ui/shelf_page.dart lib/ui/chapter_pane.dart lib/ui/chapter_catalog_menus.dart lib/ui/editor_page.dart lib/ui/settings/ test/mobile_export_and_share_test.dart
git commit -m "feat(android): direct export to public Downloads, system Share Sheet and Android directory picker"
```

---

## 阶段六：分包打包脚本、CI/Release 自动化与发布文档

### Task 9: 编写统一 Android 分包打包与校验脚本 `tool/build_android_apk.dart`

**Files:**
- Create: `tool/android_package_config.dart`
- Create: `tool/build_android_apk.dart`
- Create: `test/android_build_script_test.dart`

- [ ] **Step 1: 编写 `test/android_build_script_test.dart` 失败测试**

验证：
1. `AndroidPackageOptions.parse` 正确解析 `--skip-build`、`--require-release-signing`、`--source-dir`、`--output-dir`、`--help`，拒绝重复/未知参数；
2. 给定版本 `0.3.6+1` 与模拟的 `app-arm64-v8a-release.apk`、`app-armeabi-v7a-release.apk`，`stageAndroidApks(...)` 在输出目录生成：
   - `no-white-writer-0.3.6-android-arm64-v8a.apk` + `.sha256`
   - `no-white-writer-0.3.6-android-armeabi-v7a.apk` + `.sha256`
   且校验文件格式严格为 `<64位hex>  <文件名>\n`；
3. 输出目录已存在任一同名文件时抛出 `StateError` 拒绝覆盖。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/android_build_script_test.dart`
Expected: FAIL。

- [ ] **Step 3: 创建 `tool/android_package_config.dart` 与 `tool/build_android_apk.dart`**

复用 `tool/installer_config.dart` 的 `parseInstallerVersion` 与 `tool/installer_checksum.dart` 的 `installerSha256`：
- 固定目标 ABI 列表：`const androidReleaseAbis = ['arm64-v8a', 'armeabi-v7a'];`
- 构造命令：`flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64`（若传入 `--require-release-signing`，启动子进程时注入环境变量 `ANDROID_REQUIRE_RELEASE_SIGNING=true`，同时在调用前于 Dart 侧提前核验环境变量 / `android/key.properties` 完整性，第一时间给出清晰报错）；
- 校验两份输入 APK 非空后复制到 `build/packages/no-white-writer-<base>-android-<abi>.apk` 并写入同名 `.sha256`。

- [ ] **Step 4: 运行脚本单元测试与本机实编 APK 验证**

Run:
```powershell
flutter test test/android_build_script_test.dart
dart run tool/build_android_apk.dart
```
Expected: 单测全绿，且本机成功在 `build/packages/` 产出 `arm64-v8a`、`armeabi-v7a` 两份 APK 及 `.sha256` 文件。

- [ ] **Step 5: 提交打包脚本与测试**

Run:
```powershell
git add tool/android_package_config.dart tool/build_android_apk.dart test/android_build_script_test.dart
git commit -m "feat(android): add split-ABI APK packaging and SHA-256 checksum script"
```

---

### Task 10: 接入 GitHub Actions CI / Release 与完善发布文档

**Files:**
- Modify: `.github/workflows/ci.yml`
- Modify: `.github/workflows/release.yml`
- Create: `docs/android-release.md`
- Modify: `docs/版本控制与发布规范.md`
- Modify: `README.md`

- [ ] **Step 1: 在 `.github/workflows/ci.yml` 中新增 `android-build` Job**

在 `jobs:` 下新增：
```yaml
  android-build:
    name: Android APK 分包构建验证
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'

      - uses: subosito/flutter-action@v2
        with:
          flutter-version: ${{ env.FLUTTER_VERSION }}
          channel: stable
          cache: true

      - name: 依赖安装（按 pubspec.lock）
        run: flutter pub get

      - name: 构建 Android 分包 APK 并计算 SHA-256
        run: dart run tool/build_android_apk.dart

      - name: 上传构建产物
        uses: actions/upload-artifact@v5
        with:
          name: android-apk-release-${{ github.sha }}
          path: |
            build/packages/*-android-*.apk
            build/packages/*-android-*.apk.sha256
          retention-days: 7
```

- [ ] **Step 2: 升级 `.github/workflows/release.yml` 为双平台并行构建 + 统一发布**

将 `release.yml` 组织为 4 个清晰 Job：
1. `verify`（`ubuntu-latest`）：`flutter pub get` → `dart format --output=none --set-exit-if-changed .` → `flutter analyze` → `flutter test` → 校验标签与 `pubspec.yaml` 版本一致。
2. `windows-release`（`needs: verify`，`windows-latest`）：构建 Windows x64 安装包 + `.sha256`，通过 `actions/upload-artifact@v5` 上传 `release-windows`。
3. `android-release`（`needs: verify`，`ubuntu-latest`）：
   - 先显式校验 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD` 四个 Secrets 均非空，任一缺失立刻 `exit 1` 报错；
   - 将 Base64 解码写入 `${{ runner.temp }}/release-keystore.jks`；
   - 设置 `ANDROID_KEYSTORE_PATH` 等 4 个环境变量并执行 `dart run tool/build_android_apk.dart --require-release-signing`；
   - 上传 `release-android` artifact（并在 `if: always()` 步骤删除临时 keystore 文件）。
4. `publish-release`（`needs: [windows-release, android-release]`，`ubuntu-latest`）：下载两份 artifact，汇总写入 `GITHUB_STEP_SUMMARY`，调用 `softprops/action-gh-release@v2` 一次性发布 Windows `.exe` + Android `arm64-v8a`/`armeabi-v7a` `.apk` 及全部 `.sha256`。

- [ ] **Step 3: 编写 `docs/android-release.md` 并更新 `docs/版本控制与发布规范.md` 与 `README.md`**

- `docs/android-release.md` 包含：
  1. 使用 `keytool` 生成正式发布密钥（`.jks`）的完整命令与安全保管提醒；
  2. 本地开发签发配置 `android/key.properties` 模板；
  3. PowerShell / bash 一键生成 `ANDROID_KEYSTORE_BASE64` 与配置 GitHub Repository Secrets（4 个变量名与说明）；
  4. `arm64-v8a` 与 `armeabi-v7a` 选型及手机首次授予「所有文件访问权限」说明。
- 更新 `docs/版本控制与发布规范.md` §5.2/§5.3 补充 `android-build` 与 `android-release` 产物说明。
- 更新 `README.md` 下载安装说明（新增 Android APK 项）与 ToDo List。

- [ ] **Step 4: 执行完整本地门禁验证**

Run:
```powershell
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
dart run tool/build_android_apk.dart
```
Expected: 格式 0 变化、`flutter analyze` 0 问题、全量 `flutter test` 全部 PASS、Android 两份分包 APK 与 `.sha256` 全部生成。

- [ ] **Step 5: 提交 CI/CD 与发布文档**

Run:
```powershell
git add .github/workflows/ci.yml .github/workflows/release.yml docs/android-release.md docs/版本控制与发布规范.md README.md
git commit -m "ci(android): add Android split-APK CI gate, signed GitHub Release job and release docs"
```
