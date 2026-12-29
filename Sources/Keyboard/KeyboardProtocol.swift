import Foundation

enum BoardPage: String, CaseIterable {
    case settings = "灯光与休眠", layout = "键位映射"
}

// Locations in the VXE75's main matrix. Include V (65), missing in the
// distribution's vxe_75.json but present in the illustration and firmware.
struct VKey: Equatable, Hashable {
    let type: UInt8, modifier: UInt8, code: UInt8
    init(_ type: UInt8, _ modifier: UInt8, _ code: UInt8) {
        self.type = type; self.modifier = modifier; self.code = code
    }
    var bytes: [UInt8] { [type,modifier,code] }
    static let rows: [[Int]] = [
        Array(0...12)+[14], Array(15...29), Array(30...44),
        Array(45...56)+[58,59], [60]+Array(62...73), [75,76,77,81,84,85,87,88,89]
    ]
    static let positions = rows.flatMap { $0 }
    static let editable = positions.filter { $0 != 85 }
    static let media: [(String,VKey)] = [
        ("播放 / 暂停",VKey(48,205,0)),("上一首",VKey(48,182,0)),("下一首",VKey(48,181,0)),
        ("静音",VKey(48,226,0)),("音量降低",VKey(48,234,0)),("音量提高",VKey(48,233,0)),
        ("降低屏幕亮度",VKey(48,112,0)),("提高屏幕亮度",VKey(48,111,0))]
    static let extras: [(UInt8,String)] = [(57,"Caps"),(70,"PrtSc"),(71,"ScrLk"),(72,"Pause"),(73,"Ins")]
    static let names = (Action.keyNames + extras).sorted { $0.0 < $1.0 }
    static let modifiers = ["左 Ctrl","左 Shift","左 Alt","左 Win","右 Ctrl","右 Shift","右 Alt","右 Win"]
    var label: String {
        if self == VKey(160,1,0) { return "Fn" }
        if let entry = Self.media.first(where:{$0.1==self}) { return entry.0 }
        if type == 32 {
            if code == 0 && modifier.nonzeroBitCount == 1 { return Self.modifiers[modifier.trailingZeroBitCount] }
            let prefix = ["⌃","⇧","⌥","⌘","右⌃","右⇧","右⌥","右⌘"]
                .enumerated().compactMap { modifier & (1 << $0.offset) == 0 ? nil : $0.element }.joined()
            if let n = Self.names.first(where:{$0.0==code})?.1 {
                let short = [40:"Enter",42:"⌫",75:"PgUp",76:"Del",78:"PgDn"]
                return prefix + (short[Int(code)] ?? n)
            }
        }
        if type == 112 || type == 113 {return "原有宏 \(Int(modifier)+1)"}
        return String(format:"原有功能 %02X %02X %02X",type,modifier,code)
    }
    var allowed: Bool {
        if Self.media.contains(where:{$0.1==self}) {return true}
        guard type == 32 else {return false}
        if code == 0 {return modifier.nonzeroBitCount == 1}
        return modifier <= 15 && Self.names.contains(where:{$0.0==code})
    }
}

