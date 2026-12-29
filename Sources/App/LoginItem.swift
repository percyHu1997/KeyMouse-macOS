import AppKit
import ServiceManagement

enum LoginItem {
    // The OS supplies this event for a login launch. Inspect the reason
    // separately from registration: a manual launch still opens the editor.
    static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        let reason = event.paramDescriptor(forKeyword: keyAEPropData)
        return reason?.enumCodeValue == keyAELaunchedAsLogInItem ||
               reason?.typeCodeValue == keyAELaunchedAsLogInItem ||
               event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem)?.booleanValue == true
    }

    static var status: SMAppService.Status { SMAppService.mainApp.status }

    // The only callers are explicit user interactions with the two controls.
    @MainActor static func setEnabled(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            switch (enabled, service.status) {
            case (true, .requiresApproval):
                SMAppService.openSystemSettingsLoginItems()
                return
            case (true, .enabled), (false, .notRegistered): return
            case (true, _): try service.register()
            case (false, _): try service.unregister()
            }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法更改登录启动设置"
            alert.informativeText = "请确认“键鼠设置”已放在应用程序文件夹中。\n" + error.localizedDescription
            alert.addButton(withTitle:"打开登录项设置")
            alert.addButton(withTitle:"取消")
            if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}
