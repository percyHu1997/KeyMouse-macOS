import Foundation
import os

extension Check {
    static func checkOffice() throws {
        let ids = [0x25a7fa7c, 0x25a72420, 0x1d57fa60, 0x320f5088]
        for kind in OfficeDevice.allCases {
            check(OfficeStatus.select(kind, products: ids, preferHome: false))
            check(!OfficeStatus.select(kind, products: ids))
        }
        let together = OfficeStatus(mouse: 70, board: 80, home: 3)
        check(together.both(true) && together.both(false))
        let picker = OfficeViewModel()
        picker.status = together
        check(!picker.showNew(true) && !picker.showNew(false))
        picker.switchDevice(keyboard: true)
        check(picker.showNew(true) && !picker.showNew(false))
        picker.switchDevice(keyboard: false)
        check(picker.showNew(true) && picker.showNew(false))
        check(!OfficeStatus(mouse: 70, home: 2).both(false))
        check(AJ199.request(8, address: 12, count: 4) == [8, 8, 0, 0, 12, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 53])
        check(Board75.packet([143])[7] == 112)
        for x in stride(from: 50, through: 26000, by: 50) {
            let r = try AJ199.encode(x, 26050 - x)
            check(AJ199.valid(r) && AJ199.dpi(r, axis: 0) == x && AJ199.dpi(r, axis: 1) == 26050 - x)
        }
        check((try? AJ199.encode(51, 100)) == nil)
        check((try? AJ199.encode(26050, 100)) == nil)
        let high = try AJ199.encode(26000, 26000)
        check(high == [7, 7, 136, 191])
        for page in SettingPage.allCases {
            let empty = SettingImage(page: page, profile: 0, bytes: [])
            check((try? empty.validate()) == nil)
        }

        var memory = Bytes(repeating: 0, count: 128)
        memory.replaceSubrange(2 ... 5, with: [2, 83, 0, 85])
        memory.replaceSubrange(12 ... 19, with: [15, 15, 0, 55, 31, 31, 0, 23])
        let defaults = AJ199.functions.prefix(6).flatMap { AJ199.seal($0.1) }
        memory.replaceSubrange(96 ..< 120, with: defaults)
        var writes = [Int]()
        var backedUp = false
        var suppress = false
        let mouse = OfficeSession(device: .aj199, receiver: 9) { p, read in
            check(p.count == 17 && p[0] == 8 && p.reduce(0,&+) == 85)
            let start = Int(p[4]), n = Int(p[5])
            check(p[1] == (read ? 8 : 7) && n <= 10)
            var reply = Bytes(repeating: 0, count: 17)
            reply[0] = 9
            reply[1] = p[1]
            if read { reply.replaceSubrange(6 ..< 6 + n, with: memory[start ..< start + n]) }
            else {
                check(backedUp)
                writes.append(start)
                if !suppress { memory.replaceSubrange(start ..< start + n, with: p[6 ..< 6 + n]) }
            }
            return reply
        }
        let dpi = try mouse.read(.dpi)
        var target = dpi.image
        target.replace(1, high)
        target.bytes.replaceSubrange(2 ... 3, with: [1, 84])
        let stale = DevicePage(receiver: 8, image: dpi.image)
        check((try? mouse.apply(target, base: stale) { _ in check(false) }) == nil)
        check((try? mouse.apply(target, base: dpi) { _ in throw MouseError("backup") }) == nil)
        check(writes.isEmpty)
        let result = try mouse.apply(target, base: dpi) { old in
            check(old == dpi.image)
            backedUp = true
        }
        check(result.image == target && writes == [16, 4])
        check((try? mouse.apply(target, base: dpi) { _ in check(false) }) == nil)
        let keys = try mouse.read(.buttons)
        var buttons = keys.image
        buttons.replace(0, AJ199.seal([1, 2, 0]))
        check((try? buttons.changes(from: keys.image)) == nil)
        buttons.replace(1, AJ199.seal([1, 1, 0]))
        writes.removeAll()
        _ = try mouse.apply(buttons, base: keys) { _ in }
        check(writes == [100, 96])
        suppress = true
        let current = try mouse.read(.buttons)
        check((try? mouse.apply(keys.image, base: current) { _ in }) == nil)
        check(writes.count == 3)

        let caps = Layout75.keys
        check(caps.filter { $0.editable }.map { $0.id } == Board75.positions)
        check(caps.filter { !$0.editable }.map { $0.id } == [84, 59])
        let frames75 = Dictionary(uniqueKeysWithValues: caps.map { ($0.id, $0.bounds) })
        check(frames75[41]?.width == 6.25 && frames75[81]?.width == 2.25)
        check(frames75[59]?.minX == 11 && frames75[71]?.minX == 12)
        check(frames75[84]?.midX == frames75[85]?.midX && frames75[78]!.maxX < frames75[84]!.minX)
        check(frames75[82]?.midX == frames75[83]?.midX && frames75[77]!.minX > frames75[71]!.maxX)
        check(frames75[82]!.minY > frames75[88]!.minY && frames75[89]!.maxX < frames75[88]!.maxX)
        check([85, 86, 87, 88].map(Layout75.legend) == ["Delete", "PgUp", "PgDn", "Code"])
        check([85, 86, 87, 88].map { Board75.columns[$0] } == [73, 77, 75, 78])
        for key in caps {
            let r = key.bounds
            check(r.minX >= 0 && r.maxX <= Layout75.width + 0.001 && r.minY >= 0 && r.maxY <= Layout75
                .height + 0.001)
            check(!caps.contains { $0.id != key.id && $0.bounds.intersects(r.insetBy(dx: 0.001, dy: 0.001)) })
        }

        var layout = Bytes(repeating: 0, count: 512)
        for i in Board75.positions { layout[i * 4 + 2] = Board75.columns[i] }
        layout.replaceSubrange(236 ... 239, with: [10, 1, 0, 0])
        layout.replaceSubrange(336 ... 339, with: [3, 0, 205, 0])
        layout[504] = 77
        var side: Bytes = [2, 2, 4, 7, 55, 60, 70]
        var powerSave: UInt8 = 0
        var light: Bytes = [4, 2, 3, 8, 40, 50, 60]
        var times: Bytes = [120, 0, 120, 0, 144, 6, 144, 6]
        var frames = [Int]()
        var fail = true
        let board = OfficeSession(device: .yc300, receiver: 11) { p, read in
            check(p.count == 64 && (p[0] >= 128) == read)
            check(p.prefix([7, 8].contains(p[0]) ? 9 : 8).reduce(0,&+) == 255)
            var reply = Bytes(repeating: 0, count: 64)
            switch p[0] {
            case 0x85: reply[1] = 1
            case 0x89:
                check(p[1] == 1)
                let start = Int(p[2]) * 64
                reply = Array(layout[start ..< start + 64])
            case 0x86: check(p[1] == 1)
                reply[4] = powerSave
            case 0x88: reply.replaceSubrange(1 ... 7, with: side)
            case 8: side = Array(p[1 ... 7])
            case 0x87: reply.replaceSubrange(1 ... 7, with: light)
            case 0x92: reply.replaceSubrange(1 ... 8, with: times)
            case 9:
                check(p.starts(with: [9, 1, 248, 1]))
                let n = Int(p[4]), start = n * 56
                frames.append(n)
                if fail && n == 2 { throw MouseError("disconnect") }
                layout.replaceSubrange(start ..< start + 56, with: p[8...])
            case 7: light = Array(p[1 ... 7])
            case 18: times = Array(p[8 ... 15])
            default: check(false)
            }
            return reply
        }
        let keyPage = try board.read(.keys)
        var mapped = keyPage.image
        mapped.replace(59, [0, 0, 4, 0])
        check((try? mapped.changes(from: keyPage.image)) == nil)
        mapped = keyPage.image
        mapped.replace(85, [0, 227, 6, 0])
        check((try? board.apply(mapped, base: keyPage) { _ in }) == nil)
        check(frames == [0, 1, 2])
        frames.removeAll()
        fail = false
        let written = try board.apply(mapped, base: keyPage) { _ in }
        check(written.image == mapped && frames == Array(0 ..< 9))
        check(layout[504] == 77 && layout[336 ... 339].elementsEqual([3, 0, 205, 0]))
        let sidePage = try board.read(.sideLight)
        let original = light
        var strip = sidePage.image
        check(strip.bytes == side && strip.page.lightModes.count == 4)
        for effect: UInt8 in 0 ... 3 {
            strip.setEffect(effect)
            try strip.validate()
            check(strip.bytes[0] == effect)
        }
        strip.setEffect(4)
        check(strip.bytes[0] == 3)
        strip.bytes[0] = 4
        try strip.validate()
        check((try? strip.changes(from: sidePage.image)) == nil)
        strip.setEffect(1)
        check(strip.bytes == [1, 4, 3, 7, 250, 250, 250])
        var invalid = strip
        invalid.bytes[0] = 255
        check((try? invalid.validate()) == nil)
        invalid.bytes = [5, 255, 255, 255, 255, 255, 255]
        try invalid.validate()
        invalid.setEffect(2)
        check(invalid.bytes == [2, 2, 3, 7, 250, 250, 250])
        powerSave = 1
        check((try? board.apply(strip, base: sidePage) { _ in check(false) }) == nil)
        powerSave = 0
        _ = try board.apply(strip, base: sidePage) { saved in check(saved == sidePage.image) }
        check(side == strip.bytes && light == original)
        let lightPage = try board.read(.lighting)
        check((try? strip.changes(from: lightPage.image)) == nil)
        var led = lightPage.image
        led.bytes = [4, 3, 2, 23, 20, 30, 40]
        _ = try board.apply(led, base: lightPage) { _ in }
        check(light == led.bytes && side == strip.bytes)
        let sleepPage = try board.read(.sleep)
        var sleep = sleepPage.image
        sleep.bytes[2] = 75
        check((try? sleep.changes(from: sleepPage.image)) == nil)
        sleep.bytes[2] = 180
        _ = try board.apply(sleep, base: sleepPage) { _ in }
        check(times == [120, 0, 180, 0, 144, 6, 144, 6])
        var attempts = 0
        check((try? board.read(.keys, cancelled: {
            attempts += 1
            return attempts > 2
        })) == nil)
        check(attempts == 3)
        checkAutoRead()
        checkMetrics()
        checkDraftRecovery()
    }

