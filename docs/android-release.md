# Android 发布与签名说明

本文档说明不白写作（No White Writer）Android 版的打包环境、正式发布签名配置、GitHub Actions 自动签发流程，以及最终用户的安装与首次授权方式。

## 1. 应用身份与环境要求

| 项目 | 配置值 |
|---|---|
| 应用 ID（`applicationId` / `namespace`） | `io.github.usersigma.nowhitewriter` |
| 最低支持系统（`minSdk`） | `26`（Android 8.0 及以上） |
| JDK 要求 | **JDK 17**（`JavaVersion.VERSION_17` / `JvmTarget.JVM_17`；Gradle 9.5.0 与 AGP 9.3.1 最低要求 JDK 17，推荐 Temurin 17） |
| Flutter SDK | `3.50.2`（与 CI / Release 工作流锁定一致） |
| 打包脚本入口 | [tool/build_android_apk.dart](<../tool/build_android_apk.dart>) |

## 2. 首次生成正式发布签名密钥

Android 要求同一 `applicationId` 的所有正式升级版本必须使用同一套发布签名密钥签署。首次发布前，在本机使用 JDK 自带的 `keytool` 生成 PKCS12 格式密钥库（建议放在仓库目录之外）：

```bash
keytool -genkeypair \
  -v \
  -keystore nww-release.jks \
  -storetype PKCS12 \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -alias nww-release
```

Windows PowerShell 中执行（单行或使用反引号换行）：

```powershell
keytool -genkeypair -v -keystore "C:\keys\nww-release.jks" -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias nww-release
```

执行后按提示设置密钥库密码与证书信息即可（PKCS12 格式下密钥密码与密钥库密码通常一致）。

> **重要警告（请务必备份密钥）：**
> 1. **严禁将 `.jks` / `.keystore` 文件或 `android/key.properties` 提交到 Git 仓库。**
> 2. 请将生成的密钥库文件、密码与别名妥善备份至离线加密介质或密码管理器。一旦丢失签名密钥，Android 系统会因签名不一致而**拒绝覆盖升级旧版本**，用户只能卸载旧版后重新安装。

## 3. 本机签发配置与构建命令

### 3.1 配置 `android/key.properties`

在 `android/` 目录下新建 `android/key.properties`（该文件及 `*.jks`、`*.keystore` 均已加入 [.gitignore](<../.gitignore>)，不会被 Git 追踪）：

```properties
storePassword=你的密钥库密码
keyPassword=你的密钥密码
keyAlias=nww-release
storeFile=C:/keys/nww-release.jks
```

- Windows 下 `storeFile` 请使用正斜杠 `/`（如 `C:/keys/nww-release.jks`），或填写相对于 `android/` 目录的相对路径；避免使用单个反斜杠 `\`（Java `.properties` 规范会将其视为转义字符）。
- 同样支持通过环境变量提供签名凭据（`ANDROID_KEYSTORE_PATH`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`），环境变量优先级高于 `android/key.properties`。

### 3.2 本机打包命令

在仓库根目录执行：

```powershell
# 1. 正式签名打包（推荐用于发布）：
#    会前置校验签名凭据与密钥文件，并注入 ANDROID_REQUIRE_RELEASE_SIGNING=true；
#    若缺失任一项或文件不存在则立即失败，杜绝静默回退到调试签名。
dart run tool/build_android_apk.dart --require-release-signing

# 2. 仅做构建验证（无正式签名凭据时回退 debug 签名，仅供 CI 或本机排错，不可用于正式分发）：
dart run tool/build_android_apk.dart
```

脚本会调用 `flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64`，并将产物整理至 `build/packages/`（若已存在同名 APK 或 `.sha256` 文件则直接报错拒绝覆盖）。更多参数可用 `dart run tool/build_android_apk.dart --help` 查看。

## 4. GitHub Repository Secrets 配置

