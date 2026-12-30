import Foundation

typealias Bytes = [UInt8]

enum SettingPage: String, CaseIterable, Codable {
    case dpi, buttons, keys, lighting, sideLight, sleep
    // YC300 uses the same layout with different opcodes and mode ranges.
    var lightModes: ArraySlice<String> {
        Board75.effects.prefix(self == .sideLight ? 4 : Board75.effects.count)
    }

    var lightCommand: UInt8 { self == .sideLight ? 8 : 7 }
    var device: OfficeDevice {
        switch self {
        case .dpi, .buttons: return .aj199
        default: return .yc300
        }
    }

    var title: String {
        switch self {
        case .dpi: return "DPI 档位"
        case .buttons: return "按键映射"
        case .keys: return "键位映射"
        case .lighting: return "背光"
        case .sideLight: return "侧灯"
        case .sleep: return "休眠"
        }
    }
}

enum AJ199 {
    static let buttons = ["左键", "右键", "中键", "后退", "前进", "DPI 键"]
    static let functions: [(String, Bytes)] = [
        ("左键单击", [1, 1, 0]), ("右键单击", [1, 2, 0]), ("中键单击", [1, 4, 0]),
        ("后退", [1, 8, 0]), ("前进", [1, 16, 0]), ("循环 DPI", [2, 1, 0]),
        ("提高 DPI", [2, 2, 0]), ("降低 DPI", [2, 3, 0]), ("停用", [0, 0, 0])
    ] + VKey.media.prefix(6).map { ($0.0, [4, $0.1.modifier, 0]) }
    static func seal(_ data: Bytes) -> Bytes { data + [0x55 &- data.reduce(0,&+)] }
    static func valid(_ data: Bytes) -> Bool { data.reduce(0,&+) == 0x55 }
    static func dpi(_ record: Bytes, axis: Int) -> Int {
        let flags = Int(record[2]) >> (axis * 4)
        let raw = Int(record[axis]) | ((flags & 12) << 6)
        return (raw + 1) * (flags & 1 == 0 ? 50 : 100)
    }

    static func encode(_ x: Int, _ y: Int) throws -> Bytes {
        guard [x, y].allSatisfy({ (50 ... 26000).contains($0) && $0 % 50 == 0 }) else {
            throw MouseError("DPI 应为 50–26000 之间的 50 的倍数。")
        }
        let a = x / 50 - 1, b = y / 50 - 1
        return seal([UInt8(a & 255), UInt8(b & 255), UInt8((a >> 8) << 2 | (b >> 8) << 6)])
    }

    static func request(_ command: UInt8, address: Int, count: Int, data: Bytes = []) -> Bytes {
        let header: Bytes = [8, command, 0, UInt8(address >> 8), UInt8(address & 255), UInt8(count)]
        return seal(header + data + Bytes(repeating: 0, count: 10 - data.count))
    }
}

enum Board75 {
    // Column-major, six rows. Exclude ISO-only positions, Fn and the encoder.
    static let columns: Bytes = [
        41, 53, 43, 57, 225, 224, 58, 30, 20, 4, 0, 0, 59, 31, 26, 22, 29, 227,
        60, 32, 8, 7, 27, 226, 61, 33, 21, 9, 6, 0, 62, 34, 23, 10, 25, 0,
        63, 35, 28, 11, 5, 44, 64, 36, 24, 13, 17, 0, 65, 37, 12, 14, 16, 230,
        66, 38, 18, 15, 54, 0, 67, 39, 19, 51, 55, 0, 68, 45, 47, 52, 56, 228,
        69, 46, 48, 0, 229, 80, 76, 42, 49, 40, 82, 81, 0, 73, 77, 75, 78, 79
    ]
    static let positions = columns.indices.filter { columns[$0] != 0 }.sorted {
        ($0 % 6, $0) < ($1 % 6, $1)
    }

    static let names = VKey.names + VKey.modifiers.enumerated().map { (UInt8(224 + $0.offset), $0.element) }
    static func name(_ usage: UInt8) -> String {
        names.first(where: { $0.0 == usage })?.1 ?? String(format: "HID %02X", usage)
    }