    static func checkAutoRead() {
        let log = OSAllocatedUnfairLock(initialState: [SettingPage]())
        var reads: [SettingPage] { log.withLock { $0 } }
        let editor = OfficeViewModel { page, _ in
            log.withLock { $0.append(page) }
            if page == .sleep { throw MouseError("offline") }
            let image = SettingImage(page: page, profile: 0, bytes: [2, 2, 3, 7, 22, 33, 44])
            return DevicePage(receiver: 1, image: image)
        }
        func settle() {
            let deadline = Date().addingTimeInterval(3)
            while editor.busy != nil && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            check(editor.busy == nil)
        }
        editor.status = OfficeStatus(board: OfficeStatus.denied)
        editor.show(.lighting)
        check(editor.busy == nil)
        editor.status = OfficeStatus(board: 80)
        editor.show(.lighting)
        settle()
        var edited = editor.drafts[.lighting]!
        edited.bytes[2] = 1
        editor.edit(edited)
        editor.show(.sideLight)
        settle()
        editor.show(.lighting)
        check(editor.busy == nil && editor.changed(.lighting))
        check(reads == [.lighting, .sideLight])
        editor.show(.sleep)
        settle()
        check(editor.message == "offline" && reads.count == 3)
        editor.show(.keys)
        editor.show(.lighting)
        settle()
        check(editor.drafts[.keys] == nil && editor.drafts[.lighting]?.bytes[2] == 1)
        editor.show(nil)
        editor.status = OfficeStatus()
        check(editor.changed(.lighting) && editor.drafts[.sideLight] == nil)
    }

