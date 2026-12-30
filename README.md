<p align="center">
  <img src="docs/images/icon.png" width="112" alt="键盘上叠放一只白色鼠标">
</p>

<h1 align="center">键鼠设置 · KeyMouse</h1>

<p align="center">一个 Mac 应用管理两套键鼠。插入接收器后自动识别型号，关窗后在菜单栏查看电量。</p>

<p align="center">
  <a href="https://github.com/percyHu1997/KeyMouse-macOS/releases/download/v2.4.6/KeyMouse-macOS-2.4.6-universal.zip"><strong>下载 2.4.6 通用版</strong></a>　·　
  <a href="https://github.com/percyHu1997/KeyMouse-macOS/releases/latest">最新发布与校验文件</a>　·　
  <a href="docs/guide.md">使用指南</a>　·　
  <a href="CHANGELOG.md">版本记录</a>
</p>

<p align="center">macOS 14 及以上　·　Intel 和 Apple Silicon　·　2.4 GHz USB 接收器</p>

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/aj199.png" alt="AJ199 的第二档为 1600 DPI，X 和 Y 轴可分别编辑"><br><strong>AJAZZ AJ199</strong> · 分轴 DPI</td>
    <td width="50%" align="center"><img src="docs/images/75v5.png" alt="在 75V5 键位图上选择 Enter，左侧键盘同步高亮"><br><strong>75V5</strong> · 键位联动高亮</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/mouse.png" alt="M600 Pro 的 DPI 档位设置"><br><strong>DELUX M600 Pro</strong> · DPI 档位</td>
    <td align="center"><img src="docs/images/keyboard.png" alt="VXE75 的主层键位和当前功能"><br><strong>VGN VXE75</strong> · 主层改键</td>
  </tr>
</table>

## 支持的设备

鼠标和键盘可自由搭配，也可单独使用。应用每 4 秒检查接收器，每种型号限接一个。两只鼠标或两把键盘同时连接时，设置窗口默认显示 M600 Pro 或 VXE75，点左上角的循环箭头切换同类设备。菜单栏优先显示 AJ199 和 75V5，展开菜单可查看全部已连接设备。

| 设备 | 可以查看 | 可以调整 |
| --- | --- | --- |
| DELUX M600 Pro | 电量、当前 DPI、回报率 | 最多 8 个 DPI 档位、6 个按键、Mac 快捷键和媒体控制 |
| VGN VXE75 | 电量、固件版本、当前灯效与键位 | 主层键位、组合键、18 种背光效果、亮度、速度、颜色和休眠时间 |
| AJAZZ AJ199 无光双模 PAW3395 | 电量、当前档位、现有按键 | 档位切换、分轴 DPI、六键的鼠标动作、DPI 动作及媒体控制 |
| 75V5 | 电量、当前主层、背光、侧灯及定时 | 主层单键、预设快捷键、媒体键、按键背光、周边侧灯和休眠时间 |

**AJ199 和 75V5 的配置写入仍属实验性功能。** 两款设备均已实机读取过电量与配置，写入和回读比对仅通过模拟测试。75V5 侧灯偶尔读取失败，处理方法见[使用指南](docs/guide.md)。请先导出配置，确认型号和修改项后再应用。

VXE75 写入仅适配 **0108** 固件。其他版本在数据格式兼容时只读。当前不支持蓝牙、有线直连、VXE75 V2、Fn 层编辑、宏录制或固件升级。相近的型号名不保证硬件兼容，请先[核对接收器](docs/protocol.md)。

## 2.4.6 新增功能

- **AJ199** 可切换档位、分别调整 X 和 Y 轴 DPI、设置六个按键。将指针停在映射行上，左侧鼠标图会标出按键位置。
- **75V5** 可按实际键帽位置改键，分别设置按键背光、周边侧灯和休眠时间。两组灯光可以独立预览和应用。
- **自动读取** 首次进入这两款设备的配置页时，应用会读取当前设置。切换页面会保留草稿。若用硬件快捷键切换了灯效，可点右上角刷新。

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/75v5-backlight.png" alt="75V5 绿色波浪背光，支持亮度、速度、颜色与方向设置"><br>按键背光 · 波浪</td>
    <td width="50%" align="center"><img src="docs/images/75v5-side.png" alt="75V5 青色周边灯带，侧灯独立设置"><br>周边侧灯 · 常亮</td>
  </tr>
</table>

## 开始使用

1. 从 [Releases](https://github.com/percyHu1997/KeyMouse-macOS/releases/latest) 下载文件名以 `universal.zip` 结尾的应用包。解压后将 **键鼠设置.app** 拖到“应用程序”并打开。升级前请先从菜单栏完全退出旧版。
2. 插入接收器，将设备切至 2.4 GHz 模式。移动鼠标或轻按键盘 Shift 唤醒设备。可以只连接其中一台。
3. 如 macOS 拒绝访问接收器，请按提示打开“输入监控”。升级后可能需要重新授权。把浮窗中的应用拖入列表，开启对应开关并按提示重启应用。具体步骤见[权限与排错](docs/guide.md)。
4. 左上角切换设备。编辑只会改变草稿。点“应用”并确认后才会写入设备。写入前自动备份，完成后回读核对。

> 发布包采用本地临时签名，未经 Apple 公证。可下载同一版本的 `SHA256SUMS.txt` 核对压缩包。若系统阻止打开或希望自行核对代码，请使用[本地构建](docs/development.md)。

## 关窗后查看电量

<p><img src="docs/images/menu-bar.png" width="212" alt="浅色和深色菜单栏示例，上行鼠标 100%，下行键盘 93%"></p>

**上行是鼠标，下行是键盘。** 两行共用一个 25 点宽的菜单栏位置，数字省略百分号。悬停可看完整读数，点击可立即刷新或重开窗口。

- **红色关闭按钮或 ⌘W** 会结束设置窗口进程，只保留菜单栏。最小化和隐藏仍保留编辑窗口。
- **登录时启动** 默认关闭。在任一设备页左下角或菜单栏电量菜单中开启后，登录 Mac 时只显示电量。手动打开应用仍会显示设置窗口。
- **⌘Q** 或电量菜单中的“退出键鼠设置”会完全退出。
- **横线** 表示暂时没有可靠读数。鼠标充电时用闪电代替未知百分比。键盘电量约每分钟刷新一次。

## 项目文档

应用使用 SwiftUI、AppKit 和 IOKit 构建，完全离线，无需账号、Windows 运行环境、内核扩展或额外的后台服务。项目由社区独立开发，与设备厂商没有隶属关系。

| 文档 | 内容 |
| --- | --- |
| [使用指南](docs/guide.md) | 权限、改键、DPI、灯光、备份恢复和常见问题 |
| [构建与测试](docs/development.md) | 目录、运行机制、离线测试和通用安装包 |
| [设备通信](docs/protocol.md) | 型号匹配、读写边界和回读校验 |
| [验证记录](docs/verification.md) | 实测范围、内存测量方法和已知限制 |

界面截图使用演示配置。个人配置备份只保存在本机，请勿在公开 Issue 中附带原始备份、按键记录或设备序列号。
