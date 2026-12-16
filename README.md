# 不白写作（No White Writer）

一款安静、克制的本地纯文本写作软件——你可以选择由 AI 进行全流程辅助，也可以关闭或完全不使用 AI，由自己自由掌控写作的每一个细节。

## 功能简介

不白写作面向长短篇小说与连载创作，采用「书架 → 卷 → 章」结构，每章以独立 UTF-8 纯文本文件落盘，所有作品与设置保存在本机，随时可读、可备份、可迁移。

在工作流设计上，软件既支持纯粹无干扰的手动写作，也规划了可选的全流程 AI 辅助能力，涵盖**多轮启发式追问**、**有限上下文的语段补写／改写**、**AI 文风消除**、**敏感词检测**、**投稿平台推荐**等环节，让作者按需调用、始终保留最终掌控权。

**当前已实现：**

- **多标签工作区与书架**：浏览器式顶部标签栏支持主页与多部作品自由切换；书架卡片支持按最近编辑或书名排序、浮动搜索、编辑作品信息与备注。
- **卷章目录与自动编号**：侧栏目录支持悬停/边缘呼出与可逆过渡；支持拖放排序、同书跨卷移动，以及全书全局与每卷独立的自动章节序号（阿拉伯／小写中文数字、前后缀、补零、起始值与步长，仅用于显示而不改原名与正文）。
- **专注写作与可靠保存**：内置霞鹜文楷 GB 正文字体，支持字号、行距、自动首行缩进与段间空行调节；停笔自动保存、失焦／切章／关窗前保存、原子写入与 `.bak` 崩溃恢复，单实例锁防止多开冲突。
- **主题与多语言**：内置浅色（纯白）、深色（纯黑）、跟随系统及最多 4 套自定义主题（带实时写作预览与对比度派生），支持可插拔语言包。
- **灵活数据管理与导出**：数据默认存储在 `<系统文档文件夹>\No White Writer`，支持在设置中自定义数据目录（可无损复制现有数据或切换至已有目录）；支持按章、按卷、按书导出 UTF-8（无 BOM）纯文本。

### ToDo List

- [ ] AI 全流程辅助：多轮启发式追问（设定、大纲、人物与情节推演）
- [ ] AI 全流程辅助：有限上下文的语段补写与改写
- [ ] AI 全流程辅助：AI 文风消除
- [ ] AI 全流程辅助：敏感词检测
- [ ] AI 全流程辅助：投稿平台推荐
- [ ] 编辑器：查找与替换
- [ ] 数据管理：整库 ZIP 备份与恢复
- [ ] 写作体验：专注模式
- [x] 跨平台发布：Android 手机端适配与分包构建
- [ ] 跨平台发布：macOS / Linux 适配与构建

## 界面展示

<!-- 暂留空 -->

## 注意事项

遇到错误请在 [Issue](https://github.com/userSigma/no-white-writer/issues) 反馈，在 [Discussions](https://github.com/userSigma/no-white-writer/discussions) 发起讨论或提出疑问；
欢迎 [PR](https://github.com/userSigma/no-white-writer/pulls)，提交前请先阅读 [贡献指南](CONTRIBUTING.md)。

## 下载安装

请前往 GitHub [Releases](https://github.com/userSigma/no-white-writer/releases) 页面下载最新正式版安装包：

### Windows x64

- 下载 `no-white-writer-<版本>-windows-x64-setup.exe` 并运行安装向导（仅提供安装版，不再提供便携压缩包）。安装流程自动跟随系统语言显示，全新安装提供三种目录选项：
  - 默认安装（管理员权限）：`C:\Program Files\No White Writer`
  - 用户安装（当前用户，免管理员权限）：`C:\Users\<用户名>\AppData\Local\Programs\No White Writer`
  - 自定义安装：选择目标文件夹后自动安装至其下的 `No White Writer` 子文件夹
- **版本更新与数据保护**：更新时安装程序会自动探测当前已安装位置，先卸载旧版本再于原目录安装新版本；更新与卸载过程均完整保留你的数据目录、作品、设置与导出文件。

### Android（Android 8.0 及以上）

- 按设备架构选择对应的分包 APK 安装：
  - `no-white-writer-<版本>-android-arm64-v8a.apk`（**推荐**，适用于绝大多数 64 位 Android 手机与平板）
  - `no-white-writer-<版本>-android-armeabi-v7a.apk`（适用于老旧 32 位 Android 设备）
- **首次授权与数据保护**：首次启动需按引导授予文件访问权限（Android 11+ 为「所有文件访问权限」）。作品直接保存在手机公共目录 `Documents/No White Writer`，卸载或更新应用均完整保留你的作品，并方便配合 Syncthing 等工具与电脑跨设备同步。
- **导出与分享**：导出纯文本（TXT）与 EPUB 默认保存至 `Download/不白写作`，并支持调用系统分享直接发送到其他应用。
- 开发者签名与打包说明见 [Android 发布与签名说明](docs/android-release.md)。

### 完整性校验

- 每个 Windows 安装包与 Android APK 均附带同名 `.sha256` 校验文件，可用于核对下载完整性。

---

正文内置字体为 [霞鹜文楷 GB](https://github.com/lxgw/LxgwWenKai)（SIL Open Font License 1.1，许可证随包附于 `assets/fonts/OFL-LXGWWenKai.txt`），界面内置字体为 HarmonyOS Sans SC（HarmonyOS Sans Fonts License Agreement，许可证随包附于 `assets/fonts/LICENSE-HarmonyOS-Sans.txt`）。本项目基于 [GPL-3.0](LICENSE) 开源。
