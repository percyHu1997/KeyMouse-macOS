import Foundation

// Only a battery reading crosses the private pipe from the settings window.
// One byte per event makes partial reads and coalesced events unambiguous.
enum KeyPower: Equatable {
    case value(VBattery), unknown, permission
    init(_ error: Error) {
        self = error is KeyboardAccessError ? .permission : .unknown
    }
    var code: UInt8 {
        switch self {
        case .value(let power): return UInt8(power.percent + (power.charging ? 101 : 0))
        case .unknown: return 202
        case .permission: return 203
        }
    }
    init?(code: UInt8) {
        if code == 202 {self = .unknown}
        else if code == 203 {self = .permission}
        else if code < 202, let b = VBattery([code % 101, code >= 101 ? 2 : 0]) {self = .value(b)}
        else {return nil}
    }
}

struct KeyboardAccessError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum WindowCommand: UInt8 { case show = 1, refresh, quit, access, loginChanged, office }
let quitBoth: UInt8 = 255
let restartBoth: UInt8 = 254

struct MenuLevel: Equatable {
    let percent: Int?
    let charging: Bool
    let detail: String
    static let unknown = MenuLevel(percent:nil,charging:false,detail:"未连接或已休眠")
    static let permission = MenuLevel(percent:nil,charging:false,detail:"需要输入监控权限")
    static func mouse(_ battery: Battery?) -> MenuLevel {
        guard let b = battery else {return .unknown}
        return MenuLevel(percent:b.percent,charging:b.state == 3,detail:b.text)
    }
    static func keyboard(_ power: KeyPower) -> MenuLevel {
        switch power {
        case .unknown: return .unknown
        case .permission: return .permission
        case .value(let b): return MenuLevel(percent:b.percent,charging:b.charging,detail:b.text)
        }
    }
}
