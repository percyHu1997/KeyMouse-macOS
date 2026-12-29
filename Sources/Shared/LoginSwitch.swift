import SwiftUI
import ServiceManagement

struct LoginSwitch: View {
    @State private var status = LoginItem.status

    var body: some View {
        HStack {
            Image(systemName:"power").foregroundStyle(Color.mint).font(.system(size:16)).frame(width:24)
            Text("登录时启动").opacity(0.8)
            Spacer()
            if status == .requiresApproval {
                Button("去批准") { LoginItem.setEnabled(true) }
                    .buttonStyle(.plain).foregroundStyle(Color.mint)
            } else {
                Toggle("登录时启动",isOn:Binding(
                    get: { status == .enabled },
                    set: { on in
                        LoginItem.setEnabled(on)
                        status = LoginItem.status
                    }
                )).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Color.mint)
                    .environment(\.colorScheme,.dark)
            }
        }
        .help("登录 Mac 时只显示菜单栏电量，不打开设置窗口。")
        .onAppear { status = LoginItem.status }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            status = LoginItem.status
        }
        .onReceive(NotificationCenter.default.publisher(for:.loginItemChanged)) { _ in
            status = LoginItem.status
        }
    }
}

extension Notification.Name {
    static let loginItemChanged = Notification.Name("KeyMouse.LoginItemChanged")
}
