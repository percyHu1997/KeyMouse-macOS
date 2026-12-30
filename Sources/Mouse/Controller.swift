import Foundation
import AppKit
import Combine
import os

enum Status: Equatable {
    case unavailable(String), waiting, ready(Battery), sleeping, mismatch
    var online: Bool { if case .ready = self { return true }; return false }
    var label: String {
        switch self {
        case .ready: return "已连接"
        case .waiting: return "等待鼠标"
        case .sleeping: return "已休眠"
        case .mismatch: return "型号不符"
        case .unavailable: return "未连接"
        }
    }
    var detail: String {
        switch self {
        case .unavailable(let reason): return reason
        case .waiting,.sleeping: return "请移动鼠标，确认已切到 2.4 GHz 模式。"
        case .ready: return ""
        case .mismatch: return "接收器返回了其他型号，已停用写入。"
        }
    }
}

private enum Operation {
    case refresh
    case apply(Report,Report)
}

private enum Update {
    case state(Status)
    case progress(String)
    case slot(Int)
    case rate(Int?)
    case refreshed(Report,Report)
    case committed(Report,Report)
    case failed(String,Bool)
}

enum Archive {
    static func directory() throws -> URL {
        let root = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let folder = root.appendingPathComponent("M600Control/Backups",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        return folder
    }
    static func store(_ snapshot: Backup) throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let url = try directory().appendingPathComponent("M600-\(formatter.string(from:Date())).json")
        try snapshot.save(to:url)
    }
}

// The worker owns the HID connection for its entire lifetime. SwiftUI only
// exchanges immutable snapshots with it; a user command is never replayed.
private final class Worker: Sendable {
    private struct State: Sendable {
        var pending: Operation?
        var stopped = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let send: @Sendable (Update) -> Void

    init(callback: @escaping @MainActor @Sendable (Update) -> Void) {
        send = { @Sendable update in DispatchQueue.main.async { callback(update) } }
    }

    func start() { Thread.detachNewThread { [self] in run() } }
    func request(_ command: Operation) { state.withLock { $0.pending = command } }
    func stop() { state.withLock { $0.stopped = true } }

    private func next() -> Operation? {
        state.withLock { value in
            defer { value.pending = nil }
            return value.pending
        }
    }

    private var running: Bool { state.withLock { !$0.stopped } }

