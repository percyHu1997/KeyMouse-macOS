import SwiftUI

struct PageControls: View {
    @Binding var image: SettingImage
    @Binding var slot: Int
    @Binding var focusedButton: Int?
    @Binding var invalid: [Int: String]
    let base: SettingImage
    @State private var lastLight: SettingImage?
    private var separator: some View { Divider().padding(.leading, 18) }
    var body: some View {
        switch image.page {
        case .dpi: dpi
        case .buttons: buttons
        case .keys: keys
        case .lighting, .sideLight: lighting
        case .sleep: sleepTimes
        }
    }

    private var dpi: some View {
        let count = Int(image.bytes[0])
        return VStack(spacing: 0) {
            ForEach(0 ..< count, id: \.self) { i in
                dpiRow(i).frame(height: min(57, 342 / CGFloat(count)))
                    .background(image.bytes[2] == i ? Color.ink.opacity(0.065) : .clear)
                if i + 1 < count { separator }
            }
            if count < 6 { Spacer(minLength: 0) }
        }
    }

    private func dpiRow(_ i: Int) -> some View {
        let current = image.bytes[2] == i
        let r = image.record(i)
        let x = AJ199.dpi(r, axis: 0), y = AJ199.dpi(r, axis: 1)
        return HStack(spacing: 12) {
            Button {
                image.bytes.replaceSubrange(2 ... 3, with: AJ199.seal([UInt8(i)]))
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: current ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(current ? Color.ink : Color.secondary.opacity(0.65))
                    Text("第 \(i + 1) 档").fontWeight(current ? .semibold : .regular)
                    if current {
                        Text(base.bytes[2] == i ? "当前" : "已选")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.ink)
                            .padding(.horizontal, 7).padding(.vertical, 2).background(
                                Color.ink.opacity(0.10),
                                in: Capsule()
                            )
                    }
                    if r != base.record(i) { Circle().fill(Color.ink).frame(width: 6, height: 6) }
                    Spacer(minLength: 1)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("切换到第 \(i + 1) 档")
            axis(i, 0, x)
            axis(i, 1, y)
        }.padding(.horizontal, 16)
    }

