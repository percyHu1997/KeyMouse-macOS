import SwiftUI

struct DeviceSidebar<Artwork: View>: View {
    @Binding var keyboard: Bool
    let blocked: Bool
    let brand: String
    let name: String
    let connected: Bool
    let status: String
    let battery: MenuLevel
    let second: DeviceMetric
    let third: DeviceMetric
    @ViewBuilder var artwork: () -> Artwork

    private var symbol: String {
        if battery.charging { return "battery.100percent.bolt" }
        let n = battery.percent ?? 0
        return "battery.\(n > 85 ? 100 : n > 60 ? 75 : n > 35 ? 50 : n > 12 ? 25 : 0)percent"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DevicePicker(keyboard: $keyboard).disabled(blocked).padding(.bottom, 17)
            Text(brand).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Color.mint)
            Text(name).font(.system(size: 29, weight: .bold, design: .rounded)).lineLimit(1)
                .minimumScaleFactor(0.65).padding(
                    .top,
                    4
                )
            HStack(spacing: 7) {
                Circle().fill(connected ? Color.mint : Color.orange).frame(width: 7, height: 7)
                Text(status)
                Text("·").opacity(0.5)
                Text("2.4 GHz").monospacedDigit()
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.82)).padding(.top, 8)
            Spacer()
            artwork()
            Spacer()
            VStack(spacing: 10) {
                DeviceMetric(symbol, "电量", battery.percent == nil && !battery.charging ? "—" : battery.detail)
                separator
                second
                separator
                third
                separator
                LoginSwitch()
            }.font(.system(size: 14))
        }.padding(.horizontal, 25).padding(.top, 37).padding(.bottom, 23)
            .frame(width: 238).foregroundStyle(.white)
            .background(LinearGradient(
                colors: [Color(rgb: 0x202639), Color(rgb: 0x141828)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ))
    }

    private var separator: some View { Rectangle().fill(.white.opacity(0.14)).frame(height: 1) }
}

struct DeviceMetric: View {
    let icon: String, title: String, value: String
    let hint: String
    init(_ icon: String, _ title: String, _ value: String, help: String? = nil) {
        self.icon = icon
        self.title = title
        self.value = value
        hint = help ?? value
    }

    var body: some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Color.mint).font(.system(size: 16)).frame(width: 24)
            Text(title).opacity(0.8)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1)
                .minimumScaleFactor(value.count > 9 ? 0.8 : 1).layoutPriority(1)
        }.help(hint)
    }
}

struct SettingsTab: View {
    let title: String
    let selected: Bool
    let changed: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 17, weight: selected ? .bold : .medium))
                if changed { Circle().fill(Color.ink).frame(width: 6, height: 6) }
            }.foregroundStyle(selected ? Color.primary : Color.secondary)
                .padding(.bottom, 10).overlay(alignment: .bottom) {
                    if selected { Capsule().fill(Color.ink).frame(height: 3) }
                }
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SettingsFeedback: View {
    let message: String
    let busy: Bool
    let issue: Bool
    let changed: Bool

    private var symbol: String {
        if issue { return "exclamationmark.circle" }
        return changed ? "pencil.circle" : "checkmark.circle"
    }

    var body: some View {
        HStack(spacing: 8) {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: symbol)
                    .foregroundStyle(issue ? Color.orange : Color.secondary)
                    .accessibilityHidden(true)
            }
            Text(message).lineLimit(2).font(.system(size: 12))
                .foregroundStyle(issue ? Color.primary : Color.secondary)
                .help(message)
            Spacer(minLength: 0)
        }.frame(height: 35)
    }
}

extension View {
    func settingsCard() -> some View {
        frame(maxWidth: .infinity).frame(height: 347)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.09), lineWidth: 1))
    }

    func settingsPane() -> some View {
        padding(.horizontal, 27).padding(.top, 38).padding(.bottom, 24).frame(width: 558)
            .background(Color(nsColor: .windowBackgroundColor))
    }
}

func settingsLine<Content: View>(_ title: String, _ icon: String,
                                 @ViewBuilder _ content: () -> Content) -> some View
{
    HStack(spacing: 10) {
        Image(systemName: icon).foregroundStyle(Color.ink).frame(width: 21)
        Text(title).fontWeight(.medium)
        Spacer(minLength: 5)
        content()
    }.padding(.horizontal, 18).frame(height: 57)
}

struct LightColors: View {
    @Binding var color: Color
    @Binding var multi: Bool
    let hex: String
    var white = 0xffffff
    var body: some View {
        let swatches = [0xff6668, 0xffa345, 0xffdb62, 0x52dc92, 0x3defff, 0x487cff, 0xbc74ff, white]
        return HStack(spacing: 7) {
            ForEach(swatches, id: \.self) { rgb in
                let label = String(format: "#%06X", rgb)
                Button { color = Color(rgb: rgb) } label: {
                    Circle().fill(Color(rgb: rgb)).frame(width: 17, height: 17)
                        .overlay(Circle().stroke(Color.black.opacity(0.14), lineWidth: 1))
                        .padding(2).overlay(Circle().stroke(
                            !multi && hex == label ? Color.ink : .clear,
                            lineWidth: 1.5
                        ))
                }.buttonStyle(.plain).accessibilityLabel(label).help(label)
            }
            ColorPicker("自定颜色", selection: $color, supportsOpacity: false).labelsHidden().help(hex)
            Toggle("多彩", isOn: $multi)
                .toggleStyle(.checkbox).padding(.leading, 5)
        }
    }
}
