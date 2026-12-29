import AppKit

extension Check {
    static func checkLogin() {
        func event(_ id:AEEventID) -> NSAppleEventDescriptor {
            NSAppleEventDescriptor(eventClass:kCoreEventClass,eventID:id,targetDescriptor:nil,
                                   returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        }
        check(!LoginItem.isLogin(nil))
        let open=event(kAEOpenApplication)
        check(!LoginItem.isLogin(open))
        open.setParam(NSAppleEventDescriptor(enumCode:keyAELaunchedAsLogInItem),forKeyword:keyAEPropData)
        check(LoginItem.isLogin(open))
        let other=event(kAEReopenApplication)
        other.setParam(NSAppleEventDescriptor(enumCode:keyAELaunchedAsLogInItem),forKeyword:keyAEPropData)
        check(!LoginItem.isLogin(other))
        let flag=event(kAEOpenApplication)
        flag.setParam(NSAppleEventDescriptor(boolean:true),forKeyword:keyAELaunchedAsLogInItem)
        check(LoginItem.isLogin(flag))
        flag.setParam(NSAppleEventDescriptor(boolean:false),forKeyword:keyAELaunchedAsLogInItem)
        check(!LoginItem.isLogin(flag))
    }
}
