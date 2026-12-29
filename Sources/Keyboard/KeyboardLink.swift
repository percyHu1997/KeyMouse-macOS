import Foundation
import IOKit.hid

// A short-lived, non-exclusive connection. Only vendor report 4 is accepted.
// No event tap, keystroke subscription or background reader.
final class VLink {
    private let manager: IOHIDManager
    private let device: IOHIDDevice
    private var sequence = UInt16.random(in:1...32000)
    private var reply: [UInt8]?
    private var removed = false
    private var opened = false
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity:64)
    static func connect() throws -> VLink {
        let m = IOHIDManagerCreate(kCFAllocatorDefault,0)
        let match = ["VendorID":0x320f,"ProductID":0x5088,"DeviceUsagePage":0xff1c,"DeviceUsage":146]
        IOHIDManagerSetDeviceMatching(m,match as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>, let d=devices.first else {
            throw MouseError("请插入 VXE75 的 2.4 GHz 接收器。")
        }
        func prop(_ k:String) -> AnyObject? {IOHIDDeviceGetProperty(d,k as CFString)}
        guard devices.count == 1, prop("Product") as? String == VProfile.product,
              prop("Transport") as? String == "USB", prop("Manufacturer") as? String == "Telink",
              let desc = prop("ReportDescriptor") as? Data,
              desc.range(of:Data([6,0x1c,0xff,9,0x92,0xa1,1,0x85,4])) != nil,
              prop("MaxInputReportSize") as? Int == 64, prop("MaxOutputReportSize") as? Int == 64 else {
            throw MouseError("请仅连接一个匹配的 VXE75 接收器。")
        }
        return try VLink(m,d)
    }
    private init(_ m:IOHIDManager,_ d:IOHIDDevice) throws {
        manager=m; device=d
        let rc=IOHIDDeviceOpen(d,0)
        guard rc == 0 else {
            if rc == kIOReturnNotPermitted {
                throw KeyboardAccessError("请在系统设置 → 隐私与安全性 → 输入监控中允许“键鼠设置”，然后完全退出并重新打开。")
            }
            throw MouseError(String(format:"无法打开键盘设置接口 (0x%08X)，请检查输入监控权限。",rc))
        }
        opened=true
        let ctx=Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterRemovalCallback(d,{ ctx,_,_ in
            if let ctx { Unmanaged<VLink>.fromOpaque(ctx).takeUnretainedValue().removed=true }
        },ctx)
        IOHIDDeviceRegisterInputReportCallback(d,buffer,64,{ ctx,rc,_,_,id,p,n in
            guard let ctx,rc==0,id==4,n==64,p[0]==4 else {return}
            let link=Unmanaged<VLink>.fromOpaque(ctx).takeUnretainedValue()
            guard UInt16(p[1]) | UInt16(p[2]) << 8 == link.sequence else {return}
            link.reply=Array(UnsafeBufferPointer(start:p,count:64))
        },ctx)
        IOHIDDeviceScheduleWithRunLoop(d,CFRunLoopGetCurrent(),CFRunLoopMode.defaultMode.rawValue)
    }
    deinit {
        if opened {
            IOHIDDeviceUnscheduleFromRunLoop(device,CFRunLoopGetCurrent(),CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(device,0)
        }
        buffer.deallocate()
    }
    @discardableResult private func transfer(_ command: VCommand, offset:Int=0, bytes:[UInt8]=[]) throws -> [UInt8] {
        guard !removed else {throw MouseError("键盘接收器已拔出。")}
        sequence = sequence == .max ? 1 : sequence+1
        let request=try command.packet(seq:sequence,offset:offset,bytes:bytes)
        reply=nil
        let rc=request.withUnsafeBufferPointer { IOHIDDeviceSetReport(device,kIOHIDReportTypeOutput,4,$0.baseAddress!,64) }
        guard rc == 0 else {throw MouseError(String(format:"键盘通信失败 (0x%08X)，请重新读取。",rc))}
        let until=ProcessInfo.processInfo.systemUptime + 1.1
        while reply == nil && !removed && ProcessInfo.processInfo.systemUptime < until {
            CFRunLoopRunInMode(.defaultMode,0.03,true)
        }
        guard let answer=reply, !removed, VCommand.valid(answer,for:request) else {
            throw MouseError("键盘未响应或回复异常，请按 Shift 唤醒后重新读取。")
        }
        return Array(answer[8..<(8+(command == .power ? 2 : Int(request[4])))])
    }
    private func read(_ command: VCommand) throws -> [UInt8] {
        var bytes=[UInt8]()
        for offset in stride(from:0,to:command.size,by:24) {
            bytes += try transfer(command,offset:offset)
        }
        return bytes
    }
    private func session<T>(_ body: () throws -> T) throws -> T {
        try transfer(.start)
        let value:T
        do {value=try body()} catch { _ = try? transfer(.end); throw error }
        try transfer(.end)
        return value
    }
    func battery() throws -> VBattery {
        guard let b=VBattery(try transfer(.power)) else {throw MouseError("未收到有效电量。")}
        return b
    }
    func snapshot() throws -> (VProfile,VBattery?) {
        try session {
            let info=try read(.info)
            let level=VBattery(try transfer(.power))
            let cfg=try read(.config)
            let factory=try read(.defaults)
            let keys=try read(.main)
            let p=VProfile(device:VProfile.product,info:info,factory:factory,settings:cfg,layout:keys)
            try p.validate()
            return (p,level)
        }
    }
    func apply(_ target:VProfile, base:VProfile, page:BoardPage,
               backup:(VProfile)throws->Void, onWriting:()->Void) throws -> (VProfile,VBattery?) {
        try target.validateEdit(from:base,page:page)
        let fresh=try snapshot()
        guard fresh.0 == base else {throw MouseError("键盘设置已变化，请先重新读取。")}
        if base == target {return fresh}
        try backup(base)
        let cmd:VCommand = page == .settings ? .writeConfig : .writeMain
        let bytes = target.data(page)
        try session {
            onWriting()
            for i in stride(from:0,to:cmd.size,by:24) {
                try transfer(cmd,offset:i,bytes:Array(bytes[i..<min(bytes.count,i+24)]))
            }
        }
        Thread.sleep(forTimeInterval:0.25)
        let after=try snapshot()
        guard after.0 == target else {throw MouseError("键盘回读不一致，请刷新并核对写入前备份。")}
        return after
    }
}
