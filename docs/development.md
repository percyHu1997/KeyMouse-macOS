# 构建与测试

[返回首页](../README.md) · [使用指南](guide.md) · [实测结果](verification.md)

新增设备请先看[适配指南](adaptation.md)和[项目约定](../AGENTS.md)。只需要复制提示词可直接回到[首页](../README.md)。

## 本地构建

在 Mac 上安装包含 Swift 编译器和 macOS SDK 的 Xcode 或 Command Line Tools。2.4.6 使用 Apple Swift 5.9.2 验证，最低部署系统为 macOS 14。无需额外安装 Swift 包、Homebrew 依赖或厂商驱动。

```sh
git clone https://github.com/percyHu1997/KeyMouse-macOS.git
cd KeyMouse-macOS
./test.sh
./build.sh
open "build/键鼠设置.app"
```

`./test.sh` 编译并运行离线断言，不连接设备、不更改登录项。它检查鼠标报文、DPI 边界、按键编码、键盘映射差异、不可编辑字段、电量图标和登录启动事件。测试数据包含模拟配置与组包样例。

`./build.sh` 生成应用图标，将鼠标图按显示尺寸缩小，分别优化编译两种架构，再用 `lipo` 合并。脚本使用本地临时签名并检查签名。可传入一个输出目录。正式使用前，先完全退出另一份同名应用，将选定的副本放入“应用程序”。系统可能要求重新授予[输入监控权限](guide.md)。

## 代码检查与共用组件

执行 `./scripts/review.sh` 可分别对应用和测试目标进行严格并发检查，将警告视为错误。该检查不会启动设置窗口。若已安装 SwiftFormat，脚本还会按仓库根目录的 `.swiftformat` 检查新增设备和共用界面模块及其对应测试。格式规则使用 SwiftFormat 0.64.8 验证。构建与运行应用无需安装格式化工具。

- 在主线程更新菜单、窗口和编辑模型。设备队列仅交换不可变的配置快照，读写过程中避免占用主线程。
- 侧栏、标签、设置行、颜色选择器和反馈提示使用 [SettingsUI.swift](../Sources/Shared/SettingsUI.swift) 的公共组件。设备专有字段留在各自的编辑页，按键坐标和显示共用同一份布局数据。
- AJ199 和 75V5 的页面切换、草稿校验、刷新与写入由 [OfficeViewModel.swift](../Sources/Office/OfficeViewModel.swift) 协调。新增读写路径时，同时覆盖取消、断连、回读失败以及跨设备草稿隔离。
- 使用 `./test.sh` 运行离线测试，使用 `git diff --check` 检查空白字符。提交前检查未跟踪文件，确保补丁包含新的源码和应用资源。

## AJ199 和 75V5 只读检查

`--check-office` 只覆盖 AJ199 和 75V5。唤醒这两台设备并授予当前构建输入监控权限。在仓库目录执行下列命令。该模式只输出型号、页名、通过校验的字节数或错误原因，不打印映射内容。请先退出其他版本。

```sh
open -n -W -g --stdout "$PWD/build/check.log" "$PWD/build/键鼠设置.app" --args --check-office
cat build/check.log
```

## 运行方式

| 位置 | 职责 |
| --- | --- |
| [Sources/App](../Sources/App) | 选择启动模式、创建窗口、引导授权、管理登录项 |
| [Sources/MenuBar](../Sources/MenuBar) | 管理状态栏图标、查询电量、按需创建编辑进程 |
| [Sources/Shared](../Sources/Shared) | 设备切换、共用侧栏、标签、灯效控件、设置面板和自启开关 |
| [Sources/Mouse](../Sources/Mouse) | M600 Pro 接收器通信、配置校验与编辑 |
| [Sources/Keyboard](../Sources/Keyboard) | VXE75 分包通信、板载配置与键盘布局 |
| [Sources/Office](../Sources/Office) | AJ199 / 75V5 编解码、配置事务、共用草稿与编辑控件 |
| [Assets](../Assets) | 应用元数据、图标绘制代码和鼠标插图 |
| [Tests](../Tests) | 通过内存数据验证编解码、输入校验、菜单栏布局与启动判断 |

**手动启动**时，主进程创建菜单栏图标，再以 `--settings-window` 启动同一可执行文件。窗口进程按需加载 SwiftUI，两进程通过匿名管道传递窗口指令与电量状态。AJ199 和 75V5 由菜单查询电量，窗口按需读取设置，两进程通过文件锁互斥访问。窗口打开时由窗口的串行队列处理键盘访问，避免与后台查询交错。

**关窗后**，窗口进程退出并释放界面资源。菜单栏进程监听鼠标状态，定时短暂打开键盘厂商接口，查询电量后关闭。它不会读取完整配置或写入设备。

**登录自启**使用 [SMAppService.mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp)。两个入口都从系统读取状态，只有手动操作开关才发起注册或注销。程序在启动阶段检查 [Apple 事件携带的启动原因](https://stackoverflow.com/questions/74699425/smappservice-register-how-to-detect-launch-at-startup-login-vs-regular-launc/74733681)，识别到登录启动时跳过创建编辑进程。无需额外安装常驻助手。

### 验证轻量模式

先完全退出应用，然后用下面的命令直接运行菜单栏分支。该参数只对本次启动生效，适合在保留原登录项设置的情况下验证进程行为。

```sh
open -g -a "$PWD/build/键鼠设置.app" --args --menu-only
./scripts/monitor.sh 5 15
```

两个参数分别表示采样次数和间隔秒数。输出中的 `menu` 是菜单栏进程，`editor` 是窗口进程。脚本从 `ps` 读取 CPU 和 RSS，从 `vmmap` 读取物理内存占用。若系统不允许检查进程，物理内存列会留空。采样脚本独立运行，不随应用安装。

## 制作通用发布包

```sh
./scripts/package.sh
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
```

版本取自 [Info.plist](../Assets/Info.plist)。脚本先测试，再在临时目录构建、压缩、解压，并验证签名和两种架构。`dist/` 中的通用 ZIP 与 `SHA256SUMS.txt` 是发布附件。校验值用于核对文件完整性，发布包未经 Apple 公证。

提交变更前，请检查暂存区，排除设备备份、原厂软件、个人目录和调试日志。修改写入逻辑时，请先为未编辑字段和异常回复补充离线测试。
