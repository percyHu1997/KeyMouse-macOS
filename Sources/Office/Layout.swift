import SwiftUI

// Physical keycaps in key units. Slot IDs stay column-major even when a key
// spans several columns or its printed legend differs from the HID default.
enum Layout75 {
    static let fn = 59, dial = 84, waveform = 78
    static let width: CGFloat = 16.45, height: CGFloat = 6.54
    struct Key: Identifiable {
        let id: Int
        let bounds: CGRect
        var editable: Bool { id != fn && id != dial }
        func rect(in size: CGSize) -> CGRect {
            bounds.applying(CGAffineTransform(scaleX: size.width / Layout75.width,
                                              y: size.height / Layout75.height))
        }
    }

    static let keys: [Key] = {
        let widths: [Int: CGFloat] = [
            79: 2, 2: 1.5, 80: 1.5, 3: 1.75, 81: 2.25, 4: 2.25, 76: 1.75,
            5: 1.25, 17: 1.25, 23: 1.25, 41: 6.25
        ]
        let visible = Board75.positions + [fn, dial]
        var caps = [Key]()
        for row in 0 ..< 6 {
            var x: CGFloat = 0
            for id in visible.filter({ $0 % 6 == row }).sorted() {
                if row == 0 && [6, 30, 54, waveform].contains(id) { x += 0.25 }
                // The inverted T sits slightly lower and left of the navigation column.
                let arrow = [77, 82, 83, 89].contains(id)
                if id / 6 == 14 && !arrow { x = width - 1 }
                if id == 82 || id == 77 { x += 0.25 }
                let w = widths[id] ?? 1
                let y: CGFloat = row == 0 ? 0 : CGFloat(row) + 0.34 + (arrow ? 0.2 : 0)
                caps.append(Key(id: id, bounds: CGRect(x: x, y: y, width: w, height: 1)))
                x += w
            }
        }
        return caps
    }()

    static func legend(_ i: Int) -> String {
        switch i {
        case fn: return "Fn"
        case dial: return "音量旋钮"
        case waveform: return "波形键"
        case 85: return "Delete"
        case 86: return "PgUp"
        case 87: return "PgDn"
        case 88: return "Code"
        case 79: return "Backspace"
        case 81: return "Enter"
        default: return Board75.name(Board75.columns[i])
        }
    }

    static func shortName(_ id: Int) -> String {
        switch id {
        case 5, 71: return "Ctrl"
        case 4, 76: return "Shift"
        case 23, 53: return "Alt"
        case 17: return "Win"
        case 79: return "⌫"
        case 85: return "Del"
        default: return legend(id)
        }
    }
}

struct KeyGrid75: View {
    let image: SettingImage
    @Binding var selection: Int
    let pending: Set<Int>

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(Layout75.keys) { key in
                    let r = key.rect(in: proxy.size).insetBy(dx: 1.45, dy: 1.45)
                    cap(key, r).position(x: r.midX, y: r.midY)
                }
                ForEach(0 ..< 4, id: \.self) { n in
                    Circle().fill(Color.secondary.opacity(0.42)).frame(width: 2.8, height: 2.8)
                        .position(x: 15.225 * proxy.size.width / Layout75.width,
                                  y: (1.82 + CGFloat(n) * 0.7) * proxy.size.height / Layout75.height)
                }
            }
        }.frame(height: 193)
    }

    @ViewBuilder private func cap(_ key: Layout75.Key, _ r: CGRect) -> some View {
        let i = key.id
        if i == Layout75.dial {
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 11))
                .foregroundStyle(.secondary).frame(width: min(r.width, r.height), height: min(r.width, r.height))
                .background(Color.secondary.opacity(0.10), in: Circle())
                .overlay(Circle().stroke(Color.secondary.opacity(0.28)))
                .help("音量旋钮由键盘控制，不能改键").accessibilityLabel("音量旋钮，不可编辑")
        } else if i == Layout75.fn {
            Text("Fn").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
                .frame(width: r.width, height: r.height)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                .help("Fn 保留给键盘系统功能").accessibilityLabel("Fn，不可编辑")
        } else {
            let chosen = selection == i
            let mapped = image.record(i) != [0, 0, Board75.columns[i], 0]
            let action = mapped ? (Board75.functions.first(where: { $0.1 == image.record(i) })?.0 ?? "原有功能") :
                Board75.name(Board75.columns[i])
            let detail = Layout75.legend(i) + " → " + action
            Button { selection = i } label: {
                SwiftUI.Group {
                    if i == Layout75.waveform { Image(systemName: "waveform") }
                    else { Text(Layout75.shortName(i)) }
                }
                .font(.system(size: 10.5, weight: .medium, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 1).frame(width: r.width, height: r.height)
                .foregroundStyle(chosen ? Color.white : (mapped ? Color.ink : Color.primary))
                .background(
                    chosen ? Color.ink : (mapped ? Color.ink.opacity(0.12) : Color.secondary.opacity(0.105)),
                    in: RoundedRectangle(cornerRadius: 5)
                )
                .overlay(alignment: .topTrailing) {
                    if pending.contains(i) { Circle().fill(Color.orange).frame(width: 4, height: 4).padding(2) }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(detail).accessibilityLabel(detail)
                .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }
}
