import SwiftUI

struct OfficePanel: View {
    @Binding var keyboard: Bool
    @ObservedObject var model: OfficeViewModel
    let title: String
    let level: MenuLevel
    private var invalidInput: Bool { page == .dpi && !model.invalidDPI.isEmpty }
    @State private var selected75 = 0
    @State private var focusedButton: Int?
    @State private var mousePage = SettingPage.dpi
    @State private var boardPage = SettingPage.keys
    @State private var confirmRead = false
    private var page: SettingPage { keyboard ? boardPage : mousePage }
    private var changed: Bool { model.changed(page) }
    private var current: SettingImage? { model.drafts[page] }
    private var reading: Bool { model.busy != nil }
    private var problem: Bool {
        model.failed || model.requiresRead(page) || invalidInput || (!reading && current == nil)
    }

    private var connected: Bool { level.percent != nil || (level != .permission && current != nil) }
    private var description: String {
        switch page {
        case .keys:
            let prefix = current.map { "配置 \(Int($0.profile) + 1) · 主层　" } ?? ""
            return prefix + "点击键帽选择实体键，再从下方选择功能。Fn 和旋钮保留原功能。"
        case .lighting: return "选择按键背光效果，调整亮度、动态速度和颜色。"
        case .sideLight: return "周边灯带独立设置。Fn + 右 Ctrl 切换模式，Fn + 右 Alt 切换颜色。"
        case .sleep: return "分别设置 2.4 GHz 和蓝牙模式下的闲置休眠与深度休眠时间。"
        case .buttons: return "将指针移到按键上查看位置。左右主键至少保留一个左键单击。"
        case .dpi: return "选择要使用的档位，分别设置 X、Y 轴。范围 50 至 26000，步长 50。"
        }
    }

    private func previewColor(_ source: SettingPage) -> Color? {
        guard let strip = model.drafts[source], strip.bytes[0] > 0,
              Int(strip.bytes[0]) < source.lightModes.count, strip.bytes[2] > 0 else { return nil }
        if [3, 13].contains(strip.bytes[0]) || strip.bytes[3] & 15 == 8 { return .mint }
        let rgb = strip.lightRGB
        return Color(red: Double(rgb[0]) / 255, green: Double(rgb[1]) / 255, blue: Double(rgb[2]) / 255)
    }

    private func lightName(_ source: SettingPage) -> String {
        guard !model.requiresRead(source), let effect = model.base[source]?.image.bytes.first else { return "—" }
        return source.lightModes.indices.contains(Int(effect)) ? source.lightModes[Int(effect)] : "内置模式"
    }

    private var mouseDPI: String {
        guard !model.requiresRead(.dpi), let dpi = model.base[.dpi]?.image else { return "—" }
        let r = dpi.record(Int(dpi.bytes[2]))
        let x = AJ199.dpi(r, axis: 0), y = AJ199.dpi(r, axis: 1)
        return x == y ? String(x) : "\(x) × \(y)"
    }