struct VProfile: Codable, Equatable {
    static let product = "VGN VXE75 2.4G Dongle"
    let device: String
    let info: [UInt8]
    let factory: [UInt8]
    var settings: [UInt8]
    var layout: [UInt8]
    var version: String { String(format:"%02X%02X",info[29],info[28]) }
    var sleep: Int { Int(settings[13]) | Int(settings[14]) << 8 }
    static let sleeps = [60,180,300,600,1800,65535]
    static func sleepLabel(_ seconds: Int) -> String {
        if seconds == 65535 {return "不休眠"}
        return seconds % 60 == 0 ? "\(seconds/60) 分钟" : "\(seconds) 秒"
    }
    static let effects = ["关闭","随波逐流","彩云纷飞","峰回路转","光之审判","呼吸","常亮","踏雪无痕",
                         "泛起涟漪","奔逸绝尘","暗流涌动","百花争艳","流星赶月","大鹏展翅","川流不息","落雨纷纷",
                         "左右逢源","众志成城","速度激情","板载自定义","全灭"]
    var effect: Int { settings[28] == 1 || settings[1] == 20 ? 0 : Int(settings[1]) }
    var effectName: String { Self.effects.indices.contains(effect) ? Self.effects[effect] : "原有效果 \(effect)" }
    var hasColor: Bool { [1,2,3,5,6,7,8,9,10,13,14,15,16].contains(effect) }
    var hasSpeed: Bool { (1...15).contains(effect) && effect != 6 }
    var colorHex: String { String(format:"#%02X%02X%02X",settings[6],settings[7],settings[8]) }
    mutating func setEffect(_ n: Int) {
        guard (0...18).contains(n) else {return}
        settings[28] = n == 0 ? 1 : 0
        if n != 0 { settings[1] = UInt8(n) }
    }
    mutating func setSleep(_ seconds: Int) {
        guard Self.sleeps.contains(seconds) else { return }
        settings[13] = UInt8(seconds & 255); settings[14] = UInt8(seconds >> 8)
    }
    func key(_ i: Int, original: Bool = false) -> VKey {
        let a = original ? factory : layout, p = i*3
        return VKey(a[p],a[p+1],a[p+2])
    }
    mutating func assign(_ i: Int, _ key: VKey) {
        guard VKey.editable.contains(i), key.allowed else {return}
        layout.replaceSubrange(i*3..<(i*3+3),with:key.bytes)
    }
    // Pending edits are relative to the last device read, never the factory matrix.
    func pendingKeys(since saved: VProfile?) -> [Int] {
        guard let saved, saved.layout != layout else { return [] }
        return VKey.editable.filter { key($0) != saved.key($0) }
    }
    func data(_ page: BoardPage) -> [UInt8] { page == .settings ? settings : layout }
    mutating func replace(_ page: BoardPage, from p: VProfile) {
        if page == .settings { settings = p.settings } else { layout = p.layout }
    }
    func validate() throws {
        guard device == Self.product, info.count == 38, info.starts(with:[170,85]),
              factory.count == 336, layout.count == 336, settings.count == 56,
              settings[2] <= 4, settings[3] <= 4,
              key(0,original:true)==VKey(32,0,41), key(65,original:true)==VKey(32,0,25),
              key(85,original:true)==VKey(160,1,0), key(89,original:true)==VKey(32,0,79),
              !layout.allSatisfy({$0 == 0 || $0 == 255}) else {
            throw MouseError("VXE75 数据或布局不匹配，请唤醒键盘并重新读取。")
        }
    }
    func validateEdit(from old: VProfile, page: BoardPage) throws {
        try validate(); try old.validate()
        guard device == old.device, info == old.info, factory == old.factory, version == "0108",
              data(page == .layout ? .settings : .layout) == old.data(page == .layout ? .settings : .layout) else {
            throw MouseError("固件、布局或设备配置不匹配，已取消写入。")
        }
        if page == .layout {
            for i in 0..<112 where key(i) != old.key(i) {
                guard VKey.editable.contains(i), old.key(i).allowed, key(i).allowed else {
                    throw MouseError("包含不支持的键位或宏，未写入。")
                }
            }
        } else {
            for i in settings.indices where settings[i] != old.settings[i] {
                let b = settings[i]
                switch i {
                case 1 where (1...20).contains(b), 2 where b <= 4, 3 where b <= 4,
                     5 where b <= 1, 6...8: break
                case 13...14 where Self.sleeps.contains(sleep), 28 where b <= 1: break
                default: throw MouseError("备份含有其他设备参数，已取消写入。")
                }
            }
        }
    }
    func save(_ url: URL) throws {
        try validate()
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        try enc.encode(self).write(to:url,options:.atomic)
    }
    static func load(_ url: URL) throws -> VProfile {
        let p = try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        try p.validate(); return p
    }
}

struct VBattery: Equatable {
    let percent: Int
    let charging: Bool
    init?(_ data: [UInt8]) {
        guard data.count >= 2, data[0] <= 100, data[1] <= 2 else {return nil}
        percent = Int(data[0]); charging = data[1] == 2
    }
    var text: String { (charging ? "充电中 · " : "") + "\(percent)%" }
}

enum VCommand: UInt8 {
    case start=1, end=2, info=3, config=5, writeConfig=6, defaults=7, main=8, writeMain=9, power=26
    var size: Int {
        switch self {
        case .info:return 38
        case .config,.writeConfig:return 56
        case .defaults,.main,.writeMain:return 336
        default:return 0
        }
    }
    var writing: Bool {self == .writeConfig || self == .writeMain}
    func packet(seq: UInt16, offset: Int=0, bytes: [UInt8] = []) throws -> [UInt8] {
        guard seq > 0, offset >= 0, offset % 24 == 0, offset < max(1,size),
              bytes.count == (writing ? min(24,size-offset) : 0) else { throw MouseError("键盘数据长度错误。") }
        var a = [UInt8](repeating:0,count:64)
        a[0]=4; a[1]=UInt8(seq & 255); a[2]=UInt8(seq >> 8); a[3]=rawValue
        a[4]=UInt8(min(24,size-offset)); a[5]=UInt8(offset & 255); a[6]=UInt8(offset >> 8)
        a.replaceSubrange(8..<(8+bytes.count),with:bytes)
        return a
    }
    static func valid(_ reply: [UInt8], for request: [UInt8]) -> Bool {
        reply.count == 64 && request.count == 64 && reply.prefix(8).elementsEqual(request.prefix(8))
    }
}
