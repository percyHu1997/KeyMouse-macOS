import AppKit
import ServiceManagement

// The menu process never constructs a SwiftUI scene. The on-demand editor runs
// the same signed executable. Closing it also frees SwiftUI / image caches.
@MainActor
final class MenuAgent: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = OfficeMonitor()
    private var office = OfficeStatus()
    private func publishOffice() {
        try? commands?.write(contentsOf:Data([WindowCommand.office.rawValue,office.mouse,office.board,office.home]))
    }
    private var mouseName:String {office.mouse == OfficeStatus.absent ? "M600 Pro" : OfficeDevice.aj199.title}
    private var boardName:String {office.board == OfficeStatus.absent ? "VXE75" : office.boardName}
    private var currentMouse:MenuLevel {office.mouse == OfficeStatus.absent ? mouse : office.level(office.mouse)}
    private var currentBoard:MenuLevel {office.board == OfficeStatus.absent ? keyboard : office.level(office.board)}
    private var item: NSStatusItem!
    private var mouse: MenuLevel = .unknown
    private var keyboard: MenuLevel = .unknown
    private var receiver: Receiver?
    private var mouseTimer: Timer?
    private var keyboardTimer: Timer?
    private var reading = false
    private var openAfterReading = false
    private var editor: Process?
    private var commands: FileHandle?
    private var events: FileHandle?
    private var exiting = false
    private var restart = false
    private var wantsGuide = false

    private var startsInMenu = false
    func applicationWillFinishLaunching(_ notification: Notification) {
        startsInMenu = LoginItem.isLogin(NSAppleEventManager.shared().currentAppleEvent)
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        startsInMenu = startsInMenu || LoginItem.isLogin(NSAppleEventManager.shared().currentAppleEvent)
            || ProcessInfo.processInfo.arguments.contains("--menu-only")
        signal(SIGPIPE,SIG_IGN)
        item = NSStatusBar.system.statusItem(withLength:MenuIcon.size.width)
        monitor.changed = { [weak self] snapshot in
            self?.office = snapshot
            self?.redraw()
            self?.publishOffice()
        }
        monitor.start()
        item.autosaveName = "DeviceBattery"
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        redraw()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(woke),
            name:NSWorkspace.didWakeNotification,object:nil)
        watchMouse()
        if startsInMenu { pollKeyboard() } else { showWindow() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }
    private func redraw() {
        let text = "鼠标 \(mouseName)　\(currentMouse.detail)\n键盘 \(boardName)　\(currentBoard.detail)"
        item.button?.image = MenuIcon.image(currentMouse,currentBoard)
        item.button?.toolTip = text
        item.button?.setAccessibilityLabel(text)
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        var rows = [("computermouse",mouseName+"　"+currentMouse.detail)]
        if office.both(false) {rows.append(("computermouse","M600 Pro　"+mouse.detail))}
        rows.append(("keyboard",boardName+"　"+currentBoard.detail))
        if office.both(true) {rows.append(("keyboard","VXE75　"+keyboard.detail))}
        for (symbol, text) in rows {
            let row = menu.addItem(withTitle:text,action:nil,keyEquivalent:"")
            row.isEnabled = false
            row.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
        }
        menu.addItem(.separator())
        func action(_ title:String, _ selector:Selector) {
            menu.addItem(withTitle:title,action:selector,keyEquivalent:"").target=self
        }
        action("打开键鼠设置", #selector(showWindow))
        action("刷新电量", #selector(refresh))
        let status = LoginItem.status
        let login = menu.addItem(withTitle:status == .requiresApproval ? "登录时启动（待批准）…" : "登录时启动",
                                 action:#selector(toggleLogin),keyEquivalent:"")
        login.target = self
        login.state = status == .enabled ? .on : .off
        login.toolTip = "登录 Mac 时只显示菜单栏电量"
        if currentBoard == .permission || currentMouse == .permission || keyboard == .permission {
            action("打开输入监控设置…", #selector(inputSettings))
        }
        menu.addItem(.separator())
        action("退出键鼠设置", #selector(quit))
    }
    @MainActor @objc private func toggleLogin() {
        LoginItem.setEnabled(LoginItem.status != .enabled)
        if editor != nil { send(.loginChanged) }
    }
    @objc private func inputSettings() {
        if editor != nil {send(.access)}
        else { wantsGuide=true; showWindow() }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // The editor alone knows whether a write or a draft needs protecting.
        if editor != nil && !exiting {send(.quit); return .terminateCancel}
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) {
        keyboardTimer?.invalidate()
        mouseTimer?.invalidate()
        receiver = nil
        NSStatusBar.system.removeStatusItem(item)
    }
    @objc private func woke() {
        receiver = nil
        setMouse(.unknown)
        refresh()
    }
    @objc private func refresh() {
        monitor.scan(force:true)
        watchMouse()
        pollKeyboard()
    }
    private func setMouse(_ level:MenuLevel) {
        if mouse != level { mouse = level; redraw() }
    }
    // Passive HID status only. No mouse command, read loop or polling thread.
    private func watchMouse() {
        mouseTimer?.invalidate()
        if receiver?.present != true {
            receiver = try? Receiver.connect()
            receiver?.onStatus = { [weak self] in self?.mouseReport() }
        }
        mouseReport()
    }
    private func mouseReport() {
        guard let link=receiver, link.present else {
            setMouse(.unknown)
            laterMouse(10)
            return
        }
        setMouse(.mouse(link.awake ? link.battery : nil))
        if link.awake {
            if mouseTimer?.isValid == true { mouseTimer?.fireDate=Date(timeIntervalSinceNow:7.5) }
            else {laterMouse(7.5)}
        }
    }
    private func laterMouse(_ delay:TimeInterval) {
        mouseTimer?.invalidate()
        mouseTimer = Timer.scheduledTimer(withTimeInterval:delay,repeats:false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.watchMouse() }
        }
        mouseTimer?.tolerance = 1
    }
    private func updateKeyboard(_ power:KeyPower) {
        let level = MenuLevel.keyboard(power)
        if keyboard != level { keyboard = level; redraw() }
        // Checking a sleeping board is a single 0x1A request, never a settings session.
        scheduleKeyboard(power == .unknown ? 20 : 60)
    }
    private func scheduleKeyboard(_ delay:TimeInterval) {
        keyboardTimer?.invalidate()
        keyboardTimer = Timer.scheduledTimer(withTimeInterval:delay,repeats:false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.pollKeyboard() }
        }
        keyboardTimer?.tolerance = min(5,delay/10)
    }
    private func pollKeyboard() {
        guard !reading else {return}
        if editor != nil {
            // While the window exists, only its serial device queue may
            // issue keyboard requests. Recheck later if it is busy writing.
            scheduleKeyboard(60)
            send(.refresh)
            return
        }
        reading = true
        DispatchQueue.global(qos:.utility).async {
            let power:KeyPower
            do {power = .value(try VLink.connect().battery())}
            catch {power = KeyPower(error)}
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.reading = false
                self.updateKeyboard(power)
                if self.openAfterReading { self.openAfterReading = false; self.showWindow() }
            }
        }
    }
    private func send(_ command:WindowCommand) {
        try? commands?.write(contentsOf:Data([command.rawValue]))
    }
    @objc private func showWindow() {
        if editor != nil {send(.show); return}
        guard !reading else {openAfterReading = true; return}
        let process=Process(), input=Pipe(), output=Pipe()
        process.executableURL=Bundle.main.executableURL
        process.arguments=["--settings-window"]
        process.standardInput=input
        process.standardOutput=output
        do {
            try process.run()
        } catch {
            updateKeyboard(.unknown)
            let alert=NSAlert(error:error)
            alert.messageText="无法打开键鼠设置"
            alert.runModal()
            return
        }
        editor=process
        commands=input.fileHandleForWriting
        publishOffice()
        events=output.fileHandleForReading
        scheduleKeyboard(60)
        events?.readabilityHandler = { [weak self] source in
            let data=source.availableData
            if data.isEmpty {source.readabilityHandler=nil}
            DispatchQueue.main.async { [weak self] in
                guard let self, self.events === source else {return}
                if data.isEmpty {
                    self.commands=nil
                    self.events=nil
                    self.editor=nil
                    if self.restart {self.relaunch()}
                    else if self.exiting {NSApp.terminate(nil)}
                    else {self.pollKeyboard()}
                    return
                }
                for byte in data {
                    if byte == quitBoth { self.exiting=true }
                    else if byte == restartBoth {self.restart=true}
                    else if let power=KeyPower(code:byte) { self.updateKeyboard(power) }
                }
            }
        }
        if wantsGuide {wantsGuide=false; send(.access)}
    }
    private func relaunch() {
        keyboardTimer?.invalidate()
        let options=NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance=true
        NSWorkspace.shared.openApplication(at:Bundle.main.bundleURL,configuration:options) { [weak self] _,error in
            DispatchQueue.main.async { [weak self] in
                if let error {
                    self?.restart=false
                    self?.pollKeyboard()
                    NSAlert(error:error).runModal()
                } else {NSApp.terminate(nil)}
            }
        }
    }
}