    private var sidebar: some View {
        let stage = model.requiresRead(.dpi) ? "—" : model.base[.dpi]
            .map { "第 \(Int($0.image.bytes[2]) + 1) 档" } ?? "—"
        let status = level == .permission ? "待授权" : connected ? "已连接" : reading ? "连接中" : "接收器已连接"
        return DeviceSidebar(
            keyboard: $keyboard,
            blocked: model.writing || invalidInput,
            brand: keyboard ? "Y C 3 0 0" : "A J A Z Z",
            name: keyboard ? title : "AJ199",
            connected: connected,
            status: status,
            battery: level,
            second: keyboard ? DeviceMetric("lightbulb", "背光", lightName(.lighting)) : DeviceMetric(
                "scope",
                "当前 DPI",
                mouseDPI
            ),
            third: keyboard ? DeviceMetric("light.strip.2", "侧灯", lightName(.sideLight)) : DeviceMetric(
                "square.stack",
                "当前档位",
                stage
            )
        ) {
            if keyboard {
                KeyboardArt(is75V5: true, rim: previewColor(.sideLight),
                            backlight: page == .lighting ? previewColor(.lighting) : nil,
                            profile: nil, selected: page == .keys && current != nil ? selected75 : nil)
                    .frame(width: 188, height: 151)
                    .background(RadialGradient(
                        colors: [Color(rgb: 0x565b87).opacity(0.65), .clear],
                        center: .center,
                        startRadius: 15,
                        endRadius: 75
                    ))
            } else {
                MouseArt(selected: page == .buttons ? focusedButton : nil, aj199: true)
                    .frame(width: 174, height: 194).frame(maxWidth: .infinity)
                    .background(RadialGradient(
                        colors: [Color(rgb: 0x494f76).opacity(0.6), .clear],
                        center: .center,
                        startRadius: 35,
                        endRadius: 94
                    ))
                Text(page == .buttons ? focusedButton.map { AJ199.buttons[$0] } ?? "" : "")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.mint).frame(maxWidth: .infinity)
                    .frame(height: 25)
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 22) {
            ForEach(SettingPage.allCases.filter { $0.device == page.device }, id: \.self) { p in
                SettingsTab(
                    title: p.title,
                    selected: page == p,
                    changed: model.changed(p)
                ) {
                    if keyboard { boardPage = p } else { mousePage = p }
                }.disabled(invalidInput && p != page)
            }
            Spacer(minLength: 1)
            Button {
                if changed { confirmRead = true } else { model.reload(page) }
            } label: { Image(systemName: "arrow.clockwise") }
                .help("从设备重新读取本页").disabled(reading || level == .permission)
            Menu {
                Button(changed ? "导出本页草稿…" : "导出本页配置…") { model.export(page) }
                    .disabled(current == nil || invalidInput)
                Button("从备份载入本页…") { model.stage(page) }.disabled(changed || current == nil)
                Button("打开自动备份文件夹") {
                    if let url = try? Archive.directory() { NSWorkspace.shared.open(url) }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuIndicator(.hidden).fixedSize().help("备份与还原").disabled(reading).padding(.leading, -13)
        }.frame(height: 36)
    }

    private var content: some View {
        ZStack {
            if let draft = current, let base = model.base[page]?.image {
                let p = page
                PageControls(image: Binding(get: { model.drafts[p] ?? draft }, set: { model.edit($0) }),
                             slot: $selected75, focusedButton: $focusedButton, invalid: $model.invalidDPI,
                             base: base)
                    .disabled(reading).id(page)
            } else {
                VStack(spacing: 14) {
                    if level == .permission {
                        Image(systemName: keyboard ? "keyboard" : "computermouse").font(.system(
                            size: 38,
                            weight: .light
                        )).foregroundStyle(.secondary)
                        Text("需要输入监控权限才能读取电量和设置。")
                        Button("打开输入监控设置…", action: model.access).buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    } else if reading || model.message.isEmpty {
                        ProgressView().controlSize(.small)
                        Text(model.busy ?? "等待读取设置")
                    } else {
                        Image(systemName: keyboard ? "keyboard" : "computermouse").font(.system(
                            size: 38,
                            weight: .light
                        )).foregroundStyle(.secondary)
                        Text("请唤醒设备后重试")
                        Button("重新读取") { model.reload(page) }
                    }
                    if page == .sideLight {
                        Text("Fn + 右 Ctrl 切换模式后可重新读取。").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }.settingsCard()
    }

    private var feedback: String {
        if invalidInput { return "请输入 50 至 26000 之间的 50 的倍数。" }
        if let busy = model.busy { return busy }
        if level == .permission { return level.detail }
        if model.failed && !model.message.isEmpty { return model.message }
        if model.requiresRead(page) {
            return "设备或设置待确认。草稿已保留，可先导出再刷新本页。"
        }
        if !model.message.isEmpty { return model.message }
        let name = keyboard ? "键盘" : "鼠标"
        if changed { return "修改尚未写入" + name }
        return current == nil ? "等待读取设置" : "设置与" + name + "一致"
    }

    private var footer: some View {
        VStack(spacing: 0) {
            SettingsFeedback(message: feedback, busy: reading, issue: problem, changed: changed)
            HStack {
                Button("放弃修改") { model.revert(page) }.disabled(!changed)
                Spacer()
                Button { model.apply(page) } label: {
                    Text(page == .dpi ? "应用 DPI" : "应用" + page.title)
                        .frame(minWidth: 98)
                }.buttonStyle(.borderedProminent).disabled(!model.canApply(page))
            }.controlSize(.large).padding(.top, 7).disabled(reading)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                tabs
                Text(description).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.top, 14).padding(.bottom, 16)
                content
                Spacer(minLength: 6)
                footer
            }.settingsPane()
        }.frame(width: 796, height: 558).ignoresSafeArea().tint(.ink).disabled(model.writing)
            .alert("重新读取会放弃本页未应用的修改", isPresented: $confirmRead) {
                Button("取消", role: .cancel) {}
                Button("重新读取") { model.reload(page, replacingDraft: true) }
            }
            .onChange(of: page, initial: true) { _, new in
                focusedButton = nil
                model.show(new)
            }
            .onDisappear { model.show(nil) }
            .onChange(of: current == nil) { _, empty in if empty { focusedButton = nil } }
            .onChange(of: level.percent != nil) { _, awake in if awake { model.show(page) } }
            .task(id: current != nil && !reading ? page : nil) {
                if current != nil && !reading { await model.loadMetrics(for: page) }
            }
    }
}