    private func run() {
        Thread.current.name = "M600 Pro · HID"
        var last: Status?
        func state(_ s: Status) {
            // Repeated battery broadcasts only refresh the HID watchdog.
            if case .ready(let a) = last, case .ready(let b) = s, a.percent == b.percent, a.state == b.state {return}
            if last != s { last = s; send(.state(s)) }
        }
        while running {
            autoreleasepool {
                do {
                    let d = try Receiver.connect()
                    state(.waiting)
                    var loaded = false, attempted = false
                    var observed: Int?
                    var lastHz: Int?
                    var readRate = false
                    while running && d.present {
                        autoreleasepool {
                            d.pump(0.25)
                            guard d.present else { return }
                            if d.foreign { state(.mismatch); return }
                            guard d.awake, let battery = d.battery else {
                                if d.battery != nil { state(.sleeping); readRate = loaded }
                                if next() != nil { send(.failed("鼠标已休眠，请唤醒后重试。",false)) }
                                if !loaded { attempted = false }
                                return
                            }
                            state(.ready(battery))
                            if !readRate && lastHz != d.pollingHz {
                                lastHz = d.pollingHz
                                send(.rate(lastHz))
                            }
                            if let slot = d.currentSlot, slot != observed {
                                observed = slot
                                send(.slot(slot))
                            }
                            let requested = next()
                            // Always prioritise edits. A failed optional read cannot
                            // prevent using the DPI or button editors.
                            if requested == nil && readRate {
                                readRate = false
                                d.refreshPollingRate()
                                lastHz = d.pollingHz
                                send(.rate(lastHz))
                                return
                            }
                            guard let op = requested ?? ((!loaded && !attempted) ? Operation.refresh : nil) else { return }
                            attempted = true
                            var changed = false
                            do {
                                switch op {
                                case .refresh:
                                    send(.progress("正在读取 DPI 档位…"))
                                    let dpi = try d.fetch(.dpi)
                                    send(.progress("正在读取按键映射…"))
                                    let keys = try d.fetch(.keys)
                                    loaded = true; observed = dpi.active
                                    readRate = true
                                    send(.refreshed(dpi,keys))
                                case let .apply(base, target):
                                    guard loaded else { throw MouseError("连接已改变，请先读取设置。") }
                                    send(.progress("正在核对并备份原设置…"))
                                    let other = try d.fetch(base.group == .keys ? .dpi : .keys)
                                    let fresh = try d.fetch(base.group)
                                    guard fresh == base else { changed = true; throw MouseError("鼠标上的设置已变化，请重新读取后再编辑。") }
                                    try target.validateChange(from:fresh)
                                    let backup = base.group == .dpi ? Backup(fresh,other) : Backup(other,fresh)
                                    try Archive.store(backup)
                                    send(.progress("正在写入\(base.group.title)…"))
                                    changed = true
                                    let verified = try d.write(target,comparedWith:fresh) { [self] in
                                        send(.progress("正在从鼠标回读并校验…"))
                                    }
                                    observed = d.currentSlot
                                    send(.committed(verified,other))
                                }
                            } catch { send(.failed(error.localizedDescription,changed)) }
                        }
                    }
                    _ = next()
                    state(.unavailable("接收器已断开，请重新连接。"))
                } catch { state(.unavailable(error.localizedDescription)) }
            }
            if running { Thread.sleep(forTimeInterval:1.1) }
        }
    }
}

@MainActor
final class Controller: ObservableObject {
    @Published var status = Status.waiting
    @Published var hardware: [Group:Report] = [:]
    @Published var drafts: [Group:Report] = [:]
    @Published var page = Group.dpi
    @Published var busy: String?
    @Published var message = ""
    @Published var failed = false
    @Published var locked = false
    @Published var lastBattery: Battery?
    @Published var pollingHz: Int?
    @Published var focusedButton: Int?
    @Published var editingKey: Int?
    @Published var confirmWrite = false
    @Published var confirmRefresh = false
    @Published var previous: [Group:Report] = [:]
    private var worker: Worker?
    private(set) var writing = false
    init(live: Bool = true) {
        if live {activate()}
    }
    func activate() {
        if worker == nil {
            worker = Worker { [weak self] event in self?.receive(event) }
            worker?.start()
        } else if live && failed && hardware.isEmpty {reload()}
    }
    deinit { worker?.stop() }
    private func receive(_ update: Update) {
        switch update {
        case let .state(new):
            if case .ready(let b) = new { lastBattery = b }
            if !new.online { pollingHz = nil }
            if case .unavailable = new { resetSession() }
            if case .mismatch = new { resetSession() }
            status = new
        case let .progress(info): busy = info
        case let .rate(hz): pollingHz = hz
        case let .slot(i):
            guard var saved = hardware[.dpi], saved.enabled(i), i != saved.active else { return }
            let dirty = changed(.dpi)
            saved.select(i); hardware[.dpi] = saved
            if !dirty { drafts[.dpi] = saved }
            else { notify("鼠标切到了第 \(i+1) 档，应用时将使用所选档位。") }
        case let .refreshed(d,k):
            pollingHz = nil
            hardware = [.dpi:d,.keys:k]; drafts = hardware; locked = false
            busy = nil; writing = false; notify("已从鼠标读取设置")
        case let .committed(verified,other):
            let g = verified.group
            previous[g] = hardware[g]
            if !changed(other.group) { drafts[other.group] = other }
            hardware[other.group] = other
            hardware[g] = verified; drafts[g] = verified
            busy = nil; writing = false
            notify("\(g.title)已写入并回读确认")
        case let .failed(text,unknown):
            if unknown { locked = true }
            busy = nil; writing = false
            notify(text, true)
        }
    }
    private func resetSession() {
        hardware = [:]; drafts = [:]; previous = [:]
        locked = false; busy = nil; writing = false; lastBattery = nil
        editingKey = nil; confirmWrite = false; confirmRefresh = false
        message = ""; failed = false
    }
    var live: Bool { status.online && busy == nil }
    var editable: Bool { live && !locked && hardware[page] != nil }
    func changed(_ group: Group) -> Bool { hardware[group] != drafts[group] }
    func notify(_ text: String = "", _ error: Bool = false) { message = text; failed = error }
    func edit(_ group: Group, _ operation: (inout Report)->Void) {
        guard var r = drafts[group], !locked, busy == nil else { return }
        operation(&r); drafts[group] = r; notify()
    }
    func reload() {
        guard live else { return }
        busy = "正在读取鼠标…"; worker?.request(.refresh)
    }
    func write() {
        guard editable, let base = hardware[page], let target = drafts[page], base != target else { return }
        do { try target.validateChange(from:base) } catch { notify(error.localizedDescription,true); return }
        writing = true; busy = "正在检查设备…"; worker?.request(.apply(base,target))
    }
    var diff: String {
        guard let a = hardware[page], let b = drafts[page] else {return ""}
        var lines: [String] = []
        if page == .dpi {
            func level(_ item: Report, _ i: Int) -> String {item.enabled(i) ? String(item.dpi(i)) : "停用"}
            for i in 0..<8 where level(a,i) != level(b,i) {
                lines.append("第 \(i+1) 档　\(level(a,i)) → \(level(b,i))")
            }
            if a.active != b.active { lines.append("使用第 \(b.active+1) 档 · \(b.dpi(b.active)) DPI") }
        } else {
            for i in Report.slots.indices where a.action(i) != b.action(i) {
                lines.append("\(Report.labels[i])　\(a.action(i).name) → \(b.action(i).name)")
            }
        }
        return lines.joined(separator:"\n")
    }
    func exportBackup() {
        guard let d = hardware[.dpi], let k = hardware[.keys] else {return}
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "M600 Pro 备份.json"
        guard panel.runModal() == .OK, let url = panel.url else {return}
        do { try Backup(d,k).save(to:url); notify("已导出鼠标配置") }
        catch { notify(error.localizedDescription,true) }
    }
    func importBackup() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false; panel.message = "从备份载入当前页的\(page.title)，点击应用后才会写入。"
        guard panel.runModal() == .OK, let url = panel.url, let b = hardware[page] else {return}
        do {
            let snap = try JSONDecoder().decode(Backup.self,from:Data(contentsOf:url))
            let r = try snap.report(page)
            try r.validateChange(from:b)
            drafts[page] = r; notify(changed(page) ? "已载入备份，等待应用" : "本页与备份一致")
        } catch { notify("无法载入备份。"+error.localizedDescription,true) }
    }
    func showBackups() {
        do { NSWorkspace.shared.open(try Archive.directory()) }
        catch { notify(error.localizedDescription,true) }
    }
}