    static let functions: [(String, Bytes)] = names.map { ($0.1, [0, 0, $0.0, 0]) }
        + VKey.media.prefix(6).map { ($0.0, [3, 0, $0.1.modifier, 0]) }
        + Action.mac.map { ($0.0, [0, 227, $0.1.code, 0]) }
    static let palette: [Bytes] = [
        [255, 0, 0],
        [255, 128, 0],
        [255, 255, 0],
        [0, 255, 0],
        [0, 255, 255],
        [0, 0, 255],
        [255, 0, 255]
    ]
    static let effects = [
        "关闭",
        "常亮",
        "呼吸",
        "霓虹",
        "波浪",
        "涟漪",
        "雨滴",
        "贪吃蛇",
        "按键点亮",
        "聚合",
        "正弦波",
        "万花筒",
        "线形波",
        "自定义图案",
        "激光",
        "环形波",
        "炫彩",
        "落雨",
        "流星",
        "按键熄灭"
    ]
    static func directions(_ effect: UInt8) -> [String] {
        switch effect {
        case 4: return ["向右", "向左", "向下", "向上"]
        case 7: return ["Z 形", "折返"]
        case 11: return ["向外", "向内"]
        case 12: return ["向右", "向左"]
        case 15: return ["逆时针", "顺时针"]
        default: return []
        }
    }

    static func packet(_ prefix: Bytes, payload: Bytes = [], light: Bool = false) -> Bytes {
        var bytes = prefix
        bytes += Bytes(repeating: 0, count: (light ? 8 : 7) - prefix.count)
        bytes.append(255 &- bytes.reduce(0,&+))
        bytes += payload
        return bytes + Bytes(repeating: 0, count: 64 - bytes.count)
    }

    static func seconds(_ data: Bytes, _ i: Int) -> Int { Int(data[i]) | Int(data[i + 1]) << 8 }
}

// Each snapshot covers a single page. Keep opaque bytes untouched, including unexposed keys.
struct SettingImage: Equatable, Codable {
    let page: SettingPage
    let profile: UInt8
    var bytes: Bytes

    var lightRGB: Bytes {
        let index = Int(bytes[3] & 15)
        if Board75.palette.indices.contains(index) && bytes[0] != 13 { return Board75.palette[index] }
        return Array(bytes[4 ... 6])
    }

    mutating func setEffect(_ effect: UInt8) {
        guard page.lightModes.indices.contains(Int(effect)) else { return }
        if page == .sideLight && bytes[0] >= 4 {
            bytes = [0, 2, 3, 7, 250, 250, 250]
        }
        let rgb = lightRGB
        let multi = (bytes[3] & 15) == 8
        let speed: UInt8 = [0, 1, 13].contains(effect) ? 4 : bytes[1]
        let value: UInt8 = effect == 0 ? 0 : (bytes[2] == 0 ? 3 : bytes[2])
        switch effect {
        case 13: bytes = [13, 4, value, 0, 0, 200, 200]
        case 0, 3: bytes = [effect, speed, value, 7, 0, 0, 0]
        default: bytes = [effect, speed, value, multi ? 8 : 7] + (rgb == [0, 0, 0] ? [250, 250, 250] : rgb)
        }
    }

