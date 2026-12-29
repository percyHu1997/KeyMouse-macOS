import Foundation

struct MouseError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum Group: UInt8, CaseIterable {
    case dpi = 4, keys = 8
    var length: Int { self == .dpi ? 52 : 59 }
    var title: String { self == .dpi ? "DPI 档位" : "按键映射" }
    var request: [UInt8] { [0xa0, rawValue, UInt8(length), 0, 1, 0, 0, 0] }
}

// Read-only. The interval in milliseconds belongs to the polling rate,
// independent of the user-assignable buttons and the DPI stage.
enum PollingRate {
    static let request: [UInt8] = [0xa0,6,9,0,1,0,0,0]
    static func hz(_ interval: UInt8) -> Int? {
        guard [1,2,4,8].contains(interval) else { return nil }
        return 1000 / Int(interval)
    }
    static func fromReport(_ r: [UInt8]) -> Int? {
        guard r.count == 9, r.prefix(3).elementsEqual([6,0x0b,1]), r[4] == ~r[3] else { return nil }
        return hz(r[3])
    }
}

enum SettingEvent: Equatable {
    case dpiSlot(Int)
    case pollingHz(Int)
    static func parse(_ r: [UInt8]) -> SettingEvent? {
        guard r.count == 5, r[0] == 3, r[1] == 0x20 else { return nil }
        if r[2] == 0x10, (1...8).contains(r[3]) { return .dpiSlot(Int(r[3])-1) }
        if r[2] == 0x20, let hz = PollingRate.hz(r[3]) { return .pollingHz(hz) }
        return nil
    }
}

struct Action: Equatable, Hashable {
    var type: UInt8
    var modifiers: UInt8
    var code: UInt8
    init(_ t: UInt8, _ m: UInt8 = 0, _ c: UInt8 = 0) {
        type = t; modifiers = m; code = c
    }
    var bytes: [UInt8] { [type,modifiers,code] }
    static let left = Action(2)
    static let mouse: [(String,Action)] = [
        ("左键单击",.left),("右键单击",Action(3)),("中键单击",Action(4)),("前进",Action(6)),("后退",Action(5)),
        ("双击",Action(7)),("向上滚动",Action(9)),("向下滚动",Action(10)),("停用",Action(1))]
    static let dpi: [(String,Action)] = [("循环切换 DPI",Action(13)),("提高 DPI",Action(14)),("降低 DPI",Action(15))]
    static let media: [(String,Action)] = [
        ("播放或暂停",Action(0x18)),("上一首",Action(0x16)),("下一首",Action(0x17)),
        ("调高音量",Action(0x1b)),("调低音量",Action(0x1c)),("静音",Action(0x1a))]
    static let mac: [(String,Action)] = [
        ("复制",Action(17,8,6)),("粘贴",Action(17,8,25)),("剪切",Action(17,8,27)),
        ("撤销",Action(17,8,29)),("全选",Action(17,8,4)),("查找",Action(17,8,9)),
        ("返回上一页",Action(17,8,47)),("前往下一页",Action(17,8,48)),
        ("新建标签页",Action(17,8,23)),("关闭标签页",Action(17,8,26)),("切换应用",Action(17,8,43))]
    static let groups = [("鼠标",mouse),("DPI",dpi),("Mac 快捷键",mac),("媒体",media)]
    static let keyNames: [(UInt8,String)] = {
        var list: [(UInt8,String)] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890").enumerated().map { (UInt8(4+$0.offset), String($0.element)) }
        for (n,name) in ["Return","Esc","Delete","Tab","空格","-","=","[","]","\\","#",";","'","`",",",".","/"].enumerated() { list.append((UInt8(40+n),name)) }
        for i in 1...12 { list.append((UInt8(57+i),"F\(i)")) }
        list += [(74,"Home"),(75,"Page Up"),(76,"向前删除"),(77,"End"),(78,"Page Down"),(79,"→"),(80,"←"),(81,"↓"),(82,"↑")]
        return list
    }()
    var shortcut: String {
        let mods = ["⌃","⇧","⌥","⌘","右⌃","右⇧","右⌥","右⌘"]
        let prefix = (0..<8).filter { modifiers & (1 << $0) != 0 }.map { mods[$0] }.joined()
        return prefix + (Self.keyNames.first(where: { $0.0 == code })?.1 ?? String(format:"0x%02X",code))
    }
    var name: String {
        if type == 0x12 { return "原有宏 · 槽位 \(code)" }
        let common = Self.groups.flatMap { $0.1 }.first { $0.1 == self }?.0
        if type == 0x11 { return common.map { "\($0)  \(shortcut)" } ?? shortcut }
        return common ?? String(format:"原有功能 · %02X %02X %02X",type,modifiers,code)
    }
}

