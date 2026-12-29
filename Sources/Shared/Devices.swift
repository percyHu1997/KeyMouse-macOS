import SwiftUI

struct UtilityView: View {
    let mouse: Controller
    let board: BoardModel
    @AppStorage("showVXE75") private var keyboard=false
    var body: some View {
        SwiftUI.Group {
            if keyboard { BoardView(model:board,keyboard:$keyboard) }
            else { MainView(keyboard:$keyboard,model:mouse) }
        }.frame(width:796,height:558).ignoresSafeArea()
    }
}

struct DevicePicker: View {
    @Binding var keyboard: Bool
    var body: some View {
        HStack(spacing:2) {
            choice(false,"鼠标","computermouse")
            choice(true,"键盘","keyboard")
        }.padding(3).background(Color.black.opacity(0.23),in:RoundedRectangle(cornerRadius:10))
    }
    private func choice(_ selected:Bool,_ title:String,_ symbol:String) -> some View {
        Button {keyboard=selected} label: {
            HStack(spacing:6) {
                Image(systemName:symbol)
                Text(title)
            }.font(.system(size:12,weight:.semibold))
                .foregroundStyle(keyboard == selected ? .white : .white.opacity(0.66))
                .frame(maxWidth:.infinity).frame(height:27)
                .background(.white.opacity(keyboard == selected ? 0.16 : 0),in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(keyboard == selected ? .isSelected : [])
    }
}

enum BoardGeometry {
    static func width(_ i:Int) -> CGFloat {
        switch i {
        case 28:return 2
        case 30,43:return 1.5
        case 45:return 1.75
        case 58,60:return 2.25
        case 72:return 1.75
        case 75,76,77,84,85:return 1.25
        case 81:return 6.25
        default:return 1
        }
    }
    static func gap(_ i:Int) -> CGFloat {
        if [1,5,9,14,87].contains(i) {return 0.5}
        return 0
    }
    static func rect(_ i:Int,unit:CGFloat,step:CGFloat,inset:CGFloat) -> CGRect {
        let row = i/15
        let prior = VKey.rows[row].prefix { $0 != i }
        let start = prior.reduce(CGFloat(0)){$0 + width($1) + gap($1)} + gap(i)
        return CGRect(x:start*unit+inset,y:CGFloat(row)*step+inset+(row==0 ? 0 : 0.17*step),
                      width:width(i)*unit-2*inset,height:step-2*inset)
    }
}

private struct KeyboardArt: View {
    let profile: VProfile?
    let selected: Int?
    var body: some View {
        Canvas { context,size in
            let caseRect = CGRect(origin:.zero,size:size)
            func fill(_ rect:CGRect,_ radius:CGFloat,_ from:Color,_ to:Color) {
                let shape=Path(roundedRect:rect,cornerRadius:radius)
                context.fill(shape,with:.linearGradient(Gradient(colors:[from,to]),
                    startPoint:CGPoint(x:0,y:rect.minY),endPoint:CGPoint(x:0,y:rect.maxY)))
            }
            fill(caseRect.offsetBy(dx:0,dy:3),6,Color(rgb:0x8b92b2),Color(rgb:0x565e79))
            fill(caseRect,6,Color(rgb:0xd5daed),Color(rgb:0x949bb5))
            fill(caseRect.insetBy(dx:3.5,dy:3.5),3,Color(rgb:0x38394e),Color(rgb:0x44475c))
            let u=(size.width-8)/16, h=(size.height-8)/6.17
            for i in VKey.positions {
                let r=BoardGeometry.rect(i,unit:u,step:h,inset:0.65).offsetBy(dx:4,dy:4)
                let special=[0,14,73,87,88,89].contains(i)
                let border=[28,30,43,45,58,60,72,75,76,77,84,85].contains(i)
                let base:Color = special ? Color(rgb:0x858de6) : border ? Color(rgb:0xc4cbe1) : Color(rgb:0xf8f9ff)
                var color = base
                if let p=profile,p.effect != 0 && p.hasColor {
                    let tint = p.settings[5]==1 ? Color(hue:r.midX/size.width,saturation:0.75,brightness:1) :
                        Color(red:Double(p.settings[6])/255,green:Double(p.settings[7])/255,blue:Double(p.settings[8])/255)
                    if i == 0 || i == 81 || special {color=tint}
                }
                if selected == i {color = .mint}
                fill(r,1.6,color,Color(rgb:0x747e9d))
                let cap=r.insetBy(dx:0.6,dy:1).offsetBy(dx:0,dy:-0.7)
                fill(cap,1.3,selected == i ? Color.mint : color,color)
                if i != 81 {
                    fill(CGRect(x:cap.minX+1.6,y:cap.minY+1.8,width:min(cap.width/3,3),height:1.15),0.4,Color.black.opacity(0.24),Color.black.opacity(0.12))
                }
            }
        }.frame(width:197,height:83).rotationEffect(.degrees(-7))
            .shadow(color:.black.opacity(0.4),radius:12,y:12).accessibilityHidden(true)
    }
}

struct BoardPanel: View {
    @ObservedObject var model:BoardModel
    @Binding var keyboard:Bool
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            DevicePicker(keyboard:$keyboard).disabled(model.writing).padding(.bottom,17)
            Text("V G N").font(.system(size:12,weight:.bold,design:.rounded)).foregroundStyle(Color.mint)
            Text("VXE75").font(.system(size:29,weight:.bold,design:.rounded)).padding(.top,4)
            HStack(spacing:7) {
                Circle().fill(model.online ? Color.mint : Color.orange).frame(width:7,height:7)
                Text(model.online ? "已连接" : (model.busy == nil ? "未连接" : "连接中"))
                Text("·").opacity(0.5)
                Text("2.4 GHz")
            }.font(.system(size:12,weight:.medium)).foregroundStyle(Color.white.opacity(0.82)).padding(.top,8)
            Spacer()
            KeyboardArt(profile:model.draft,selected:model.page == .layout ? model.selection : nil)
                .frame(width:188,height:151)
                .background(RadialGradient(colors:[Color(rgb:0x565b87).opacity(0.65),.clear],center:.center,startRadius:15,endRadius:75))
            Spacer()
            VStack(spacing:10) {
                row(symbol,"电量",model.battery?.text ?? "—")
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                row("lightbulb","背光",model.base?.effectName ?? "—")
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                row("cpu","固件",model.base?.version ?? "—")
                Rectangle().fill(.white.opacity(0.14)).frame(height:1)
                LoginSwitch()
            }.font(.system(size:14))
        }.padding(.horizontal,25).padding(.top,37).padding(.bottom,23)
            .frame(width:238).foregroundStyle(.white)
            .background(LinearGradient(colors:[Color(rgb:0x202639),Color(rgb:0x141828)],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
    private func row(_ icon:String,_ name:String,_ value:String) -> some View {
        HStack {
            Image(systemName:icon).foregroundStyle(Color.mint).font(.system(size:16)).frame(width:24)
            Text(name).opacity(0.8)
            Spacer()
            Text(model.online ? value : "—").fontWeight(.semibold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
    }
    private var symbol:String {
        if model.battery?.charging == true {return "battery.100percent.bolt"}
        let n=model.battery?.percent ?? 0
        return "battery.\(n>85 ? 100 : n>60 ? 75 : n>35 ? 50 : n>12 ? 25 : 0)percent"
    }
}
