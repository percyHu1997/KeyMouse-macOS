import Foundation
import IOKit.hid

struct Battery: Equatable {
    var state: UInt8
    var percent: Int?
    var time: Date
    static func parse(_ r: [UInt8]) -> Battery? {
        guard r.count == 5, r.prefix(3).elementsEqual([3,32,64]), (1...3).contains(r[3]) else { return nil }
        let level: Int?
        if r[3] == 2 { level = 100 }
        else if r[3] == 3 { level = nil } // Charging reports can hold a placeholder 0x64.
        else { guard r[4] <= 100 else { return nil }; level = Int(r[4]) }
        return Battery(state:r[3],percent:level,time:Date())
    }
    var text: String {
        if state == 3 { return "充电中" }
        if state == 2 { return "已充满" }
        return percent.map { "\($0)%" } ?? "—"
    }
}

// All calls and callbacks live on one dedicated run loop. Only the combined
// system/status/feature interface is opened, never the pointer or keyboard.
final class Receiver {
    private let manager: IOHIDManager
    private let device: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)
    private(set) var present = true
    private(set) var foreign = false
    private(set) var battery: Battery?
    private(set) var currentSlot: Int?
    private(set) var pollingHz: Int?
    private(set) var ack: [UInt8]?
    var onStatus: () -> Void = {}
    var onPacket: ([UInt8]) -> Void = { _ in }
    private var lastTransfer = -100.0
    private var opened = false
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var lastSeen = -100.0
    var awake: Bool { present && !foreign && now-lastSeen < 7 && battery != nil }
    static func connect() throws -> Receiver {
        let m = IOHIDManagerCreate(kCFAllocatorDefault,0)
        let match = ["VendorID":0x1d57,"ProductID":0xfa60,"PrimaryUsagePage":1,"PrimaryUsage":128]
        IOHIDManagerSetDeviceMatching(m,match as CFDictionary)
        guard let set = IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>, let d = set.first else {
            throw MouseError("请插入 M600 Pro 的 2.4 GHz 接收器。")
        }
        guard set.count == 1 else { throw MouseError("检测到多个相同接收器，请只保留一个。") }
        func property(_ name: String) -> AnyObject? { IOHIDDeviceGetProperty(d,name as CFString) }
        guard property("Transport") as? String == "USB", property("Manufacturer") as? String == "Beken",
              let desc = property("ReportDescriptor") as? Data, desc.count == 236,
              [[0x85,3,0x19,0,0x29,0,0x15,0,0x25,0,0x75,8,0x95,4],
               [0x85,4,0x95,51,0xb1,1],[0x85,8,0x95,58,0xb1,1],[0x85,160,0x95,7,0xb1,1]].allSatisfy({ desc.range(of:Data($0)) != nil }) else {
            throw MouseError("此接收器的 HID 格式与 M600 Pro 不符。")
        }
        return try Receiver(m,d)
    }
    private init(_ m: IOHIDManager,_ d: IOHIDDevice) throws {
        manager = m; device = d
        let result = IOHIDDeviceOpen(d,0)
        guard result == kIOReturnSuccess else { throw MouseError(String(format:"无法打开接收器 (0x%08X)。请检查输入监控权限。",result)) }
        opened = true
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterRemovalCallback(d,{ ctx,_,_ in
            guard let ctx else { return }
            let link = Unmanaged<Receiver>.fromOpaque(ctx).takeUnretainedValue()
            link.present = false; link.onStatus()
        },context)
        IOHIDDeviceRegisterInputReportCallback(d,buffer,512,{ ctx,rc,_,_,id,p,n in
            guard let ctx, rc == 0, id == 3, n == 5 else {return}
            Unmanaged<Receiver>.fromOpaque(ctx).takeUnretainedValue().receive(Array(UnsafeBufferPointer(start:p,count:n)))
        },context)
        IOHIDDeviceScheduleWithRunLoop(d,CFRunLoopGetCurrent(),CFRunLoopMode.defaultMode.rawValue)
    }
    deinit {
        if opened {
            IOHIDDeviceUnscheduleFromRunLoop(device,CFRunLoopGetCurrent(),CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(device,0)
        }
        buffer.deallocate()
    }
    private func receive(_ r: [UInt8]) {
        guard r[0] == 3 else { return }
        onPacket(r)
        guard r[1] == 0x20 else {
            if r[2] == 0x40 { foreign = true; onStatus() }
            return
        }
        if let b = Battery.parse(r) {
            battery = b; lastSeen = now; onStatus()
        } else if let event = SettingEvent.parse(r) {
            switch event {
            case .dpiSlot(let index): currentSlot = index
            case .pollingHz(let hz): pollingHz = hz
            }
            lastSeen = now; onStatus()
        } else if r[2] == 0x50 { lastSeen = now; ack = r }
    }
    func pump(_ seconds: Double) {
        let end = now+seconds
        while present && now < end {
            let duration = min(0.2,max(0.001,end-now))
            if CFRunLoopRunInMode(.defaultMode,duration,false) == .finished { Thread.sleep(forTimeInterval:duration) }
        }
    }
    func requireLive() throws {
        guard !foreign else { throw MouseError("型号不匹配。仅支持 M600 Pro。") }
        guard present else { throw MouseError("接收器已断开。") }
        guard awake else { throw MouseError("请移动鼠标唤醒设备，再试一次。") }
    }
    private func send(_ data: [UInt8]) throws {
        // SET_FEATURE A0 prepares a read. Space all requests as well as writes.
        pump(max(0,1.95 - (now-lastTransfer)))
        try requireLive()
        ack = nil
        let rc = data.withUnsafeBufferPointer { IOHIDDeviceSetReport(device,kIOHIDReportTypeFeature,CFIndex(data[0]),$0.baseAddress!,data.count) }
        lastTransfer = now
        guard rc == 0 else { throw MouseError(String(format:"接收器请求 %02X 失败 (0x%08X)。请重新读取。",data[0],rc)) }
    }
    private func read(_ id: UInt8, _ count: Int) throws -> [UInt8] {
        var data = [UInt8](repeating:0,count:count)
        data[0] = id
        var n = count
        let rc = data.withUnsafeMutableBufferPointer { IOHIDDeviceGetReport(device,kIOHIDReportTypeFeature,CFIndex(id),$0.baseAddress!,&n) }
        guard rc == 0, n == count, data[0] == id else {
            throw MouseError(String(format:"未收到完整的 %02X 报告 (0x%08X)。请移动鼠标后重试。",id,rc))
        }
        return data
    }
    private func query(_ request: [UInt8], title: String) throws -> [UInt8] {
        // A sleeping dongle can still broadcast a battery level. Retry
        // only the read handshake once; never repeat a settings write.
        for attempt in 0..<2 {
            do {
                try send(request)
                for _ in 0..<8 {
                    pump(0.16)
                    try requireLive()
                    if try read(0xa0,8)[1] == 1 {
                        return try read(request[1],Int(request[2]))
                    }
                }
            } catch {
                guard attempt==0, awake else {throw error}
            }
        }
        throw MouseError("读取\(title)超时，请移动鼠标后重新读取。")
    }
    func fetch(_ group: Group) throws -> Report {
        let report = try Report(group,query(group.request,title:group.title))
        lastSeen = now
        if group == .dpi { currentSlot = report.active }
        return report
    }
    func refreshPollingRate() {
        // A button event during the read takes precedence over a cached reply.
        pollingHz = nil
        if let data = try? query(PollingRate.request,title:"回报率"), pollingHz == nil {
            pollingHz = PollingRate.fromReport(data)
        }
    }
    // No reset or macro command is sent. Device readback is authoritative.
    func write(_ report: Report, comparedWith base: Report, onSent: () -> Void = {}) throws -> Report {
        try report.validateChange(from:base)
        guard report != base else { return base }
        try send(report.outgoing)
        onSent()
        pump(0.45)
        let result = try fetch(report.group)
        guard result.sameData(as:report) else { throw MouseError("回读与目标不一致。请重新读取并检查设置。") }
        return result
    }
}