`.github/workflows/release.yml` 在推送 `v*` 标签时会自动构建正式签名的 Android 分包 APK，并与 Windows 安装包一起发布到同一个 GitHub Release。

### 4.1 将密钥库转换为无换行 Base64

**Windows PowerShell**（直接复制到剪贴板，不在终端回显）：

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\keys\nww-release.jks")) | Set-Clipboard
```

**Linux / Git Bash**：

```bash
base64 -w 0 /path/to/nww-release.jks
```

**macOS（通用无换行写法）**：

```bash
base64 -i /path/to/nww-release.jks | tr -d '\r\n'
```

### 4.2 在仓库中录入 4 项 Secrets

前往 GitHub 仓库的 **Settings → Secrets and variables → Actions → Repository secrets**，新增以下 4 项：

| Secret 名称 | 说明 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | 正式签名密钥库（`.jks`）经 Base64 编码后的内容（建议无换行） |
| `ANDROID_KEYSTORE_PASSWORD` | 密钥库密码（对应 `storePassword`） |
| `ANDROID_KEY_ALIAS` | 签名密钥别名（对应 `keyAlias`） |
| `ANDROID_KEY_PASSWORD` | 密钥密码（对应 `keyPassword`） |

### 4.3 防误发保障

- `release.yml` 的 `android-release` job 在解码和构建前会先检查上述 4 项 Secret 是否全部非空；**缺任一项或 Base64 解码为空时会直接失败中止**，不会继续发布调试签名包。
- 构建阶段强制执行 `dart run tool/build_android_apk.dart --require-release-signing`，由打包脚本与 Gradle 双重拦截未签名构建。
- 密钥库仅解码至 `$RUNNER_TEMP/release-keystore.jks`（权限 `600`），且通过 `if: always()` 步骤在作业结束时无条件删除。

## 5. 产物说明、校验与手机端安装

### 5.1 发布产物（按 ABI 分包）

每次正式 Release 会输出以下 4 个 Android 资产（`<版本>` 不含 `+N` 构建号）：

- `no-white-writer-<版本>-android-arm64-v8a.apk`（及同名 `.sha256`）
  - **绝大多数用户首选**：适用于近 8 年主流 64 位 ARM Android 手机与平板。
- `no-white-writer-<版本>-android-armeabi-v7a.apk`（及同名 `.sha256`）
  - 适用于老旧 32 位 ARM Android 设备。

### 5.2 SHA-256 完整性校验

下载 APK 与同名 `.sha256` 文件后，可在电脑或手机终端核对哈希值：

```powershell
# Windows PowerShell
Get-FileHash .\no-white-writer-0.4.1-android-arm64-v8a.apk -Algorithm SHA256
Get-Content .\no-white-writer-0.4.1-android-arm64-v8a.apk.sha256
```

```bash
# Linux / macOS / Termux
sha256sum -c no-white-writer-0.4.1-android-arm64-v8a.apk.sha256
```

### 5.3 手机端安装与首次授权

1. **安装未知来源应用**：通过浏览器或文件管理器点击 APK 安装时，按系统提示授予该来源「允许安装未知应用」权限。
2. **首次启动授予文件访问权限**：
   - 应用首次启动时会展示存储权限引导页：Android 11 及以上（API 30+）需在系统设置中开启「所有文件访问权限」，Android 8–10（API 26–29）需允许读写设备存储。
   - **作品保存位置**：作品直接以明文 UTF-8 文件保存在手机公共目录 `Documents/No White Writer`，**卸载或重装应用不会删除作品**，也便于配合 Syncthing、坚果云等同步工具在手机与电脑之间直接同步目录。
3. **导出与系统分享**：
   - 按章、按卷或按书导出纯文本（TXT）与 EPUB 时，默认写入手机公共目录 `Download/不白写作`。
   - 导出完成后可直接点击分享，通过 Android 系统分享面板（基于 `FileProvider` 安全授权）发送至微信、邮箱、网盘或其他应用。
