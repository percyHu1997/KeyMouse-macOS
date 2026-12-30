import AppKit
import Combine

@MainActor
final class BoardModel: ObservableObject {
    @Published var page: BoardPage = .settings
    @Published private(set) var base: VProfile?
    @Published private(set) var draft: VProfile?
    @Published var selection = 0
    @Published private(set) var battery: VBattery?
    @Published private(set) var status = ""
    @Published private(set) var busy: String?
    @Published private(set) var online = false
    @Published private(set) var failed = false
    @Published var confirmRead = false
    @Published var confirmWrite = false
    @Published var combo = false
    private var lastBackup: VProfile?
    private let queue = DispatchQueue(label:"VXE75.settings",qos:.userInitiated)
    private var polling = false
    private(set) var writing = false
    var canEdit: Bool { online && busy == nil && base?.version == "0108" }
    var pendingKeys: [Int] { draft?.pendingKeys(since:base) ?? [] }
    var hasChanges: Bool { base != draft }
    var canRestore: Bool { lastBackup != nil && canEdit }
    func changed(_ p: BoardPage) -> Bool {
        p == .layout ? !pendingKeys.isEmpty : base?.settings != draft?.settings
    }
    private func notice(_ text:String, issue:Bool=false) {
        failed=issue; status=text
    }
    func edit(_ block:(inout VProfile)->Void) {
        guard canEdit,var d=draft else {return}
        block(&d); draft=d; notice("")
    }
    func undo() {
        if let b=base {edit { $0.replace(page,from:b) }}
    }
    func activate() {
        guard busy == nil else {return}
        if hasChanges {ping()} else {load()}
    }
    @Published private(set) var needsAccess = false
    var showAccess: (() -> Void)?
    var onPower: ((KeyPower) -> Void)?
    private func publish(_ power:KeyPower) {
        if needsAccess != (power == .permission) { needsAccess = power == .permission }
        onPower?(power)
    }
    func ping(autoLoad:Bool = true) {
        guard !polling,busy == nil else {return}
        polling=true
        queue.async { [self] in
            let result=Result {try VLink.connect().battery()}
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.polling=false
                guard self.busy == nil else {return}
                switch result {
                case .success(let b):
                    if self.battery != b {self.battery=b}
                    self.publish(.value(b))
                    if autoLoad && !self.online && !self.hasChanges {self.load()}
                case .failure(let error):
                    self.publish(KeyPower(error))
                    self.battery=nil
                    if self.online {
                        self.online=false
                        self.notice("键盘未响应。请按 Shift 唤醒后刷新。",issue:true)
                    }
                }
            }
        }
    }
    func load() {
        guard busy == nil else {return}
        busy="正在读取键盘设置…"
        queue.async { [self] in
            let result=Result { try VLink.connect().snapshot() }
            DispatchQueue.main.async { [weak self] in self?.finish(result,applied:nil) }
        }
    }
    func apply() {
        guard canEdit,let old=base,var target=base,let d=draft,changed(page) else {return}
        let p=page
        target.replace(p,from:d)
        do {try target.validateEdit(from:old,page:p)} catch { notice(error.localizedDescription,issue:true);return }
        let wanted=target
        writing=true; busy="正在核对并备份键盘设置…"
        queue.async { [self] in
            let result=Result {
                let device=try VLink.connect()
                return try device.apply(wanted,base:old,page:p,backup:{ snapshot in
                    let url=try Archive.directory().appendingPathComponent("VXE75-\(Int(Date().timeIntervalSince1970*1000)).json")
                    try snapshot.save(url)
                    guard try VProfile.load(url) == snapshot else {throw MouseError("备份校验失败，已停止写入。")}
                }, onWriting:{
                    DispatchQueue.main.async { [weak self] in self?.busy="正在写入并从键盘回读…"}
                })
            }
            DispatchQueue.main.async { [weak self] in self?.finish(result,applied:p)}
        }
    }
    private func finish(_ result:Result<(VProfile,VBattery?),Error>,applied:BoardPage?) {
        busy=nil; writing=false
        switch result {
        case .success(let pair):
            online=true; battery=pair.1
            publish(pair.1.map(KeyPower.value) ?? .unknown)
            if let applied, var d=draft {
                lastBackup=base
                d.replace(applied,from:pair.0); draft=d
                notice("已写入并回读确认")
            } else {
                if base == nil { selection=VKey.editable.first(where:{pair.0.key($0) != pair.0.key($0,original:true)}) ?? 0 }
                draft=pair.0; notice(pair.0.version=="0108" ? "已从键盘读取设置" : "当前版本仅支持读取设置。保存配置需要键盘固件版本为 0108。")
            }
            base=pair.0
        case .failure(let error):
            online=false; battery=nil
            publish(KeyPower(error))
            notice(error.localizedDescription + (applied == nil ? "" : " 请刷新核对。"),issue:true)
        }
    }
    func export() {
        guard let base else {return}
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.json];panel.nameFieldStringValue="VXE75 配置.json"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {try base.save(url);notice("已导出键盘中的设置")} catch {notice(error.localizedDescription,issue:true)}
    }
    func restoreLast() {if let lastBackup {stage(lastBackup)}}
    func importPage() {
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.json];panel.allowsMultipleSelection=false
        panel.message="载入 VXE75 的\(page.rawValue)，应用后才会写入键盘。"
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {stage(try VProfile.load(url))} catch { notice("无法载入 VXE75 备份。",issue:true) }
    }
    private func stage(_ backup:VProfile) {
        guard canEdit,let old=base,backup.info == old.info,backup.factory == old.factory else {notice("键盘型号或固件不匹配。",issue:true);return}
        var target=old;target.replace(page,from:backup)
        do {try target.validateEdit(from:old,page:page)} catch {notice(error.localizedDescription,issue:true);return}
        edit { $0.replace(page,from:backup) }
        notice(changed(page) ? "备份已载入，应用后生效" : "备份与键盘一致")
    }
    var changes:[String] {
        guard let b=base,let d=draft else {return []}
        if page == .layout {
            return pendingKeys.map {
                "\(b.key($0,original:true).label)　\(b.key($0).label) → \(d.key($0).label)"
            }
        }
        var result=[String]()
        if d.effect != b.effect || d.settings[1] != b.settings[1] {result.append("背光　\(b.effectName) → \(d.effectName)")}
        if d.settings[2] != b.settings[2] {result.append("亮度　\(b.settings[2]) → \(d.settings[2])")}
        if d.settings[3] != b.settings[3] {result.append("速度　\(4-Int(b.settings[3])) → \(4-Int(d.settings[3]))")}
        if d.settings[5...8] != b.settings[5...8] {result.append("颜色　\(b.settings[5]==1 ? "多彩" : b.colorHex) → \(d.settings[5]==1 ? "多彩" : d.colorHex)")}
        if d.sleep != b.sleep {result.append("休眠　\(VProfile.sleepLabel(b.sleep)) → \(VProfile.sleepLabel(d.sleep))")}
        return result
    }
}
