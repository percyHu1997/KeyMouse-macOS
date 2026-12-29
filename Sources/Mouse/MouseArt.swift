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
    private static let image: NSImage? = {
        guard let url = Bundle.main.url(forResource:"porcelain",withExtension:"png",subdirectory:"Mouse") else { return nil }
        return NSImage(contentsOf:url)
    }()
    private static let buttons: [CGPoint] = [
        CGPoint(x:317,y:355),CGPoint(x:705,y:355),CGPoint(x:514,y:332),
        CGPoint(x:166,y:619),CGPoint(x:179,y:829),CGPoint(x:515,y:553)
    ]
    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width/710, proxy.size.height/1376)
            let dx = proxy.size.width/2 - 507*scale
            let dy = proxy.size.height/2 - 775*scale
            if let image = Self.image {
                Image(nsImage:image)
                    .renderingMode(.original).resizable().interpolation(.high)
                    .frame(width:1024*scale,height:1536*scale)
                    .shadow(color:.black.opacity(0.34),radius:10,y:8)
                    .position(x:dx+512*scale,y:dy+768*scale)
            }
            if let i = selected, Self.buttons.indices.contains(i) {
                let p = Self.buttons[i]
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
        VStack(alignment:.leading,spacing:0) {
            DevicePicker(keyboard:$keyboard).disabled(blockSwitch).padding(.bottom,17)
            Text("D E L U X").font(.system(size:12,weight:.bold,design:.rounded)).foregroundStyle(Color.mint)
            Text("M600 Pro").font(.system(size:29,weight:.bold,design:.rounded)).padding(.top,4)
            HStack(spacing:7) {
                Circle().fill(model.status.online ? Color.mint : Color.orange).frame(width:7,height:7)
                Text(model.status.label)
                Text("·").opacity(0.5)
                Text("2.4 GHz").monospacedDigit()
            }.font(.system(size:12,weight:.medium)).foregroundStyle(Color.white.opacity(0.82)).padding(.top,8)
            Spacer()
            MouseArt(selected:model.page == .keys ? model.focusedButton : nil)
                .frame(width:174,height:194).frame(maxWidth:.infinity)
                .background(RadialGradient(colors:[Color(rgb:0x494f76).opacity(0.6),.clear],center:.center,startRadius:35,endRadius:94))
            if model.page == .keys, let i = model.focusedButton {
                Text(Report.labels[i]).font(.system(size:12,weight:.medium)).foregroundStyle(Color.mint).frame(maxWidth:.infinity).frame(height:25)
            } else { Color.clear.frame(height:25) }
            Spacer()
            VStack(spacing:10) {
                HStack {
                    Image(systemName:batterySymbol).foregroundStyle(Color.mint).font(.system(size:16)).frame(width:24)
                    Text("电量").opacity(0.8)
                    Spacer()
                    Text(model.status.online ? (model.lastBattery?.text ?? "—") : "—").fontWeight(.semibold).monospacedDigit()
                }
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                HStack {
                    Image(systemName:"scope").foregroundStyle(Color.mint).font(.system(size:16)).frame(width:24)
                    Text("当前 DPI").opacity(0.8)
                    Spacer()
                    if model.status.online, !model.locked, let d = model.hardware[.dpi] {
                        Text(String(d.dpi(d.active))).fontWeight(.semibold).monospacedDigit()
                    } else { Text("—") }
                }
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                HStack {
                    Image(systemName:"waveform.path.ecg").foregroundStyle(Color.mint).font(.system(size:16)).frame(width:24)
                    Text("回报率").opacity(0.8)
                    Spacer()
                    if model.status.online, let hz = model.pollingHz {
                        Text("\(hz) Hz").fontWeight(.semibold).monospacedDigit()
                    } else { Text("—") }
                }.help("短按鼠标底部的小圆键切换回报率。这里仅显示读数。")
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                LoginSwitch()
            }.font(.system(size:14))
        }
        .padding(.horizontal,25).padding(.top,37).padding(.bottom,23)
        .frame(width:238).foregroundStyle(.white)
        .background(LinearGradient(colors:[Color(rgb:0x202639),Color(rgb:0x141828)],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
    var batterySymbol: String {
        guard model.status.online, let b = model.lastBattery else {return "battery.0percent"}
        if b.state == 3 { return "battery.100percent.bolt" }
        let n = b.percent ?? 0
        return "battery.\(n > 85 ? 100 : n > 60 ? 75 : n > 35 ? 50 : n > 12 ? 25 : 0)percent"
    }
}