// A report retains every byte not explicitly edited, including sensor flags,
// RGB colours, hidden button slots, and the references to on-board macros.
struct Report: Equatable {
    let group: Group
    private(set) var bytes: [UInt8]
    static let slots = [0,1,2,6,7,3]
    // MS_2 artwork: #6 is the top button behind the wheel, not the underside switch.
    static let labels = ["左键","右键","滚轮中键","前侧键","后侧键","滚轮后键"]
    static let defaults = [Action.left,Action(3),Action(4),Action(6),Action(5),Action(13)]
    static func checksum(_ data: [UInt8]) -> [UInt8] {
        let total = data[3..<(data.count-2)].reduce(0) { $0+Int($1) }
        return [UInt8(total >> 8), UInt8(total & 255)]
    }
    init(_ group: Group, _ data: [UInt8]) throws {
        guard data.count == group.length, data[0] == group.rawValue, data[2] == 1,
              (group == .dpi ? [0x36,0x38].contains(data[1]) : [0x3d,0x3b].contains(data[1])),
              data.suffix(2).elementsEqual(Self.checksum(data)) else {
            throw MouseError("\(group.title)数据校验失败，请移动鼠标后重新读取。")
        }
        self.group = group; self.bytes = data
        if group == .dpi {
            guard (1...8).contains(data[24]), enabled(active),
                  (0..<8).allSatisfy({ !enabled($0) || dpi($0) <= 26000 }) else {
                throw MouseError("鼠标返回了无法识别的 DPI 表，已停止写入。")
            }
        }
    }
    private mutating func seal() { bytes.replaceSubrange((bytes.count-2)..., with: Self.checksum(bytes)) }
    var outgoing: [UInt8] {
        var data = bytes
        // The logical write length is not the length byte seen on readback.
        data[1] = group == .dpi ? 0x38 : 0x3b
        return data
    }
    func sameData(as other: Report) -> Bool { group == other.group && outgoing == other.outgoing }
    var active: Int { Int(bytes[24])-1 }
    func enabled(_ i: Int) -> Bool { bytes[5] & (1 << i) != 0 }
    func dpi(_ i: Int) -> Int { (Int(bytes[8+i]) + Int(bytes[16+i])*256 + 1)*50 }
    mutating func setDPI(_ i: Int, _ value: Int) {
        guard group == .dpi, (0..<8).contains(i), (50...26000).contains(value), value % 50 == 0 else { return }
        let raw = value/50-1
        bytes[i+8] = UInt8(raw & 255); bytes[i+16] = UInt8(raw >> 8)
        seal()
    }
    mutating func select(_ i: Int) {
        guard group == .dpi, (0..<8).contains(i), enabled(i) else { return }
        bytes[24] = UInt8(i+1); seal()
    }
    mutating func toggle(_ i: Int) {
        guard group == .dpi, (0..<8).contains(i), active != i else { return }
        bytes[5] ^= 1 << i
        if enabled(i) && (dpi(i) == 50 || dpi(i) > 26000) { setDPI(i,[400,800,1200,1600,3200,5000,6400,12800][i]) }
        seal()
    }
    func action(_ i: Int) -> Action {
        let p = 3 + 3*Self.slots[i]
        return Action(bytes[p],bytes[p+1],bytes[p+2])
    }
    mutating func assign(_ i: Int, _ value: Action) {
        guard group == .keys, Self.slots.indices.contains(i) else { return }
        let p = 3 + 3*Self.slots[i]
        bytes.replaceSubrange(p..<(p+3),with:value.bytes); seal()
    }
    var valid: Bool { group == .dpi ? enabled(active) : [action(0),action(1)].contains(.left) }
    // Limit edits and imports to user-facing fields. Never replace the macro bodies.
    func validateChange(from base: Report) throws {
        guard group == base.group, valid else { throw MouseError("请在左键或右键保留一个左键单击。") }
        var allowed = Set<Int>()
        if group == .dpi { allowed = Set([5,24] + Array(8...23)) }
        else {
            for (i,slot) in Self.slots.enumerated() {
                let a = action(i)
                guard a == base.action(i) || Action.groups.flatMap({$0.1}).contains(where:{$0.1==a})
                    || (a.type == 0x11 && a.code > 0 && a.code <= 0xe7)
                    || (a.type == 0x12 && a.code == UInt8(slot+1) && a.modifiers == 0)
                    || (a.type <= 0x3c && a.type != 0x12 && a.modifiers == 0 && a.code == 0) else {
                    throw MouseError("按键配置中含有无法安全还原的功能。")
                }
                allowed.formUnion((3+3*slot)..<(6+3*slot))
            }
        }
        for i in 2..<(bytes.count-2) where !allowed.contains(i) && bytes[i] != base.bytes[i] {
            throw MouseError("其他设备参数与备份不同，已取消写入。请重新读取。")
        }
    }
}

struct Backup: Codable {
    let device: String
    let created: Date
    let dpi: [UInt8]
    let keys: [UInt8]
    init(_ d: Report,_ k: Report) {
        device = "DELUX M600 Pro / 1D57:FA60 / 20 / v1"
        created = Date(); dpi = d.bytes; keys = k.bytes
    }
    func report(_ group: Group) throws -> Report {
        guard device == "DELUX M600 Pro / 1D57:FA60 / 20 / v1" else { throw MouseError("这份备份与当前设备不匹配。") }
        return try Report(group,group == .dpi ? dpi : keys)
    }
    func save(to url: URL) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(self).write(to:url,options:.atomic)
    }
}
