import SwiftUI

struct UtilityView: View {
    @ObservedObject var mouse: Controller
    @ObservedObject var board: BoardModel
    @ObservedObject var office: OfficeViewModel
    @AppStorage("showVXE75") private var keyboard = false
    var body: some View {
        SwiftUI.Group {
            let code = keyboard ? office.status.board : office.status.mouse
            if code != OfficeStatus.absent && office.showNew(keyboard) && !mouse.writing && !board.writing {
                OfficePanel(keyboard: $keyboard, model: office,
                            title: keyboard ? office.status.boardName : OfficeDevice.aj199.title,
                            level: office.status.level(code))
            } else if keyboard { BoardView(model: board, keyboard: $keyboard) }
            else { MainView(keyboard: $keyboard, model: mouse) }
        }.environmentObject(office).frame(width: 796, height: 558).ignoresSafeArea()
    }
}

struct DevicePicker: View {
    @EnvironmentObject var office: OfficeViewModel
    @Binding var keyboard: Bool
    var body: some View {
        HStack(spacing: 2) {
            choice(false, "鼠标", "computermouse")
            choice(true, "键盘", "keyboard")
            if office.status.both(keyboard) {
                Button {
                    office.switchDevice(keyboard: keyboard)
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath").frame(width: 23, height: 27)
                }.buttonStyle(.plain).help(keyboard ? "切换 VXE75 / 75V5" : "切换 M600 Pro / AJ199")
            }
        }.padding(3).background(Color.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 10))
    }

    private func choice(_ selected: Bool, _ title: String, _ symbol: String) -> some View {
        Button { keyboard = selected } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(title)
            }.font(.system(size: 12, weight: .semibold))
                .foregroundStyle(keyboard == selected ? .white : .white.opacity(0.66))
                .frame(maxWidth: .infinity).frame(height: 27)
                .background(.white.opacity(keyboard == selected ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(keyboard == selected ? .isSelected : [])
    }
}

enum BoardGeometry {
    static func width(_ i: Int) -> CGFloat {
        switch i {
        case 28: return 2
        case 30, 43: return 1.5
        case 45: return 1.75
        case 58, 60: return 2.25
        case 72: return 1.75
        case 75, 76, 77, 84, 85: return 1.25
        case 81: return 6.25
        default: return 1
        }
    }

    static func gap(_ i: Int) -> CGFloat {
        if [1, 5, 9, 14, 87].contains(i) { return 0.5 }
        return 0
    }

    static func rect(_ i: Int, unit: CGFloat, step: CGFloat, inset: CGFloat) -> CGRect {
        let row = i / 15
        let prior = VKey.rows[row].prefix { $0 != i }
        let start = prior.reduce(CGFloat(0)) { $0 + width($1) + gap($1) } + gap(i)
        return CGRect(x: start * unit + inset, y: CGFloat(row) * step + inset + (row == 0 ? 0 : 0.17 * step),
                      width: width(i) * unit - 2 * inset, height: step - 2 * inset)
    }
}

