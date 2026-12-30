import SwiftUI

extension Color {
    static let ink = Color(nsColor:NSColor(name:nil) { appearance in
        appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
            ? NSColor(srgbRed:0.56,green:0.63,blue:1,alpha:1)
            : NSColor(srgbRed:0.26,green:0.32,blue:0.86,alpha:1)
    })
    static let mint = Color(red:0.39,green:0.94,blue:0.76)
    init(rgb: Int) { self.init(red: Double((rgb>>16)&255)/255, green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255) }
}

// Anchors are in the supplied 1024 × 1536 PNG. Use the same fit transform
// for the image and its six markers. #6 is the button behind the wheel.
struct MouseArt: View {
    let selected: Int?
    var aj199 = false
    private static let perforated: NSImage? = {
        guard let url = Bundle.main.url(forResource:"aj199",withExtension:"png",subdirectory:"Mouse") else {return nil}
        return NSImage(contentsOf:url)
    }()
    private static let image: NSImage? = {
        guard let url = Bundle.main.url(forResource:"porcelain",withExtension:"png",subdirectory:"Mouse") else { return nil }
        return NSImage(contentsOf:url)
    }()
    // AJ199 slots 4 and 5 default to back and forward, respectively.
    private static let ajButtons: [CGPoint] = [
        CGPoint(x:317,y:355),CGPoint(x:705,y:355),CGPoint(x:514,y:326),
        CGPoint(x:164,y:830),CGPoint(x:164,y:610),CGPoint(x:514,y:604)
    ]
    private static let buttons: [CGPoint] = [
        CGPoint(x:317,y:355),CGPoint(x:705,y:355),CGPoint(x:514,y:332),
        CGPoint(x:166,y:619),CGPoint(x:179,y:829),CGPoint(x:515,y:553)
    ]
    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width/710, proxy.size.height/1376)
            let dx = proxy.size.width/2 - 507*scale
            let dy = proxy.size.height/2 - 775*scale
            if let image = aj199 ? Self.perforated : Self.image {
                Image(nsImage:image)
                    .renderingMode(.original).resizable().interpolation(.high)
                    .frame(width:1024*scale,height:1536*scale)
                    .shadow(color:.black.opacity(0.34),radius:10,y:8)
                    .position(x:dx+512*scale,y:dy+768*scale)
            }
            if let i = selected, Self.buttons.indices.contains(i) {
                let p = aj199 ? Self.ajButtons[i] : Self.buttons[i]
                Text(String(i+1))
                    .font(.system(size:12,weight:.bold,design:.rounded))
                    .foregroundStyle(.white).frame(width:22,height:22)
                    .background(Color(rgb:0x474ee4),in:Circle())
                    .overlay(Circle().stroke(Color.white,lineWidth:1.5))
                    .shadow(color:Color.black.opacity(0.26),radius:3,y:2)
                    .position(x:dx+p.x*scale,y:dy+p.y*scale)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct DevicePanel: View {
    @ObservedObject var model: Controller
    @Binding var keyboard: Bool
    let blockSwitch: Bool
    var body: some View {
        let dpi = model.hardware[.dpi].map {String($0.dpi($0.active))} ?? "—"
        let rate = model.pollingHz.map {"\($0) Hz"} ?? "—"
        return DeviceSidebar(keyboard:$keyboard,blocked:blockSwitch,brand:"D E L U X",name:"M600 Pro",
                      connected:model.status.online,status:model.status.label,
                      battery:model.status.online ? .mouse(model.lastBattery) : .unknown,
                      second:DeviceMetric("scope","当前 DPI",model.status.online && !model.locked ? dpi : "—"),
                      third:DeviceMetric("waveform.path.ecg","回报率",model.status.online ? rate : "—",
                                         help:"短按鼠标底部的小圆键切换回报率。这里仅显示读数。")) {
            MouseArt(selected:model.page == .keys ? model.focusedButton : nil)
                .frame(width:174,height:194).frame(maxWidth:.infinity)
                .background(RadialGradient(colors:[Color(rgb:0x494f76).opacity(0.6),.clear],center:.center,startRadius:35,endRadius:94))
            if model.page == .keys, let i = model.focusedButton {
                Text(Report.labels[i]).font(.system(size:12,weight:.medium)).foregroundStyle(Color.mint).frame(maxWidth:.infinity).frame(height:25)
            } else { Color.clear.frame(height:25) }
        }
    }
}
