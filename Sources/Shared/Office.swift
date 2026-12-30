import Foundation
import IOKit.hid

enum OfficeDevice: Int, CaseIterable {
    case aj199 = 0xfa7c, yc300 = 0x2420
    var title: String { self == .aj199 ? "AJAZZ AJ199" : "YC300 接收器" }
    var length: Int { self == .aj199 ? 17 : 64 }

    static let mouseRequest: [UInt8] = [8, 4] + Array(repeating: 0, count: 14) + [0x49]
    static func mousePower(_ bytes: [UInt8]) -> UInt8? {
        guard bytes.count == 17, bytes.starts(with: [9, 4, 0]), bytes[6] <= 100,
              bytes[7] <= 1 else { return nil }
        return bytes[6] + 101 * bytes[7]
    }

    static func keyboardPower(_ bytes: [UInt8]) -> UInt8? {
        guard bytes.count == 64, bytes[0] <= 1, (1 ... 100).contains(bytes[1]),
              bytes[2] == 0, bytes[3] <= 1 else { return nil }
        return bytes[1]
    }

    // The Windows driver uses unnumbered 64-byte features on the YC300.
    func send(_ d: IOHIDDevice, _ prefix: [UInt8]) -> Bool {
        let data = prefix + [UInt8](repeating: 0, count: 64 - prefix.count)
        return IOHIDDeviceSetReport(d, kIOHIDReportTypeFeature, 0, data, 64) == 0
    }

    func query(_ d: IOHIDDevice, _ command: UInt8) -> [UInt8]? {
        guard send(d, [command]) else { return nil }
        usleep(command == 0xfc ? 25000 : 10000)
        var data = [UInt8](repeating: 0, count: 64)
        var count = 64
        guard IOHIDDeviceGetReport(d, kIOHIDReportTypeFeature, 0, &data, &count) == 0,
              count == 64 else { return nil }
        return data
    }

    static func is75V5(_ reply: [UInt8]) -> Bool {
        // whoAmI returns 446 little-endian. Wireless sets bit 31 in the driver.
        reply.count == 64 && reply[1 ... 4].elementsEqual([0xbe, 1, 0, 0]) && reply[5] != 0
    }

    func waitFor(_ flag: Int, on d: IOHIDDevice) throws {
        for _ in 0 ..< 15 {
            usleep(200000)
            guard let state = query(d, 0xfb), state[2] == 0 else { throw MouseError("请唤醒键盘后重新读取。") }
            if state[flag] == 1 { return }
        }
        throw MouseError("键盘响应超时。")
    }

    func keyboardCommand(_ d: IOHIDDevice, _ packet: Bytes, read: Bool) throws -> Bytes {
        try waitFor(3, on: d)
        usleep(20000)
        guard send(d, packet) else { throw MouseError("发送键盘指令失败。") }
        try waitFor(3, on: d)
        if !read { return [] }
        try waitFor(0, on: d)
        usleep(10000)
        guard let response = query(d, 0xfc) else { throw MouseError("未收到键盘数据。") }
        return response
    }

    func identifyKeyboard(_ d: IOHIDDevice) -> Bool {
        guard send(d, [0xfe, 64]),
              let reply = try? keyboardCommand(d, Board75.packet([0x8f]), read: true) else { return false }
        return Self.is75V5(reply)
    }

    private final class Reply {
        let command: UInt8
        var bytes: Bytes?
        init(_ command: UInt8) { self.command = command }
    }

    func mouseCommand(_ d: IOHIDDevice, _ request: Bytes) throws -> Bytes {
        let loop = CFRunLoopGetCurrent()!
        let mode = CFRunLoopMode.defaultMode.rawValue
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        let reply = Reply(request[1])
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, result, _, _, id, p, n in
            guard result == 0, id == 9, n == 17, let ctx, p[0] == 9 else { return }
            let box = Unmanaged<Reply>.fromOpaque(ctx).takeUnretainedValue()
            if p[1] == box.command { box.bytes = Array(UnsafeBufferPointer(start: p, count: n)) }
        }, Unmanaged.passUnretained(reply).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(d, loop, mode)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(d, loop, mode)
            IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, nil, nil)
            buffer.deallocate()
            withExtendedLifetime(reply) {}
        }
        guard IOHIDDeviceSetReport(d, kIOHIDReportTypeFeature, 8, request, 17) == 0 else {
            throw MouseError("发送鼠标指令失败。")
        }
        let end = Date().addingTimeInterval(1.1)
        while reply.bytes == nil && Date() < end {
            if CFRunLoopRunInMode(.defaultMode, 0.05, true) == .finished { break }
        }
        guard let result = reply.bytes, result[2] == 0 else { throw MouseError("鼠标未确认请求，请唤醒后重新读取。") }
        return result
    }

    func read(_ d: IOHIDDevice) -> UInt8 {
        let result = IOHIDDeviceOpen(d, 0)
        guard result == 0 else {
            return result == kIOReturnNotPermitted || result == kIOReturnNotPrivileged ? OfficeStatus
                .denied : OfficeStatus.idle
        }
        defer { IOHIDDeviceClose(d, 0) }
        if self == .aj199 {
            return (try? mouseCommand(d, Self.mouseRequest)).flatMap(Self.mousePower) ?? OfficeStatus.idle
        }
        guard query(d, 0xfd)?.starts(with: [0xaa, 0x55]) == true,
              let bytes = query(d, 0xfb), bytes[2] == 0, identifyKeyboard(d) else { return OfficeStatus.idle }
        return Self.keyboardPower(bytes) ?? OfficeStatus.identified
    }
}

