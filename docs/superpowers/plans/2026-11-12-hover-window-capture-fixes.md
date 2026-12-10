# 右键菜单悬停与 Windows 窗口截图修复

## 范围与证据

- 用户报告：菜单真实鼠标悬停不显示高亮，应用切换不恢复，退出 Win+Shift+S 后才高亮且移动闪烁；窗口截图模式未识别应用。
- 保留当前 feature/ui-layout-settings-refresh 的既有未提交 UI 改动、品牌与布局；不提交或推送 Git。
- 真实输入基线位于 `.devdata/window-input-20261112/baseline-real-hover/report.json`：普通目录 Medium 进程、真实前台鼠标；七次跨行及十二帧行内移动均为菜单底色 #FCFAF5，切换原生比较窗仍相同，截图取消后变为 #F0EFEA。
- 实际运行窗口为无 owner 的可见、未 cloaked、未排除捕获的正常顶层 HWND；无 TOOLWINDOW、NOACTIVATE、LAYERED 标记。不得以盲目修改扩展样式替代根因分析。

## 工作假设与验证

1. 菜单悬停只依赖 Fluent FocusableActionDetector 的高亮模式，没有独立指针绘制状态。以高亮模式变化和真实指针测试证伪。
2. 键盘状态切换时条件插入 FocusBorder 导致按钮子树替换，触发丢失/重复 enter/exit。以按钮 State 身份和连续帧颜色测试证伪。
3. 截图窗口识别可能涉及非客户区或捕获后端；需真实 Snipping Tool 窗口模式与普通原生窗口对照。WGC CreateForWindow 成功只证明直接捕获能力，不等价于系统截图窗口枚举成功。

## 执行顺序

- [x] 补菜单指针高亮、退出清理、键盘/鼠标切换稳定性的行为回归，先观察有效失败。
- [x] 最小修复菜单悬停状态与稳定组件结构，保留键盘导航、子菜单延迟与文本选区。
- [x] 在普通目录发布产物上复跑真实鼠标：首次打开、跨行、行内移动、切应用、截图退出；核对逐帧色值。
- [x] 对照诊断系统截图组件与协议关联问题，安装官方组件并在用户手动确认绑定后，以实际单窗口图片复验。
- [x] 全套测试、静态分析、Windows Release 构建和 diff 检查。
- [x] 沿既有完整 Release ZIP→普通目录→默认 AppData 启动与作品哈希不变流程打包和验收。

## 验收约束

仅控制本轮创建的应用与对照窗口，不关闭用户正在运行的 PID 33576。保留隔离数据、修前/修后报告与截图；不以窗口消息投递替代真实 OS 鼠标，也不以 PrintWindow 或 WGC 直接捕获替代 Snipping Tool 可选性。任何尚未完成的系统验收如实记录。

## 已证实的菜单修复

- 菜单行使用独立的指针进入/移动/退出状态，不再依赖 Fluent 焦点高亮模式；键鼠切换保持同一个按钮 State。
- 常态与悬停底色均不透明，消除透明黑参与颜色补间造成的瞬时暗闪。逐帧亮度回归先观察到 0.8118675918079045 低于预期下界 0.8591101156297413，再修复通过。
- [真实鼠标复验](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/final-real-hover-v2/report.json>)：七次跨行仅目标行高亮；24 帧连续移动均在正常菜单底色与悬停色之间，暗闪帧 0；切换应用及取消系统截图后状态正确。
- 完整 564 项测试通过，静态分析无问题，Windows Release 构建成功。普通目录默认 AppData 启动与正常退出通过，11 个已有作品文件哈希保持不变。
- [完整发布包](<C:/Users/userSigma/no-white-writer/build/packages/no-white-writer-0.2.0-1-windows-x64-20261112-211231.zip>) SHA256：`EB48836415673F89713A09454EFDFE4D4A31E957024CA252CD3F9C716E2C6318`。

## 系统窗口模式诊断与修复