    func validate() throws {
        let error = MouseError("设备返回的\(page.title)格式或校验不匹配，已停止。")
        let b = bytes
        switch page {
        case .dpi:
            guard b.count >= 8, (1 ... 8).contains(b[0]), b.count == 4 + 4 * Int(b[0]),
                  b[2] < b[0], AJ199.valid(Array(b[0 ..< 2])), AJ199.valid(Array(b[2 ..< 4])) else { throw error }
            for i in 0 ..< Int(b[0]) {
                let r = record(i)
                guard AJ199.valid(r), (0 ... 1).allSatisfy({ AJ199.dpi(r, axis: $0) <= 26000 }) else { throw error }
            }
        case .buttons:
            guard b.count == 24, (0 ..< 6).allSatisfy({ AJ199.valid(record($0)) }) else { throw error }
        case .keys:
            guard profile < 4, b.count == 504, b[236 ... 239].elementsEqual([10, 1, 0, 0]),
                  Board75.positions.filter({ record($0) == [0, 0, Board75.columns[$0], 0] }).count >= 8
            else { throw error }
        case .sideLight:
            // Fn can select firmware-only modes. Preserve their bytes but never
            // interpret undocumented parameters or emit an unknown mode.
            guard b.count == 7, b[0] < 32 else {
                throw MouseError("侧灯返回值无法识别。请按 Fn + 右 Ctrl 切换模式后重试。")
            }
            if b[0] <= 3 && (b[1] > 4 || b[2] > 4) {
                throw MouseError("当前侧灯参数超出范围，请按 Fn + 右 Ctrl 后重试。")
            }
        case .lighting:
            guard b.count == 7, b[0] <= 22, b[1] <= 4, b[2] <= 4 else { throw error }
        case .sleep:
            guard b.count == 8, b.contains(where: { $0 != 0 && $0 != 255 }) else { throw error }
        }
    }

    func offset(_ slot: Int) -> Int { (page == .dpi ? 4 : 0) + slot * 4 }
    func record(_ slot: Int) -> Bytes {
        let i = offset(slot)
        return Array(bytes[i ..< i + 4])
    }

    mutating func replace(_ slot: Int, _ data: Bytes) {
        let i = offset(slot)
        bytes.replaceSubrange(i ..< i + 4, with: data)
    }

    // Return only the changed mouse records. YC300 writes a complete page.
    func changes(from old: Self) throws -> [Int] {
        try old.validate()
        try validate()
        let error = MouseError("配置不匹配或修改超出允许范围。")
        guard page == old.page, profile == old.profile, bytes.count == old.bytes.count else { throw error }
        let b = bytes
        switch page {
        case .dpi:
            guard b.prefix(2) == old.bytes.prefix(2) else { throw error }
            var indices = [Int]()
            for i in 0 ..< Int(b[0]) where record(i) != old.record(i) {
                let r = record(i)
                guard try AJ199.encode(AJ199.dpi(r, axis: 0), AJ199.dpi(r, axis: 1)) == r else { throw error }
                indices.append(i)
            }
            if b[2] != old.bytes[2] { indices.append(-1) }
            return indices
        case .buttons:
            let left = AJ199.seal([1, 1, 0])
            guard record(0) == left || record(1) == left else { throw MouseError("左右主键至少保留一个左键单击。") }
            var indices = [Int]()
            for i in 0 ..< 6 where record(i) != old.record(i) {
                guard AJ199.functions.contains(where: { AJ199.seal($0.1) == record(i) }) else { throw error }
                indices.append(i)
            }
            return indices.sorted { record($0) == left && record($1) != left }
        case .keys:
            for i in 0 ..< 126 where record(i) != old.record(i) {
                guard Board75.positions.contains(i),
                      Board75.functions.contains(where: { $0.1 == record(i) }) else { throw error }
            }
        case .lighting, .sideLight:
            guard b[0] < page.lightModes.count else { throw error }
            if b[0] == 13 {
                guard [0, 16, 32, 48, 64].contains(b[3]) else { throw error }
            } else {
                guard b[3] & 15 <= 8, Int(b[3] >> 4) < max(1, Board75.directions(b[0]).count) else { throw error }
            }
        case .sleep:
            for i in [0, 2, 4, 6] where Board75.seconds(b, i) != Board75.seconds(old.bytes, i) {
                let value = Board75.seconds(b, i)
                guard value % 60 == 0, ((i < 4 ? 60 : 600) ... 3600).contains(value) else { throw error }
            }
        }
        return self == old ? [] : [0]
    }

    func keyPackets() -> [Bytes] {
        (0 ..< 9).map { i in
            Board75.packet([9, profile, 248, 1, UInt8(i)], payload: Array(bytes[i * 56 ..< i * 56 + 56]))
        }
    }
}