struct KeyboardArt: View {
    var is75V5 = false
    var rim: Color? = nil
    var backlight: Color? = nil
    let profile: VProfile?
    let selected: Int?
    var body: some View {
        Canvas { context, size in
            let caseRect = CGRect(origin: .zero, size: size)
            func fill(_ rect: CGRect, _ radius: CGFloat, _ from: Color, _ to: Color) {
                let shape = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(shape, with: .linearGradient(Gradient(colors: [from, to]),
                                                          startPoint: CGPoint(x: 0, y: rect.minY),
                                                          endPoint: CGPoint(
                                                              x: 0,
                                                              y: rect.maxY
                                                          )))
            }
            if is75V5 {
                fill(caseRect.offsetBy(dx: 0, dy: 3), 5, Color(rgb: 0xbcb6b1), Color(rgb: 0x817b7a))
                fill(caseRect, 5, Color(rgb: 0xfffcf2), Color(rgb: 0xd5cfc2))
                if let rim {
                    let edge = Path(roundedRect: caseRect.insetBy(dx: 0.9, dy: 0.9), cornerRadius: 4.1)
                    context.drawLayer { light in
                        light.addFilter(.shadow(color: rim.opacity(0.8), radius: 4))
                        light.stroke(edge, with: .color(rim), lineWidth: 1.8)
                    }
                }
                let area = caseRect.insetBy(dx: 4, dy: 4)
                let keyUnit = area.width / Layout75.width, h = area.height / Layout75.height
                for key in Layout75.keys {
                    let r = key.rect(in: area.size).offsetBy(dx: area.minX, dy: area.minY)
                    if key.id == Layout75.dial {
                        let u = min(r.width, r.height)
                        let dial = CGRect(x: r.midX - u / 2, y: r.midY - (u + 1) / 2, width: u, height: u)
                        fill(dial.offsetBy(dx: 0, dy: 1), u / 2, Color(rgb: 0x937c55), Color(rgb: 0x8a7765))
                        fill(dial, u / 2, Color.white, Color(rgb: 0xc6ac85))
                        fill(dial.insetBy(dx: 1, dy: 1), u / 2, Color(rgb: 0xffefdc), Color(rgb: 0xdac5a6))
                        continue
                    }
                    let dark = key.id == 0 || key.id == 81 || key.id == 41
                    let active = key.id == selected
                    fill(r, 1.1, Color(rgb: 0x595860), Color(rgb: 0x43434a))
                    let cap = r.insetBy(dx: 0.48, dy: 0.48)
                    let top = cap.insetBy(dx: 0.68, dy: 1.08).offsetBy(dx: 0, dy: -0.68)
                    if active {
                        fill(cap, 1.3, .mint, Color(rgb: 0x128673))
                        fill(top, 1.1, Color(rgb: 0x96ffda), .mint)
                    } else {
                        fill(cap, 1.3, dark ? Color(rgb: 0x54545c) : Color(rgb: 0xe7e4de),
                             dark ? Color(rgb: 0x23222a) : Color(rgb: 0xaaa9a5))
                        fill(
                            top,
                            1.1,
                            dark ? Color(rgb: 0x494951) : .white,
                            dark ? Color(rgb: 0x34353f) : Color(rgb: 0xf0ede6)
                        )
                        if let backlight {
                            fill(cap, 1.3, backlight.opacity(0.24), backlight.opacity(0.54))
                        }
                    }
                    if key.id != 41 {
                        let ink = dark && !active ? Color.white : Color(rgb: 0x3e3b40)
                        fill(
                            CGRect(
                                x: top.minX + 1.45,
                                y: top.minY + 1.6,
                                width: min(top.width / 3, 3.2),
                                height: 1.22
                            ),
                            0.36,
                            ink.opacity(0.82),
                            ink.opacity(0.55)
                        )
                    }
                }
                for i in 0 ..< 4 {
                    let c: Color = i == 2 ? .mint : Color(rgb: 0x525059)
                    fill(
                        CGRect(x: 4 + 15.14 * keyUnit, y: 4 + (1.75 + CGFloat(i) * 0.7) * h, width: 1.6,
                               height: 1.6),
                        0.8,
                        c,
                        c
                    )
                }
                return
            }
            fill(caseRect.offsetBy(dx: 0, dy: 3), 6, Color(rgb: 0x8b92b2), Color(rgb: 0x565e79))
            fill(caseRect, 6, Color(rgb: 0xd5daed), Color(rgb: 0x949bb5))
            fill(caseRect.insetBy(dx: 3.5, dy: 3.5), 3, Color(rgb: 0x38394e), Color(rgb: 0x44475c))
            let u = (size.width - 8) / 16, h = (size.height - 8) / 6.17
            for i in VKey.positions {
                let r = BoardGeometry.rect(i, unit: u, step: h, inset: 0.65).offsetBy(dx: 4, dy: 4)
                let special = [0, 14, 73, 87, 88, 89].contains(i)
                let border = [28, 30, 43, 45, 58, 60, 72, 75, 76, 77, 84, 85].contains(i)
                let base: Color = special ? Color(rgb: 0x858de6) : border ? Color(rgb: 0xc4cbe1) :
                    Color(rgb: 0xf8f9ff)
                var color = base
                if let p = profile, p.effect != 0 && p.hasColor {
                    let tint = p.settings[5] == 1 ? Color(
                        hue: r.midX / size.width,
                        saturation: 0.75,
                        brightness: 1
                    ) :
                        Color(
                            red: Double(p.settings[6]) / 255,
                            green: Double(p.settings[7]) / 255,
                            blue: Double(p.settings[8]) / 255
                        )
                    if i == 0 || i == 81 || special { color = tint }
                }
                if selected == i { color = .mint }
                fill(r, 1.6, color, Color(rgb: 0x747e9d))
                let cap = r.insetBy(dx: 0.6, dy: 1).offsetBy(dx: 0, dy: -0.7)
                fill(cap, 1.3, selected == i ? Color.mint : color, color)
                if i != 81 {
                    fill(
                        CGRect(x: cap.minX + 1.6, y: cap.minY + 1.8, width: min(cap.width / 3, 3), height: 1.15),
                        0.4,
                        Color.black.opacity(0.24),
                        Color.black.opacity(0.12)
                    )
                }
            }
        }.frame(width: 197, height: 83).rotationEffect(.degrees(-7))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 12).accessibilityHidden(true)
    }
}

struct BoardPanel: View {
    @ObservedObject var model: BoardModel
    @Binding var keyboard: Bool
    var body: some View {
        DeviceSidebar(keyboard: $keyboard, blocked: model.writing, brand: "V G N", name: "VXE75",
                      connected: model.online, status: model.online ? "已连接" : (model.busy == nil ? "未连接" : "连接中"),
                      battery: model.online ? .keyboard(model.battery.map(KeyPower.value) ?? .unknown) : .unknown,
                      second: DeviceMetric("lightbulb", "背光", model.online ? model.base?.effectName ?? "—" : "—"),
                      third: DeviceMetric("cpu", "固件", model.online ? model.base?.version ?? "—" : "—"))
        {
            KeyboardArt(profile: model.draft, selected: model.page == .layout ? model.selection : nil)
                .frame(width: 188, height: 151)
                .background(RadialGradient(
                    colors: [Color(rgb: 0x565b87).opacity(0.65), .clear],
                    center: .center,
                    startRadius: 15,
                    endRadius: 75
                ))
        }
    }
}