    static func checkMetrics() {
        let calls = OSAllocatedUnfairLock(initialState: [SettingPage]())
        let receiver = OSAllocatedUnfairLock(initialState: UInt64(23))
        let editor = OfficeViewModel { page, _ in
            calls.withLock { $0.append(page) }
            let image = SettingImage(page: page, profile: 0, bytes: [2, 2, 3, 7, 22, 33, 44])
            return DevicePage(receiver: receiver.withLock { $0 }, image: image)
        }
        func pump(_ waiting: () -> Bool) {
            let limit = Date().addingTimeInterval(3)
            while waiting() && Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            check(!waiting())
        }
        func metrics(_ page: SettingPage) {
            let done = Progress(totalUnitCount: 1)
            Task { @MainActor in
                await editor.loadMetrics(for: page)
                done.completedUnitCount = 1
            }
            pump { !done.isFinished }
        }
        editor.status = OfficeStatus(board: 75)
        editor.show(.lighting)
        pump { editor.busy != nil }
        var edited = editor.drafts[.lighting]!
        edited.bytes[2] = 1
        editor.edit(edited)
        receiver.withLock { $0 = 42 }
        metrics(.lighting)
        check(editor.drafts[.sideLight] == nil)
        receiver.withLock { $0 = 23 }
        metrics(.lighting)
        check(editor.base[.sideLight]?.receiver == 23 && !editor.changed(.sideLight))
        check(editor.drafts[.lighting]?.bytes[2] == 1 && editor.base[.lighting]?.image.bytes[2] == 3)
        metrics(.lighting)
        check(calls.withLock { $0 } == [.lighting, .sideLight, .sideLight])
        editor.show(.sideLight)
        check(editor.busy == nil && editor.changed(.lighting))
        editor.show(nil)
    }