// One snapshot is sent on the editor command pipe as a tag, two power bytes and a home-device bit mask.
struct OfficeStatus: Equatable {
    static let absent: UInt8 = 255, denied: UInt8 = 254, idle: UInt8 = 253, identified: UInt8 = 252
    var mouse = absent
    var board = absent
    var home: UInt8 = 0
    func both(_ keyboard: Bool) -> Bool {
        (home & (keyboard ? 2 : 1)) != 0 && (keyboard ? board : mouse) != Self.absent
    }

    var boardName: String { board <= Self.identified ? "75V5" : OfficeDevice.yc300.title }
    func level(_ code: UInt8) -> MenuLevel {
        if code == Self.denied { return .permission }
        if code > 201 { return MenuLevel(percent: nil, charging: false, detail: "接收器已连接 · 暂无电量") }
        let n = Int(code % 101)
        return MenuLevel(percent: n, charging: code >= 101, detail: "\(n)%" + (code >= 101 ? " · 充电中" : ""))
    }

    static func select(_ device: OfficeDevice, products: [Int], preferHome: Bool = true) -> Bool {
        // Keep the original editor available when both sets are plugged in.
        let home = device == .aj199 ? 0x1d57fa60 : 0x320f5088
        return (!preferHome || !products.contains(home)) && products.filter { $0 == 0x25a70000 + device.rawValue }
            .count == 1
    }
}

// Serialize each complete HID session across the menu and window processes.
enum ReceiverLock {
    static func perform<T>(wait: Bool, _ body: () throws -> T) throws -> T {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KeyMouse-25A7.lock")
        let fd = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw MouseError("无法锁定接收器。") }
        defer { close(fd) }
        for _ in 0 ..< (wait ? 120 : 1) {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 { return try body() }
            if wait { usleep(50000) }
        }
        throw MouseError("接收器正忙，请稍后重试。")
    }
}

@MainActor
final class OfficeMonitor {
    private var pending = false
    private var lastRead = Date.distantPast
    private var ids = [Int]()
    private var status = OfficeStatus()
    private var timer: Timer?
    var changed: ((OfficeStatus) -> Void)?
    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scan() }
        }
        scan()
    }

    func scan(force: Bool = false) {
        guard !pending else { return }
        pending = true
        let due = force || Date().timeIntervalSince(lastRead) >= 45
        let previous = ids
        DispatchQueue.global(qos: .utility).async {
            let manager = IOHIDManagerCreate(nil, 0)
            let matches = [(0x25a7, 0xfa7c, 1, 6), (0x25a7, 0x2420, 1, 6),
                           (0x1d57, 0xfa60, 1, 128), (0x320f, 0x5088, 0xff1c, 0x92)]
            IOHIDManagerSetDeviceMatchingMultiple(manager, matches.map {
                ["VendorID": $0.0, "ProductID": $0.1, "PrimaryUsagePage": $0.2, "PrimaryUsage": $0.3]
            } as CFArray)
            var products = [Int]()
            var devices = [OfficeDevice: IOHIDDevice]()
            for d in IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? [] {
                func number(_ key: String) -> Int { IOHIDDeviceGetProperty(d, key as CFString) as? Int ?? -1 }
                let pid = number("ProductID"), vendor = number("VendorID")
                if vendor == 0x25a7 {
                    guard let kind = OfficeDevice(rawValue: pid),
                          number("MaxFeatureReportSize") == kind.length else { continue }
                    devices[kind] = d
                }
                products.append(vendor << 16 | pid)
            }
            let ids = products.sorted()
            var next = OfficeStatus()
            let update = due || previous != ids
            let completed: Bool? = update ? try? ReceiverLock.perform(wait: false) {
                next.home = (ids.contains(0x1d57fa60) ? 1 : 0) | (ids.contains(0x320f5088) ? 2 : 0)
                for (kind, d) in devices where OfficeStatus.select(kind, products: ids, preferHome: false) {
                    let value = kind.read(d)
                    if kind == .aj199 { next.mouse = value } else { next.board = value }
                }
                return true
            } : nil
            let snapshot = next
            DispatchQueue.main.async {
                self.pending = false
                guard completed == true else { return }
                self.ids = ids
                self.lastRead = Date()
                if self.status != snapshot {
                    self.status = snapshot
                    self.changed?(snapshot)
                }
            }
        }
    }
}
