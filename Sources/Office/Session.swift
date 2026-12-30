import Foundation
import IOKit.hid

struct DevicePage: Equatable {
    let receiver: UInt64
    let image: SettingImage
}

// The transport closure also lets tests exercise whole read / edit / verify
// sequences against a simulated receiver without opening any HID interface.
struct OfficeSession {
    let device: OfficeDevice
    let receiver: UInt64
    let exchange: (Bytes, Bool) throws -> Bytes

    static func connect<T>(_ kind: OfficeDevice, _ body: (Self) throws -> T) throws -> T {
        try ReceiverLock.perform(wait: true) {
            let manager = IOHIDManagerCreate(nil, 0)
            defer { withExtendedLifetime(manager) {}}
            let match = ["VendorID": 0x25a7, "ProductID": kind.rawValue, "PrimaryUsagePage": 1, "PrimaryUsage": 6]
            IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
            guard let set = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, set.count == 1,
                  let d = set.first, IOHIDDeviceGetProperty(d, "Transport" as CFString) as? String == "USB",
                  IOHIDDeviceGetProperty(d, "MaxFeatureReportSize" as CFString) as? Int == kind.length,
                  let descriptor = IOHIDDeviceGetProperty(d, "ReportDescriptor" as CFString) as? Data else
            {
                throw MouseError("请只连接一个对应型号的 USB 接收器。")
            }
            let marker: Bytes = kind == .aj199 ? [
                0x85,
                8,
                9,
                2,
                0x15,
                0,
                0x26,
                255,
                0,
                0x75,
                8,
                0x95,
                16,
                0xb1,
                2
            ] :
                [0x95, 64, 0x75, 8, 0xb1, 2]
            var id: UInt64 = 0
            guard descriptor.range(of: Data(marker)) != nil,
                  IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(d), &id) == 0, id != 0 else
            {
                throw MouseError("接收器接口与已适配版本不一致。")
            }
            guard IOHIDDeviceOpen(d, 0) == 0 else { throw MouseError("请检查输入监控权限并重新启动应用。") }
            defer { IOHIDDeviceClose(d, 0) }
            if kind == .yc300 {
                guard kind.query(d, 0xfd)?.starts(with: [0xaa, 0x55]) == true, kind.identifyKeyboard(d)
                else { throw MouseError("无法确认 75V5 型号，请先唤醒键盘。") }
            } else {
                guard OfficeDevice.mousePower(try kind.mouseCommand(d, OfficeDevice.mouseRequest)) != nil else {
                    throw MouseError("未收到 AJ199 状态。")
                }
            }
            return try body(Self(device: kind, receiver: id) { packet, read in
                if kind == .aj199 {
                    usleep(15000)
                    return try kind.mouseCommand(d, packet)
                }
                return try kind.keyboardCommand(d, packet, read: read)
            })
        }
    }

    private func mouseRead(_ address: Int, _ count: Int) throws -> Bytes {
        var bytes = Bytes()
        while bytes.count < count {
            let n = min(10, count - bytes.count)
            let request = AJ199.request(8, address: address + bytes.count, count: n)
            let r = try exchange(request, true)
            guard r.count == 17, r.starts(with: [9, 8, 0]) else { throw MouseError("鼠标配置响应异常。") }
            bytes += r[6 ..< 6 + n]
        }
        return bytes
    }

    private func keyboardRead(_ prefix: Bytes) throws -> Bytes {
        let reply = try exchange(Board75.packet(prefix), true)
        guard reply.count == 64 else { throw MouseError("键盘配置长度不匹配。") }
        return reply
    }

    func read(_ page: SettingPage, cancelled: () -> Bool = { false }) throws -> DevicePage {
        if cancelled() { throw CancellationError() }
        guard page.device == device else { throw MouseError("配置与设备不匹配。") }
        var profile: UInt8 = 0
        var data: Bytes
        switch page {
        case .dpi:
            data = try mouseRead(2, 4)
            guard (1 ... 8).contains(data[0]) else { throw MouseError("DPI 档位数不匹配。") }
            data += try mouseRead(12, Int(data[0]) * 4)
        case .buttons:
            data = try mouseRead(96, 24)
        case .keys:
            profile = try keyboardRead([0x85])[1]
            guard profile < 4 else { throw MouseError("键盘配置编号不匹配。") }
            data = []
            for i in 0 ..< 8 {
                if cancelled() { throw CancellationError() }
                data += try keyboardRead([0x89, profile, UInt8(i)])
            }
            if cancelled() { throw CancellationError() }
            data.removeLast(8) // 512 read bytes, but only 504 in the write protocol
            guard try keyboardRead([0x85])[1] == profile else { throw MouseError("读取时键盘配置已切换。") }
        case .lighting, .sideLight: data = Array(try keyboardRead([0x80 | page.lightCommand])[1 ... 7])
        case .sleep: data = Array(try keyboardRead([0x92])[1 ... 8])
        }
        let image = SettingImage(page: page, profile: profile, bytes: data)
        try image.validate()
        return DevicePage(receiver: receiver, image: image)
    }

    func apply(_ target: SettingImage, base: DevicePage,
               backup: (SettingImage) throws -> Void) throws -> DevicePage
    {
        let changes = try target.changes(from: base.image)
        guard receiver == base.receiver, !changes.isEmpty, try read(target.page) == base else {
            throw MouseError("接收器或设置已变化，请重新读取。")
        }
        if target.page == .lighting || target.page == .sideLight {
            let active = try keyboardRead([0x85])[1]
            guard active < 4, try keyboardRead([0x86, active])[4] == 0 else {
                throw MouseError("键盘处于省电模式或配置不匹配，未写入灯效。")
            }
        }
        try backup(base.image)
        switch target.page {
        case .dpi, .buttons:
            for i in changes {
                let address = i < 0 ? 4 : (target.page == .dpi ? 12 : 96) + 4 * i
                let data = i < 0 ? Array(target.bytes[2 ... 3]) : target.record(i)
                let reply = try exchange(AJ199.request(7, address: address, count: data.count, data: data), false)
                guard reply.count == 17, reply.starts(with: [9, 7, 0]) else { throw MouseError("鼠标未确认写入。") }
                guard try mouseRead(address, data.count) == data else { throw MouseError("鼠标回读不一致。") }
            }
        case .keys:
            for packet in target.keyPackets() { _ = try exchange(packet, false) }
            usleep(1000000)
        case .lighting, .sideLight:
            _ = try exchange(Board75.packet([target.page.lightCommand] + target.bytes, light: true), false)
            usleep(500000)
        case .sleep:
            _ = try exchange(Board75.packet([0x12], payload: target.bytes), false)
            usleep(500000)
        }
        let result = try read(target.page)
        guard result.image == target else { throw MouseError("回读结果不一致，请重新读取并核对备份。") }
        return result
    }
}

extension OfficeSession {
    // Read-only integration test. Never log mappings, input reports or key events.
    static func diagnose() {
        for kind in OfficeDevice.allCases {
            do {
                try connect(kind) { link in
                    for p in SettingPage.allCases where p.device == kind {
                        do {
                            let snapshot = try link.read(p)
                            print(kind, p.rawValue, "OK", snapshot.image.bytes.count)
                        } catch { print(kind, p.rawValue, error.localizedDescription) }
                    }
                }
            } catch { print(kind, error.localizedDescription) }
        }
    }
}
