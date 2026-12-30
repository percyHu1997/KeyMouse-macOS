<p align="center"><img src="docs/images/icon.png" width="76" alt="KeyMouse"></p>
<h1 align="center">KeyMouse · 键鼠设置</h1>

**键鼠只有 Windows 驱动？让 AI 在 KeyMouse 这款原生 Mac 应用里加上你的型号。**

## 三步适配你的键鼠

1. 在 Mac 上用 Codex、Claude Code 或 Cursor 等 AI 编程工具打开项目文件夹。没有源码就打开空文件夹。
2. 把官方 **Windows 驱动**（`.exe` 或 `.zip`）拖进对话或提供本地路径。设备正面照可选。
3. **复制下面整段发给 AI**。无需填写参数，实机验证时再按提示接入并唤醒设备。

```text
请根据我提供的 Windows 驱动，在现有 KeyMouse 中适配我的键盘或鼠标。
优先使用当前项目。若没有源码，请克隆并进入以下仓库。
https://github.com/percyHu1997/KeyMouse-macOS

先读 AGENTS.md 和 docs/adaptation.md，直接在原项目上开发。
复用菜单栏、设备切换、设置界面和备份，保留原有型号和轻量模式，不另建 App。
先只读确认型号、电量和配置，再按协议适配 DPI、按键、灯光或休眠。
保留配置保存、备份和回读校验，不开发固件升级功能。
不确定的功能保持禁用。未经我明确确认，不向实机写入设置。

请完成离线测试和本地编译，给出 App 路径、实测结果、仅模拟或未支持的功能。
需要我配合时告诉我具体操作。不要上传驱动或自动推送代码。
```

如果安装包只是下载器，AI 可能需要完整驱动目录。编译需安装 Xcode 或命令行工具。

[只做电量、补功能或排查失败 →](docs/ai-prompts.md)

## 已适配的四款设备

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

**正好在用上面的型号？** [下载 Mac 通用版](https://github.com/percyHu1997/KeyMouse-macOS/releases/latest) · [安装与使用](docs/guide.md) · [核对接收器](docs/protocol.md)

macOS 14 及以上 · Intel 和 Apple Silicon · 2.4 GHz USB 接收器

AJ199 和 75V5 已实机读取配置，保存与回读仅经模拟测试。VXE75 保存配置需要键盘固件版本为 0108。安装包采用本地签名，未经 Apple 公证。

适配成功后，欢迎[贡献新型号](CONTRIBUTING.md)，让下一位使用同款设备的人可以直接下载。

[适配指南](docs/adaptation.md) · [构建与测试](docs/development.md) · [验证记录](docs/verification.md) · [版本记录](CHANGELOG.md)
