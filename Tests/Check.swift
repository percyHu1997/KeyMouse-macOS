import Foundation
@main
@MainActor
enum Check {
    static var total = 0
    static func check(_ value: Bool, _ line: UInt = #line) {
        if !value {fatalError("Failed test at line \(line)")}
        total += 1
    }
    static func main() throws {
        let pair = [0x25a7fa7c,0x25a72420]
        check(OfficeStatus.select(.aj199,products:pair))
        check(OfficeStatus.select(.yc300,products:pair))
        check(!OfficeStatus.select(.aj199,products:pair + [0x1d57fa60]))
        check(OfficeStatus.select(.yc300,products:pair + [0x1d57fa60]))
        check(!OfficeStatus.select(.yc300,products:pair + [0x320f5088]))
        check(!OfficeStatus.select(.yc300,products:pair + pair))
        check(!OfficeStatus.select(.aj199,products:[]))
        check(OfficeDevice.mouseRequest.count == 17 && OfficeDevice.mouseRequest.reduce(0,&+) == 0x55)
        var aj:[UInt8] = [9,4,0,0,0,0,73,1] + Array(repeating:0,count:9)
        check(OfficeDevice.mousePower(aj) == 174)
        check(OfficeStatus().level(174).charging && OfficeStatus().level(174).percent == 73)
        aj[1] = 3
        check(OfficeDevice.mousePower(aj) == nil)
        var yc = [UInt8](repeating:0,count:64)
        check(OfficeDevice.keyboardPower(yc) == nil)
        var identity = yc
        identity[1] = 0xbe
        identity[2] = 1
        check(!OfficeDevice.is75V5(identity))
        identity[5] = 1
        check(OfficeDevice.is75V5(identity))
        identity[1] = 0xbd
        check(!OfficeDevice.is75V5(identity))
        check(OfficeStatus(board:79).boardName == "75V5")
        check(OfficeStatus(board:254).boardName != "75V5")
        yc[1] = 79
        check(OfficeDevice.keyboardPower(yc) == 79)
        yc[2] = 1
        check(OfficeDevice.keyboardPower(yc) == nil)
        check(OfficeDevice.keyboardPower([]) == nil && OfficeDevice.mousePower([]) == nil)
        var d = try Report(.dpi,Array(factoryDPI.prefix(52)))
        var k = try Report(.keys,factoryButtons)
        check(d.active == 1 && d.dpi(d.active)==800)
        check((0..<6).map(d.dpi) == [400,800,1200,1600,3200,5000])
        check(d.outgoing + [0,0,0,0] == factoryDPI)
        check(k.outgoing == factoryButtons)
        check(Report.slots.indices.map(k.action) == Report.defaults)
        check(Report.labels[5] == "滚轮后键" && Report.slots[5] == 3)
        check(k.action(5) == Action(13) && k.action(2) == Action(4))
        check(PollingRate.request == [160,6,9,0,1,0,0,0])
        check(PollingRate.fromReport([6,11,1,4,251,0,0,0,0]) == 250)
        check(PollingRate.fromReport([6,11,1,2,253,0,0,0,0]) == 500)
        check(PollingRate.fromReport([6,11,1,2,251,0,0,0,0]) == nil)
        check(PollingRate.fromReport([6,11,1,2]) == nil)
        check(PollingRate.fromReport([6,11,1,0,255,0,0,0,0]) == nil)
        check(SettingEvent.parse([3,32,32,2,0]) == .pollingHz(500))
        check(SettingEvent.parse([3,32,16,2,0]) == .dpiSlot(1))
        check(SettingEvent.parse([3,32,16,5,0]) == .dpiSlot(4))
        check(SettingEvent.parse([3,32,32,5,0]) == nil)
        check(SettingEvent.parse([3,32,64,1,82]) == nil)
        check(SettingEvent.parse([3,33,32,2,0]) == nil)
        check(SettingEvent.parse([3,32]) == nil)
        for (interval,frequency) in [(1,1000),(2,500),(4,250),(8,125)] {
            check(SettingEvent.parse([3,32,32,UInt8(interval),0]) == .pollingHz(frequency))
        }
        check(Group.keys.request == [160,8,59,0,1,0,0,0])
        check(Group.dpi.request == [160,4,52,0,1,0,0,0])
        var invalid = factoryButtons; invalid[4] = 1
        check((try? Report(.keys,invalid)) == nil)
        check((try? Report(.dpi,Array(factoryDPI.prefix(16)))) == nil)
        check((try? Report(.keys,Array(factoryDPI.prefix(52)))) == nil)
        for i in 0..<8 {
            for n in stride(from:50, through:26000, by:50) {
                var x = d; x.setDPI(i,n); check(x.dpi(i) == n)
                try x.validateChange(from:d)
                let y = try Report(.dpi,x.bytes); check(x == y)
            }
        }
        let old = d
        d.toggle(1); d.setDPI(2,20050+1); d.setDPI(2,50-1); d.setDPI(1,26050)
        check(d==old)
        d.toggle(6); d.select(6)
        for (i,n) in [50,26000,1000,1600,3200,5000,20000].enumerated() {d.setDPI(i,n)}
        var reference = d.bytes; reference[4] = 1; reference[7] = 1
        reference.replaceSubrange(50...,with:Report.checksum(reference))
        let mod = try Report(.dpi,reference)
        check(mod.outgoing+[0,0,0,0] == customDPI)
        do {try mod.validateChange(from:d);check(false)} catch {check(true)}
        let base = k
        k.assign(0,Action(3));check(!k.valid)
        do {try k.validateChange(from:base);check(false)} catch {check(true)}
        for (i,a) in [Action(3),.left,Action(0x18),Action(17,8,6),Action(0x1a),Action(15)].enumerated() {k.assign(i,a)}
        try k.validateChange(from:base)
        check(k.outgoing == customButtons);check(k.action(3).shortcut=="⌘C")
        for i in Report.slots.indices {
            for (_,a) in Action.groups.flatMap({ $0.1 }) {
                var t = base; t.assign(i,a);check(t.action(i) == a)
                t.assign(i,base.action(i));check(t.bytes == base.bytes)
            }
        }
        var macros = base
        macros.assign(3,Action(18,0,7));macros.assign(4,Action(18,0,8));macros.assign(5,Action(18,0,4))
        var modified = macros
        modified.assign(2,Action(4)); modified.assign(3,Action(6))
        try macros.validateChange(from:modified)
        check(modified.action(4)==macros.action(4) && modified.action(5)==macros.action(5))
        let snap = Backup(d,macros)
        let back = try JSONDecoder().decode(Backup.self,from:JSONEncoder().encode(snap))
        check(try back.report(.dpi)==d);check(try back.report(.keys)==macros)
        check(Battery.parse([3,32,64,1,82])?.percent==82)
        check(Battery.parse([3,32,64,2,0])?.text=="已充满")
        check(Battery.parse([3,32,64,3,100])?.percent==nil)
        check(Battery.parse([3,32,64,3,100])?.text=="充电中")
        check(Battery.parse([3,33,64,1,5])==nil)
        check(Battery.parse([3,32,64,1,101])==nil)
        check(Battery.parse([3,32,16,1,95])==nil)
        check(Battery.parse([3,32])==nil)
        for i in UInt8.min...UInt8.max {
            let p = KeyPower(code:i)
            check(i <= 203 ? p?.code == i : p == nil)
        }
        check(MenuLevel.mouse(Battery.parse([3,32,64,2,0])).percent == 100)
        check(MenuLevel.mouse(Battery.parse([3,32,64,3,100])).charging)
        check(MenuLevel.mouse(nil) == .unknown)
        check(MenuLevel.keyboard(.value(VBattery([100,2])!)).percent == 100)
        check(MenuLevel.keyboard(.unknown) == .unknown)
        check(MenuLevel.keyboard(.permission) == .permission)
        try checkKeyboard()
        try checkOffice()
        checkMenu()
        checkLogin()
        print("PASS: \(total) assertions. No hardware writes.")
    }
}
