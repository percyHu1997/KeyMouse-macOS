import AppKit
import SwiftUI

@main
@MainActor
final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let office = OfficeViewModel()
    private var officeBytes:[UInt8]?
    private var window: NSWindow!
    private var model: Controller!
    private let board = BoardModel()
    private var guide: AccessGuide?
    private var restarting = false
    private let accessBuild = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
    static func main() {
        if ProcessInfo.processInfo.arguments.contains("--check-office") {
            OfficeSession.diagnose()
            return
        }
        let app = NSApplication.shared
        let isEditor = ProcessInfo.processInfo.arguments.contains("--settings-window")
        let delegate:NSApplicationDelegate = isEditor ? Application() : MenuAgent()
        app.setActivationPolicy(isEditor ? .regular : .accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        model = Controller(live:false)
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:796,height:558),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "键鼠设置"
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.delegate = self
        let host = NSHostingView(rootView:UtilityView(mouse:model,board:board,office:office))
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(NSSize(width:796,height:558))
        window.center()
        signal(SIGPIPE,SIG_IGN)
        office.access = { [weak self] in self?.openGuide() }
        board.showAccess = { [weak self] in self?.openGuide() }
        board.onPower = { [weak self] power in
            Self.emit(power.code)
            guard let self else {return}
            if power == .permission {
                if UserDefaults.standard.string(forKey:"accessGuideBuild") != self.accessBuild,
                   self.window.isVisible, !self.model.writing && !self.board.writing {
                    self.openGuide()
                }
            } else if case .value = power {
                self.guide?.close()
                self.guide=nil
            }
        }
        FileHandle.standardInput.readabilityHandler = { [weak self] source in
            let data=source.availableData
            if data.isEmpty { source.readabilityHandler=nil }
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                if data.isEmpty { NSApp.terminate(nil); return }
                for byte in data {
                    if var bytes = self.officeBytes {
                        bytes.append(byte)
                        if bytes.count == 3 {
                            self.office.status = OfficeStatus(mouse:bytes[0],board:bytes[1],home:bytes[2])
                            self.officeBytes = nil
                        } else { self.officeBytes = bytes }
                        continue
                    }
                    switch WindowCommand(rawValue:byte) {
                    case .office: self.officeBytes = []
                    case .show: self.present()
                    case .refresh:
                        self.board.ping(autoLoad:NSApp.isActive && UserDefaults.standard.bool(forKey:"showVXE75"))
                    case .quit: NSApp.terminate(nil)
                    case .access: self.openGuide()
                    case .loginChanged: NotificationCenter.default.post(name:.loginItemChanged,object:nil)
                    case nil: break
                    }
                }
            }
        }
        if !UserDefaults.standard.bool(forKey:"showVXE75") {board.ping(autoLoad:false)}
        present()
    }
    private func openGuide() {
        UserDefaults.standard.set(accessBuild,forKey:"accessGuideBuild")
        if guide == nil {
            guide = AccessGuide()
            guide?.restart = { [weak self] in
                guard let self else {return}
                self.guide?.orderOut(nil)
                self.present()
                guard self.allowExit() else {return}
                self.restarting=true
                NSApp.terminate(nil)
            }
        }
        guide?.show(beside:window.screen)
    }
    private static func emit(_ event:UInt8) {
        try? FileHandle.standardOutput.write(contentsOf:Data([event]))
    }
    private func present() {
        NSApp.unhide(nil)
        if window.isMiniaturized {window.deminiaturize(nil)}
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        present()
        return true
    }
    private var returningToMenu = false
    func windowShouldClose(_ sender: NSWindow) -> Bool { allowExit() }
    func windowWillClose(_ notification: Notification) {
        returningToMenu = true
        DispatchQueue.main.async {NSApp.terminate(nil)}
    }
    func applicationWillTerminate(_ notification: Notification) {
        if !returningToMenu { Self.emit(restarting ? restartBoth : quitBoth) }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        allowExit() ? .terminateNow : .terminateCancel
    }
    private var exitConfirmed = false
    private func allowExit() -> Bool {
        if model.writing || board.writing || office.writing { NSSound.beep(); return false }
        guard !exitConfirmed, office.dirty || board.hasChanges || Group.allCases.contains(where: { model.changed($0) }) else { return true }
        let alert = NSAlert()
        alert.messageText = "放弃未应用的修改？"
        alert.informativeText = "关闭后，鼠标和键盘都保留上次写入的设置。"
        alert.addButton(withTitle:"继续编辑")
        alert.addButton(withTitle:"放弃修改")
        exitConfirmed = alert.runModal() == .alertSecondButtonReturn
        return exitConfirmed
    }
    private func configureMenu() {
        let bar = NSMenu()
        func menu(_ name: String)->NSMenu {
            let item = NSMenuItem(); bar.addItem(item); let sub = NSMenu(title:name); item.submenu = sub; return sub
        }
        let app = menu("键鼠设置")
        app.addItem(withTitle:"关于 键鼠设置",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator())
        app.addItem(withTitle:"隐藏 键鼠设置",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出 键鼠设置",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = menu("编辑")
        for (label,selector,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:label,action:Selector(selector),keyEquivalent:key)
        }
        let win = menu("窗口")
        win.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        win.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu = bar
    }
}
