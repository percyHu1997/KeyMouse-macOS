import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class OfficeViewModel: ObservableObject {
    typealias Fetch = @Sendable (SettingPage, Progress) throws -> DevicePage

    @Published private var alternate: [Bool: Bool] = [:]
    @Published private(set) var busy: String?
    @Published private(set) var message = ""
    @Published var invalidDPI: [Int: String] = [:]
    @Published private var unverified = Set<SettingPage>()
    @Published private(set) var failed = false
    @Published private(set) var drafts: [SettingPage: SettingImage] = [:]
    private(set) var base: [SettingPage: DevicePage] = [:]
    var access: () -> Void = {}

    private var visible: SettingPage?
    private var reading: Progress?
    private(set) var writing = false
    private let fetch: Fetch

    @Published var status = OfficeStatus() {
        didSet {
            if let visible, !available(visible) { reading?.cancel() }
            for page in SettingPage.allCases where !available(page) {
                if changed(page) {
                    unverified.insert(page)
                } else if drafts[page] != nil {
                    revertCache(page)
                }
            }
        }
    }

    private func revertCache(_ page: SettingPage) {
        base[page] = nil
        unverified.remove(page)
        drafts[page] = nil
    }

    private func available(_ page: SettingPage) -> Bool {
        let code = page.device == .aj199 ? status.mouse : status.board
        return code != OfficeStatus.absent && code != OfficeStatus.denied
    }

    init(fetch: @escaping Fetch = { page, progress in
        try OfficeSession.connect(page.device) { try $0.read(page, cancelled: { progress.isCancelled }) }
    }) { self.fetch = fetch }

    // Only the visible, uncached page needs a read. Never cancel a write.
    func show(_ page: SettingPage?) {
        guard !writing else { return }
        if page != visible {
            reading?.cancel()
            failed = false
            message = ""
        }
        visible = page
        if let page, available(page), drafts[page] == nil, busy == nil {
            reload(page)
        }
    }

    func switchDevice(keyboard: Bool) {
        guard !writing, status.both(keyboard) else { return }
        alternate[keyboard, default: false].toggle()
    }

    func showNew(_ keyboard: Bool) -> Bool {
        !status.both(keyboard) || alternate[keyboard, default: false]
    }

    var dirty: Bool { SettingPage.allCases.contains { changed($0) } }

    func changed(_ page: SettingPage) -> Bool {
        (page == .dpi && !invalidDPI.isEmpty) || drafts[page] != base[page]?.image
    }

    func requiresRead(_ page: SettingPage) -> Bool { unverified.contains(page) }

    func canApply(_ page: SettingPage) -> Bool {
        busy == nil && available(page) && !requiresRead(page) && changed(page)
            && (page != .dpi || invalidDPI.isEmpty) && base[page] != nil && drafts[page] != nil
    }

    func edit(_ image: SettingImage) {
        guard busy == nil, let baseline = base[image.page],
              image.bytes.count == baseline.image.bytes.count else { return }
        drafts[image.page] = image
        message = ""
        failed = false
    }

    func revert(_ page: SettingPage) {
        guard busy == nil else { return }
        if page == .dpi { invalidDPI.removeAll() }
        message = ""
        failed = false
        if requiresRead(page) {
            revertCache(page)
            if visible == page { show(page) }
        } else {
            drafts[page] = base[page]?.image
        }
    }

    // A confirmed refresh only replaces the draft after a successful read.
    func reload(_ page: SettingPage, replacingDraft: Bool = false) {
        guard replacingDraft || !changed(page) else { return }
        start(page, apply: false)
    }

    func stage(_ page: SettingPage) {
        guard !requiresRead(page), let current = base[page] else { return }
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.json]
        picker.directoryURL = try? Archive.directory()
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) < 65536 else {
                throw MouseError("备份文件过大。")
            }
            let saved = try JSONDecoder().decode(SettingImage.self, from: Data(contentsOf: url))
            _ = try saved.changes(from: current.image)
            guard base[page] == current, !changed(page), !requiresRead(page) else {
                throw MouseError("设备已变化，请重新读取。")
            }
            edit(saved)
            message = "已载入备份，点击应用后才会写入。"
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }

    func apply(_ page: SettingPage) {
        guard canApply(page) else { return }
        start(page, apply: true)
    }

    private func start(_ page: SettingPage, apply: Bool) {
        guard busy == nil, available(page) else { return }
        let old = base[page], target = drafts[page]
        if apply {
            guard let old, let target, changed(page) else { return }
            do {
                _ = try target.changes(from: old.image)
            } catch {
                failed = true
                message = error.localizedDescription
                return
            }
            let alert = NSAlert()
            let deviceName = page.device == .aj199 ? "AJ199" : "75V5"
            alert.messageText = "应用到\(deviceName) 的\(page.title)？"
            let summary = "此为实验性写入。将先保存备份，再写入并回读。请保持设备唤醒，期间不要拔出接收器。"
            let detail = page == .keys ? "键位表分 9 包发送，中断可能导致部分键位改变。" : ""
            alert.informativeText = summary + detail
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "应用")
            guard alert.runModal() == .alertSecondButtonReturn,
                  canApply(page), base[page] == old, drafts[page] == target else { return }
        }
        message = ""
        failed = false
        let progress = Progress(totalUnitCount: 1)
        reading = apply ? nil : progress
        writing = apply
        busy = apply ? "正在核对、备份并应用…" : "正在读取\(page.title)…"
        DispatchQueue.global(qos: .userInitiated).async { [fetch] in
            let result = Result { () throws -> DevicePage in
                if !apply { return try fetch(page, progress) }
                guard let old, let target else { throw MouseError("请重新读取设置。") }
                return try OfficeSession.connect(page.device) { link in
                    try link.apply(target, base: old) { image in
                        let file = "\(page.device)-\(page.rawValue)-\(Int(Date().timeIntervalSince1970 * 1000)).json"
                        let url = try Archive.directory().appendingPathComponent(file)
                        let bytes = try JSONEncoder().encode(image)
                        try bytes.write(to: url, options: .atomic)
                        guard try Data(contentsOf: url) == bytes else { throw MouseError("无法确认备份。") }
                    }
                }
            }
            DispatchQueue.main.async {
                self.reading = nil
                self.writing = false
                self.busy = nil
                if !apply && progress.isCancelled {
                    self.show(self.visible)
                    return
                }
                self.finish(result, for: page, applying: apply)
            }
        }
    }
}