    private static func checkDraftRecovery() {
        let offline = OSAllocatedUnfairLock(initialState: false)
        let editor = OfficeViewModel { page, _ in
            if offline.withLock({ $0 }) { throw MouseError("offline") }
            let image = SettingImage(page: page, profile: 0, bytes: [1, 84, 0, 85, 15, 15, 0, 55])
            return DevicePage(receiver: 31, image: image)
        }
        func settle() {
            let deadline = Date().addingTimeInterval(3)
            while editor.busy != nil && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            check(editor.busy == nil)
        }

        editor.status = OfficeStatus(mouse: 71)
        editor.show(.dpi)
        settle()
        editor.invalidDPI[0] = "851"
        check(editor.dirty && editor.changed(.dpi) && !editor.changed(.keys))
        check(!editor.canApply(.dpi))
        editor.reload(.dpi)
        check(editor.busy == nil)
        editor.revert(.dpi)
        check(!editor.dirty && editor.invalidDPI.isEmpty)

        var edited = editor.drafts[.dpi]!
        edited.replace(0, [31, 31, 0, 23])
        editor.edit(edited)
        check(editor.canApply(.dpi))
        let draft = editor.drafts[.dpi]
        offline.withLock { $0 = true }
        editor.reload(.dpi, replacingDraft: true)
        settle()
        check(editor.drafts[.dpi] == draft && editor.dirty)
        check(!editor.canApply(.dpi) && editor.requiresRead(.dpi))
        editor.status = OfficeStatus()
        check(editor.drafts[.dpi] == draft)
        editor.status = OfficeStatus(mouse: 70)
        offline.withLock { $0 = false }
        editor.reload(.dpi, replacingDraft: true)
        settle()
        check(!editor.dirty && !editor.requiresRead(.dpi))
        check(editor.drafts[.dpi]?.record(0) == [15, 15, 0, 55])

        editor.edit(edited)
        editor.finish(.failure(MouseError("partial write")), for: .dpi, applying: true)
        check(editor.failed && editor.drafts[.dpi] == edited && editor.dirty)
        check(editor.requiresRead(.dpi) && !editor.canApply(.dpi))
        editor.apply(.dpi)
        check(editor.busy == nil)
        editor.revert(.dpi)
        settle()
        check(!editor.requiresRead(.dpi) && !editor.dirty)

        // A stale read that has already left the main actor must not repopulate the cache.
        editor.reload(.dpi, replacingDraft: true)
        editor.status = OfficeStatus()
        settle()
        check(editor.base[.dpi] == nil && editor.drafts[.dpi] == nil)
        editor.show(nil)
    }
}
