# 关于页版本、更新检查与侧栏状态

跟进既有 `feature/ui-layout-settings-refresh` 分支，不提交、不推送。

## 设计

- 关于页通过 `package_info_plus` 读取 Flutter 打包元数据，展示 `version+buildNumber`，不再在中英文翻译中写死版本。修改 pubspec 后重新构建即可同步；版本比较使用 `pub_semver` 并忽略构建元数据。
- “检查更新”仅点击时访问官方仓库 GitHub latest release API，限定正式版；覆盖在途禁用、已是最新版、新版、响应异常及网络错误，错误可重试。
- 发现新版后提供系统浏览器打开固定官方 releases/latest 下载页的入口，不自动下载/安装。平台边界处理 URL 打开失败。
- 编辑标题栏不再展示保存状态和字数；与左下齿轮共用侧栏底部，右侧紧凑两行展示，保留状态颜色和实时刷新，折叠隐藏。

## 执行

- [x] 关于页版本同步回归测试在旧实现失败（仍显示旧 0.4.0）。
- [x] 实现运行时版本和按需更新检查，增加可注入 IO 的测试。
- [x] 侧栏状态布局与保存/失败/重试回归。
- [x] 定向与完整 Flutter 测试。
- [x] analyze、格式、差异检查。
- [x] Windows release 构建。
- [x] 默认数据目录下的普通启动与现有作品校验。

## 验证记录

- RED：关于页仍为旧版本时版本同步断言失败；侧栏状态迁移前 20 通过、13 项预期失败。
- RED → GREEN：补测连续两次版本读取失败后重试，先得到禁用按钮的预期失败，再修正状态条件；关于页与更新检查、传输边界 30 项通过。
- 传输覆盖使用 HttpOverrides 执行实际请求路径：GitHub 请求头、403/404/500、1MiB 上限、连接及响应体停滞的 15 秒超时、客户端释放；无真实网络依赖。
- 关于组件覆盖初始版本/检查/浏览器启动在途销毁，以及在途禁用和防重入。
- 侧栏覆盖桌面与浮层、240/280px、双倍字号长状态、保存状态与重试、实时字数、收起重开；定向 33 项通过。
- 完整 `flutter test --reporter expanded`：507 项全部通过（`.devdata/about-updates-status-tests.log`）。
- `flutter analyze --no-pub`：No issues found；28 个变动 Dart 文件格式零变更；平台感知 whitespace 检查通过。
- 最后一次仅调整 monochrome 测试格式后，该文件 6 项重新通过；保留原有换行约定。

- `flutter build windows --release`：72.0 秒成功；原生 EXE 的 ProductVersion 与 FileVersion 均为 `0.2.0+1`。
- 普通启动验收通过：发布 ZIP 解压至 Downloads，23 个文件哈希一致；默认 AppData 下显示预期窗口、正常关闭退出码 0，8 个既有作品文件哈希保持不变。
- 验收包：`build/packages/no-white-writer-0.2.0-1-windows-x64-20261111-225048.zip`，SHA256 `7E660E3620B1BFE0B5D9885BE95D8ADB58EAAE51302981A7B6833EEC400FA214`。
- 首次启动验收被原有实例占锁挡住（日志未出现新实例 acquired，锁文件仍为旧 PID）；确认原有实例退出后重跑通过，未删除锁文件或更改生产启动代码。PowerShell 仅对验收进程设置脚本策略，系统配置未变。
- Git 分支仍为 `feature/ui-layout-settings-refresh`，HEAD 仍为 `443c04004cea2aa6a9f2ed3ff002d08c32330f43`，未提交、未推送。

## 外部观察

2026-11-11：匿名请求 `https://api.github.com/repos/userSigma/no-white-writer/releases/latest` 返回 HTTP 404。应用应如实显示检查失败并允许重试，不把失败当作“已是最新”；无需、也不读取本机 GitHub 凭据。