    private func axis(_ row: Int, _ axis: Int, _ n: Int) -> some View {
        let id = 2 * row + axis
        let label = axis == 0 ? "X" : "Y"
        func update(_ input: String) {
            let other = AJ199.dpi(image.record(row), axis: 1 - axis)
            guard let value = Int(input), (50 ... 26000).contains(value),
                  let data = try? AJ199.encode(axis == 0 ? value : other, axis == 1 ? value : other)
            else {
                invalid[id] = input
                return
            }
            invalid[id] = nil
            image.replace(row, data)
        }
        return HStack(spacing: 5) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            TextField("DPI", text: Binding(get: { invalid[id] ?? String(n) }, set: update))
                .monospacedDigit().multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder)
                .frame(width: 72).foregroundStyle(invalid[id] != nil ? Color.red : Color.primary)
                .accessibilityLabel("第 \(row + 1) 档 \(label) 轴 DPI")
            Stepper(
                label + " 轴 DPI",
                value: Binding(get: { n }, set: { update(String($0)) }),
                in: 50 ... 26000,
                step: 50
            ).labelsHidden()
        }
    }

    private var buttons: some View {
        VStack(spacing: 0) {
            ForEach(AJ199.buttons.indices, id: \.self) { i in
                buttonRow(i)
                if i < 5 { separator }
            }
        }
    }

    private func buttonRow(_ i: Int) -> some View {
        let current = image.record(i)
        let hover = focusedButton == i
        return HStack(spacing: 12) {
            Text(String(i + 1)).font(.system(size: 12, weight: .semibold, design: .rounded))
                .frame(width: 23, height: 23).background(
                    hover ? Color.ink : Color.secondary.opacity(0.12),
                    in: Circle()
                )
                .foregroundStyle(hover ? .white : Color.primary)
            Text(AJ199.buttons[i]).fontWeight(.medium)
            if current != base.record(i) { Circle().fill(Color.ink).frame(width: 6, height: 6) }
            Spacer()
            Menu {
                ForEach(AJ199.functions.indices, id: \.self) { n in
                    let entry = AJ199.functions[n]
                    Button { image.replace(i, AJ199.seal(entry.1)) } label: {
                        if AJ199.seal(entry.1) == current { Label(entry.0, systemImage: "checkmark") }
                        else { Text(entry.0) }
                    }
                }
                if current != base.record(i) {
                    Divider()
                    Button("还原为设备上的功能") { image.replace(i, base.record(i)) }
                }
            } label: {
                HStack {
                    Text(AJ199.functions.first(where: { AJ199.seal($0.1) == current })?.0 ?? "原有功能")
                    Spacer()
                }
            }.menuStyle(.borderedButton).frame(width: 235, alignment: .trailing).controlSize(.large)
        }.padding(.horizontal, 16).frame(height: 57).contentShape(Rectangle())
            .background(hover ? Color.ink.opacity(0.06) : .clear)
            .onHover { inside in
                if inside { focusedButton = i } else if focusedButton == i { focusedButton = nil }
            }
    }

    private var keys: some View {
        let pending = Set(Board75.positions.filter { image.record($0) != base.record($0) })
        let value = image.record(slot)
        let original: Bytes = [0, 0, Board75.columns[slot], 0]
        return VStack(spacing: 0) {
            KeyGrid75(image: image, selection: $slot, pending: pending).frame(width: 476).padding(.vertical, 14)
            Divider()
            HStack(spacing: 10) {
                Image(systemName: "keyboard").foregroundStyle(Color.ink)
                Text(Layout75.legend(slot)).font(.system(size: 15, weight: .semibold, design: .rounded))
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                Text(Board75.functions.first(where: { $0.1 == value })?.0 ?? "原有功能").lineLimit(1)
                    .fontWeight(.medium)
                Spacer()
                Menu {
                    ForEach(0 ..< 6, id: \.self) { part in
                        Menu(["字母", "数字与符号", "功能与导航", "修饰键", "媒体", "Mac 快捷键"][part]) {
                            ForEach(
                                Board75.functions.indices.filter { category(Board75.functions[$0].1) == part },
                                id: \.self
                            ) { n in
                                Button(Board75.functions[n].0) { image.replace(slot, Board75.functions[n].1) }
                            }
                        }
                    }
                } label: { Text("更改映射") }.menuStyle(.borderedButton).controlSize(.large).fixedSize()
            }.frame(height: 64).padding(.horizontal, 18)
            Divider()
            HStack(spacing: 7) {
                if pending.isEmpty {
                    Image(systemName: "checkmark.circle")
                    Text("键位与设备一致")
                } else {
                    Circle().fill(Color.orange).frame(width: 6, height: 6)
                    Text("\(pending.count) 个键位待应用")
                }
                Spacer()
                Button("恢复默认（\(Board75.name(Board75.columns[slot]))）") {
                    image.replace(slot, original)
                }.disabled(value == original)
            }.padding(.horizontal, 18).frame(height: 59).foregroundStyle(.secondary).font(.callout)
        }
    }

    private func category(_ data: Bytes) -> Int {
        if data[0] == 3 { return 4 }
        if data[1] == 227 { return 5 }
        switch data[2] {
        case 4 ... 29: return 0
        case 30 ... 56: return 1
        case 224 ... 231: return 3
        default: return 2
        }
    }

    private var rgb: Binding<Color> {
        Binding(get: {
            let b = image.lightRGB
            return Color(.sRGB, red: Double(b[0]) / 255, green: Double(b[1]) / 255, blue: Double(b[2]) / 255)
        }, set: { color in
            guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
            let values = [c.redComponent, c.greenComponent, c.blueComponent]
                .map { UInt8(clamping: Int(($0 * 255).rounded())) }
            image.bytes.replaceSubrange(4 ... 6, with: values == [255, 255, 255] ? [250, 250, 250] : values)
            image.bytes[3] = image.bytes[3] & 240 | 7
        })
    }

    private func scale(_ index: Int, _ label: String) -> some View {
        let raw = min(4, Int(image.bytes[index]))
        let n = index == 1 ? 4 - raw : raw
        return HStack(spacing: 12) {
            Slider(value: Binding(get: { Double(n) }, set: { value in
                image.bytes[index] = UInt8((index == 1 ? 4 - value : value).rounded())
            }), in: 0 ... 4, step: 1).frame(width: 208).accessibilityLabel(label)
            Text("\(n) / 4").monospacedDigit().foregroundStyle(.secondary).frame(width: 43, alignment: .trailing)
        }
    }

    private var multi: Binding<Bool> {
        Binding(get: { image.bytes[3] & 15 == 8 }, set: { on in
            let color = image.lightRGB
            image.bytes.replaceSubrange(4 ... 6, with: color == [0, 0, 0] ? [250, 250, 250] : color)
            image.bytes[3] = (image.bytes[3] & 240) | (on ? 8 : 7)
        })
    }

    private var enabled: Binding<Bool> {
        Binding(get: { image.bytes[0] != 0 }, set: { on in
            if on {
                if let lastLight, lastLight.page == image.page { image = lastLight }
                else { image.setEffect(1) }
            } else {
                lastLight = image
                if base.bytes[0] == 0 { image = base }
                else { image.setEffect(0) }
            }
        })
    }

    private var lighting: some View {
        let effect = image.bytes[0]
        let modes = image.page.lightModes
        let known = modes.indices.contains(Int(effect))
        let active = known && effect > 0
        let label = known ? modes[Int(effect)] : "内置模式 · \(effect)"
        return VStack(spacing: 0) {
            settingsLine(image.page.title, image.page == .sideLight ? "light.strip.2" : "lightbulb") {
                Text(effect > 0 ? "已开启" : "已关闭").foregroundStyle(.secondary)
                Toggle("启用" + image.page.title, isOn: enabled).labelsHidden().toggleStyle(.switch)
                    .controlSize(.small).disabled(!known)
            }
            separator
            settingsLine("灯光效果", "sparkles") {
                Menu {
                    ForEach(modes.indices, id: \.self) { i in
                        Button {
                            guard i != effect else { return }
                            image.setEffect(UInt8(i))
                            lastLight = nil
                        } label: {
                            if i == effect { Label(modes[i], systemImage: "checkmark") } else { Text(modes[i]) }
                        }
                    }
                } label: { Text(label) }.menuStyle(.borderedButton).controlSize(.large).fixedSize()
            }
            separator
            if !known {
                Text("当前为键盘内置模式。切换为软件支持的效果后，原模式无法通过软件恢复。")
                    .foregroundStyle(.secondary).padding(18)
                Spacer()
            } else {
                settingsLine("亮度", "sun.max") { scale(2, "亮度") }.disabled(!active)
                separator
                settingsLine("动态速度", "speedometer") { scale(1, "动态速度") }
                    .disabled(!active || effect == 1 || effect == 13)
                separator
                settingsLine("颜色", "paintpalette") {
                    let hex = image.lightRGB.map { String(format: "%02X", $0) }.joined()
                    LightColors(color: rgb, multi: multi, hex: "#" + hex, white: 0xfafafa)
                }.disabled(!active || effect == 3 || effect == 13)
                separator
                direction(effect)
            }
        }
    }

    private func direction(_ effect: UInt8) -> some View {
        let labels = effect == 13 ? (1 ... 5).map { "图案 \($0)" } : Board75.directions(effect)
        return settingsLine(
            effect == 13 ? "已有图案" : "方向",
            effect == 13 ? "square.grid.2x2" : "arrow.left.arrow.right"
        ) {
            if labels.isEmpty { Text("—").foregroundStyle(.secondary) }
            else {
                Picker("选择方向或图案", selection: Binding(get: { image.bytes[3] >> 4 }, set: {
                    image.bytes[3] = ($0 << 4) | (image.bytes[3] & 15)
                })) {
                    ForEach(labels.indices, id: \.self) { i in Text(labels[i]).tag(UInt8(i)) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 300)
            }
        }.disabled(labels.isEmpty)
    }

    private var sleepTimes: some View {
        VStack(spacing: 0) {
            ForEach([2, 0], id: \.self) { start in
                if start == 0 { Divider() }
                settingsLine(
                    start == 2 ? "2.4 GHz" : "蓝牙",
                    start == 2 ? "antenna.radiowaves.left.and.right" : "wave.3.right"
                ) {
                    Text(start == 2 ? "无线接收器" : "蓝牙连接").foregroundStyle(.secondary)
                }.background(Color.secondary.opacity(0.04))
                ForEach([start, start + 4], id: \.self) { i in
                    separator
                    settingsLine(i < 4 ? "闲置休眠" : "深度休眠", i < 4 ? "moon" : "moon.zzz") {
                        sleepMenu(i)
                    }
                }
            }
        }
    }

    private func sleepMenu(_ i: Int) -> some View {
        let n = Board75.seconds(image.bytes, i)
        let range = (i < 4 ? 1 : 10) ... 60
        return Menu {
            ForEach(range, id: \.self) { minute in
                Button("\(minute) 分钟") {
                    image.bytes[i] = UInt8(minute * 60 & 255)
                    image.bytes[i + 1] = UInt8(minute * 60 >> 8)
                }
            }
        } label: { Text(n % 60 == 0 ? "\(n / 60) 分钟" : "\(n) 秒") }
            .menuStyle(.borderedButton).controlSize(.large).fixedSize()
    }
}