- 修复前直接 WGC 捕获应用成功（1361×805），但未据此宣称系统窗口模式验收通过。
- 修复前[实际窗口模式结果](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/final-system-window-capture-v2/report.json>)生成 2560×1440 整屏；仅读取新剪贴板图像头，尺寸不匹配时不保存屏幕图像。
- 修复前[普通 Win32 阳性对照](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/snip-ordinary-window-positive/report.json>)在相同自动化路径下也生成整屏。系统对照使用本轮启动的 winver；记事本可执行文件在此系统缺席。所有对照进程均正常关闭。
- 单独修改本轮测试窗口的 APPWINDOW 或 DWM 1px margin 无改善，未将这些猜测性修改写入生产 runner。正常窗口元数据没有工具窗、捕获排除或 cloaked 标记。
- UIA 的 WindowClip On 和窗口底色变亮只作观察，不是成功依据；最终判据是实际生成图像尺寸匹配目标窗口。矩形模式→窗口模式明确 Off→On 后，普通 Win32 对照仍生成整屏。
- 用户已用物理鼠标确认：应用和其他普通窗口均截成整屏，问题并非应用独有。
- 修复前[只读系统诊断](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/system-capture-diagnosis.json>)：Windows build 26200.9974 / DisplayVersion 25H2；当时用户未安装 Microsoft.ScreenSketch；Client.CBS 1000.26100.385.0 与 ShellExperienceHost 10.0.26100.9818 已注册。EnableLUA=1，截图禁用及图形捕获策略未配置，诊断进程的 Job UI 限制=0。
- 用户明确选择“安装并复验”：使用现有 winget 的微软商店源、产品 ID 9MZ95KL8MR0L 安装官方截图工具；不删除应用数据、不重置其他系统组件。[安装日志](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/install-official-snipping-tool.log>)确认 Microsoft Corporation 官方包安装成功；[安装后注册诊断](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/system-capture-after-install.json>)确认 Microsoft.ScreenSketch 11.2608.41.0 / Status=0。
- 用户手动将 `ms-screenclip` 绑定到正确截图应用后重新要求测试；只读核对当前关联的 AppUserModelID 为 `Microsoft.ScreenSketch_8wekyb3d8bbwe!App`，未直接修改 UserChoice 注册表。
- [绑定后实际窗口截图报告](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/snip-modern-app-capture-20261112-2217/report.json>)通过：新剪贴板序号 582→593，生成 **1361×805** 的[完整应用窗口图片](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/snip-modern-app-capture-20261112-2217/05-captured-owned-window.png>)，不再是 2560×1440 整屏；测试应用正常退出 0。未修改生产 runner 或窗口扩展样式。
- 新版工具使用 `SnippingModeComboBox`，探针按实际 UIA 控件展开菜单并真实点击“窗口”，以 `SelectionPattern.Current.GetSelection()` 与折叠状态确认选择，再验证新图像尺寸。适配过程中的旧控件 `StopIteration` 和错误选择读取 API 均归为探针问题，未当作应用故障。
- 绑定后重新运行菜单四项指针回归，[本轮日志](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/menu-regression-after-binding.log>)确认 4 项全部通过。
- [最终联合原生验收](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/final-native-verification-after-manual-binding-2224.json>) `passed=true`：真实前台 Medium 应用完成 7 次跨行、24 帧连续移动（暗闪 0），切应用与取消新版系统截图后均仅正确目标行高亮；实际生成单窗口图片 1361×805，新剪贴板 604→615，原生窗口样式未变，应用正常退出 0。
- [绑定后普通 Win32 对照](<C:/Users/userSigma/no-white-writer/.devdata/window-input-20261112/snip-modern-native-control-20261112-2224/report.json>)同样通过，实际生成 **484×252** 的窗口图像头，新剪贴板 615→626；未保存对照图像，测试应用正常退出 0。系统窗口模式在应用与普通窗口上均已恢复。
- 对于已记住“窗口”模式的新版工具，探针直接确认已有选择；需要更改时只点击支持 SelectionItemPattern 的真实弹出项，避免把折叠显示项误作菜单项。前一轮探针选项误点的失败报告保留，不影响上述后续通过的真实图像与逐帧验收。