extension OfficeViewModel {
    func finish(_ result: Result<DevicePage, Error>, for page: SettingPage, applying: Bool) {
        guard available(page) else { return }
        switch result {
        case .success(let snapshot):
            if page == .dpi { invalidDPI.removeAll() }
            unverified.remove(page)
            base[page] = snapshot
            drafts[page] = snapshot.image
            failed = false
            message = applying ? "已应用并回读确认" : ""
        case .failure(let error):
            failed = true
            message = error.localizedDescription
            if changed(page) {
                // A failed transport may have committed only part of a write.
                // Keep the user's edits for comparison but never replay them.
                unverified.insert(page)
                message += applying ? " 草稿已保留，请重新读取并核对备份。" : " 已保留草稿。"
            } else {
                revertCache(page)
            }
        }
    }

    // Only fill missing sidebar values after the foreground read. Switching
    // pages or receiving an edit must never overwrite the active draft.
    func loadMetrics(for page: SettingPage) async {
        guard !requiresRead(page), let source = base[page], !Task.isCancelled else { return }
        let targets: [SettingPage] = page.device == .yc300 ? [.lighting, .sideLight] : [.dpi]
        for target in targets where drafts[target] == nil {
            guard !Task.isCancelled, visible == page, busy == nil, available(page) else { return }
            let token = Progress(totalUnitCount: 1)
            let snapshot = await withTaskCancellationHandler {
                await Task.detached(priority: .utility) { [fetch] in
                    try? fetch(target, token)
                }.value
            } onCancel: { token.cancel() }
            guard !Task.isCancelled, visible == page, busy == nil, available(page),
                  base[page] == source else { return }
            if let snapshot, snapshot.receiver == source.receiver, snapshot.image.page == target,
               drafts[target] == nil
            {
                base[target] = snapshot
                drafts[target] = snapshot.image
            }
        }
    }

    func export(_ page: SettingPage) {
        guard let image = drafts[page], page != .dpi || invalidDPI.isEmpty else { return }
        let picker = NSSavePanel()
        picker.allowedContentTypes = [.json]
        picker.nameFieldStringValue = "\(page.device == .yc300 ? "75V5" : "AJ199")-\(page.title).json"
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            try JSONEncoder().encode(image).write(to: url, options: .atomic)
            failed = false
            message = "已导出当前页的\(page.title)"
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }
}
