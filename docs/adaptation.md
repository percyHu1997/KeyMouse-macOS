# 在现有应用里接入新型号

[首页提示词](../README.md) · [专项提示词](ai-prompts.md) · [项目约定](../AGENTS.md) · [开发与构建](development.md)

从一个能核对的读数开始。例如，一只新鼠标能被准确识别，菜单栏显示的电量与官方工具一致，拔掉接收器后读数消失。这就可以作为第一版只读适配交付。

## 1. 找到最接近的实现

先核对厂商驱动中的型号表、配置资源、报告定义与 Mac 看到的 USB/HID 接口。记录连接方式、VID/PID、用途页与用途、报告 ID、类型、长度、固件及型号查询结果。只记录能确认的字段。

| 现成案例 | 适合参考的部分 | 源码 |
| --- | --- | --- |
| M600 Pro | 电量事件、DPI 档位、鼠标按键槽位 | [接收器](../Sources/Mouse/Receiver.swift) · [数据格式](../Sources/Mouse/Protocol.swift) |
| VXE75 | 固件限制、分包传输、键位表 | [通信](../Sources/Keyboard/KeyboardLink.swift) · [配置](../Sources/Keyboard/KeyboardProtocol.swift) |
| AJ199 | 独立 X/Y 轴 DPI、按记录更新 | [编解码](../Sources/Office/Profile.swift) · [读写事务](../Sources/Office/Session.swift) |
| 75V5 | 接收器身份确认、键帽位置、背光和侧灯分离 | [状态查询](../Sources/Shared/Office.swift) · [布局](../Sources/Office/Layout.swift) · [控件](../Sources/Office/Controls.swift) |

同一厂商的设备也可能使用不同协议。AJ199 与 75V5 都使用 VID `25A7`，前者使用 17 字节特性报告，后者使用 64 字节，还需要核对无线型号。只复用有证据相同的部分。具体差异见[设备通信](protocol.md)。

若安装包仅包含下载器，先检查能否定位对应型号，再请用户提供已安装的驱动目录。若只有照片，可先做布局。产品名和照片都不能证明指令兼容。

## 2. 接入识别与设置页

1. **匹配设备。** 把识别、状态解析和设置编解码写成可离线测试的函数。先验证接口、长度、状态与校验，再解析数据。多个接口无法区分时停止访问。按设备支持的连接方式分别验证。
2. **传递状态。** 对照 [MenuAgent.swift](../Sources/MenuBar/MenuAgent.swift)、[Power.swift](../Sources/MenuBar/Power.swift) 与 [Application.swift](../Sources/App/Application.swift) 检查菜单和窗口两端。当前 `.office` 命令固定跟随三个字节。扩展时同步处理收发、分段到达及旧命令，避免挤占已有机型的状态。
3. **切换型号。** [Devices.swift](../Sources/Shared/Devices.swift) 中的 `UtilityView` 和 `DevicePicker` 负责展示与切换。当前 `OfficeStatus` 和 `OfficeViewModel.showNew` 使用两组型号的选择逻辑。加入第三只同类设备时，按明确的设备标识选择，并验证三者都能访问。保留只连接一款设备时的自动选择。
4. **编辑与预览。** 复用 [SettingsUI.swift](../Sources/Shared/SettingsUI.swift) 的 `DeviceSidebar`、`SettingsTab`、`SettingsFeedback` 和 `LightColors`。参考 [OfficeViewModel.swift](../Sources/Office/OfficeViewModel.swift) 按页自动读取，切页保留草稿。键帽位置、当前映射和协议槽位分别建模，左右两图使用相同的位置数据。
5. **控制写入。** 参考 [OfficeSession](../Sources/Office/Session.swift) 的可替换通信函数，先用模拟接收器验证备份、有限字段修改和回读。新设备的页名、备份类型和配置号需要独立核对。现有 `SettingPage.device` 将各页绑定到特定型号，不能只添加同名页就沿用原写入路径。

## 3. 验证后交付

- **离线**　在 [Tests](../Tests) 新增正常和异常样例，从 [Check.main](../Tests/Check.swift) 调用。至少覆盖错型号、短包、断连、过期回复、混用与切换。涉及写入时再测基线变化、备份失败、未知字段保留、写入中断和回读不符。
- **构建**　按[构建与测试](development.md)执行。`build.sh` 编译 `Sources/*/*.swift`，`test.sh` 和 `scripts/review.sh` 的测试目标显式列出源码目录。新增目录时同步检查两者。新增图片还需检查资源复制和缩放。
- **实机**　先只读，核对唤醒、休眠、拔插和权限拒绝。`--check-office` 仅检查 AJ199 和 75V5。新设备需有自己的只读验证路径。用户明确同意后才可测试具体写入，并核对回读及实际效果。
- **回归**　原有四款设备保留离线覆盖。关闭窗口后确认只剩菜单栏进程，比较内存及包大小。没有实际接入的设备标明未实测。

交付时按功能分别写清证据和限制。例如“电量已实机核对，DPI 已实机读取、仅模拟写入，侧键协议未知，未开放编辑”。同时给出 App 路径和下一步验证方法。
