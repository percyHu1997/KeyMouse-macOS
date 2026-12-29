import SwiftUI

private struct BoardSettings: View {
    @ObservedObject var model:BoardModel
    let p: VProfile
    private var enabled:Bool {p.effect != 0}
    private let swatches=[0xff6668,0xffa345,0xffdb62,0x52dc92,0x3defff,0x487cff,0xbc74ff,0xffffff]
    private var chosenColor:Binding<Color> {
        Binding(get:{
            Color(.sRGB,red:Double(p.settings[6])/255,green:Double(p.settings[7])/255,blue:Double(p.settings[8])/255,opacity:1)
        },set:{ new in
            guard let c = NSColor(new).usingColorSpace(.sRGB) else {return}
            let rgb=[c.redComponent,c.greenComponent,c.blueComponent].map { UInt8(clamping:Int(($0*255).rounded())) }
            model.edit { $0.settings.replaceSubrange(6...8,with:rgb); $0.settings[5]=0 }
        })
    }
    private func line<Content:View>(_ title:String,_ icon:String,@ViewBuilder _ content:()->Content) -> some View {
        HStack(spacing:10) {
            Image(systemName:icon).foregroundStyle(Color.ink).frame(width:21)
            Text(title).fontWeight(.medium)
            Spacer(minLength:5)
            content()
        }.padding(.horizontal,18).frame(height:57)
    }
    private func scale(_ i:Int,_ label:String) -> some View {
        let v = Int(p.settings[i])
        let n = i==3 ? 4-v : v
        return HStack(spacing:12) {
            Slider(value:Binding(get:{Double(min(4,max(0,n)))},set:{ value in
                let x=Int(value.rounded())
                model.edit { $0.settings[i]=UInt8(i==3 ? 4-x : x) }
            }),in:0...4,step:1).frame(width:208).accessibilityLabel(label)
            Text("\(n) / 4").monospacedDigit().foregroundStyle(.secondary).frame(width:43,alignment:.trailing)
        }
    }
    private var separator:some View { Divider().padding(.leading,18) }
    var body: some View {
        VStack(spacing:0) {
            line("背光","lightbulb") {
                Text(enabled ? "已开启" : "已关闭").foregroundStyle(.secondary)
                Toggle("启用背光",isOn:Binding(get:{enabled},set:{ new in
                    model.edit { d in
                        if new {
                            let mode=Int(d.settings[1])
                            d.setEffect((1...18).contains(mode) ? mode : 6)
                            if d.settings[2]==0 { d.settings[2]=2 }
                        } else {
                            if let old=model.base,old.effect==0 {
                                for i in [1,2,3,5,6,7,8,28] {d.settings[i]=old.settings[i]}
                            } else {d.setEffect(0)}
                        }
                    }
                })).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            separator
            line("灯光效果","sparkles") {
                Menu {
                    ForEach([6,5,1,2,3,4,7,8,9,10,11,12,13,14,15,16,17,18],id:\.self) { i in
                        Button { model.edit {$0.setEffect(i)} } label: {
                            if i==p.effect {Label(VProfile.effects[i],systemImage:"checkmark")}
                            else {Text(VProfile.effects[i])}
                        }
                    }
                } label: { Text(enabled ? p.effectName : VProfile.effects.indices.contains(Int(p.settings[1])) ? VProfile.effects[Int(p.settings[1])] : "原有效果") }
                    .menuStyle(.borderedButton).controlSize(.large).accessibilityLabel("灯光效果")
            }.disabled(!enabled)
            separator
            line("亮度","sun.max") {scale(2,"背光亮度")}.disabled(!enabled)
            separator
            line("动态速度","speedometer") {scale(3,"灯效速度")}.disabled(!p.hasSpeed)
            separator
            line("颜色","paintpalette") {
                HStack(spacing:7) {
                    ForEach(swatches,id:\.self) { rgb in
                        let hex=String(format:"#%06X",rgb)
                        Button {chosenColor.wrappedValue=Color(rgb:rgb)} label: {
                            Circle().fill(Color(rgb:rgb)).frame(width:17,height:17)
                                .overlay(Circle().stroke(Color.black.opacity(0.14),lineWidth:1))
                                .padding(2).overlay(Circle().stroke(p.settings[5]==0 && p.colorHex==hex ? Color.ink : .clear,lineWidth:1.5))
                        }.buttonStyle(.plain).accessibilityLabel(hex).help(hex)
                    }
                    ColorPicker("自定颜色",selection:chosenColor,supportsOpacity:false).labelsHidden().help(p.colorHex)
                    Toggle("多彩",isOn:Binding(get:{p.settings[5]==1},set:{ on in model.edit {$0.settings[5]=on ? 1 : 0} }))
                        .toggleStyle(.checkbox).padding(.leading,5)
                }
            }.disabled(!p.hasColor)
            separator
            line("闲置休眠","moon") {
                Menu {
                    ForEach(VProfile.sleeps,id:\.self) { seconds in
                        Button(VProfile.sleepLabel(seconds)) {model.edit {$0.setSleep(seconds)}}
                    }
                } label: {Text(VProfile.sleepLabel(p.sleep))}
                    .menuStyle(.borderedButton).controlSize(.large).accessibilityLabel("闲置休眠时间")
            }
        }
    }
}

private struct KeyCombo: View {
    @ObservedObject var model:BoardModel
    @State private var modifiers:UInt8
    @State private var code:UInt8
    init(model:BoardModel,key:VKey) {
        self.model=model
        let valid = key.type==32 && VKey.names.contains(where:{$0.0==key.code})
        _modifiers=State(initialValue:valid ? key.modifier & 15 : 0)
        _code=State(initialValue:valid ? key.code : 4)
    }
    private var key:VKey {VKey(32,modifiers,code)}
    var body:some View {
        VStack(alignment:.leading,spacing:17) {
            Text("设置单键或组合键").font(.title3.bold())
            HStack {
                ForEach(0..<4,id:\.self) { i in
                    let bit:UInt8 = 1 << i
                    Toggle(["⌃ Control","⇧ Shift","⌥ Option","⌘ Command"][i],
                           isOn:Binding(get:{modifiers & bit != 0},set:{_ in modifiers ^= bit})).toggleStyle(.button)
                }
            }
            HStack {
                Picker("按键",selection:$code) {
                    ForEach(VKey.names,id:\.0) { item in Text(VKey(32,0,item.0).label).tag(item.0) }
                }.frame(width:160)
                Spacer()
                Text(key.label).font(.title2.monospaced())
            }
            HStack {
                Spacer()
                Button("取消"){model.combo=false}.keyboardShortcut(.cancelAction)
                Button("设为此键"){model.edit {$0.assign(model.selection,key)};model.combo=false}
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(24)
    }
}

private struct BoardLayout:View {
    @ObservedObject var model:BoardModel
    let p:VProfile
    private var selected:Int {model.selection}
    private var original:VKey {p.key(selected,original:true)}
    private var active:VKey {p.key(selected)}
    private func set(_ key:VKey) {model.edit {$0.assign(selected,key)}}
    private func cap(_ i:Int, edited:Bool) -> some View {
        let k=p.key(i,original:true)
        let frame=BoardGeometry.rect(i,unit:29.75,step:31,inset:1.6)
        let custom=k != p.key(i)
        let chosen=i==selected
        let title=["左 Shift":"Shift","右 Shift":"Shift","左 Win":"Win","左 Alt":"Alt","右 Alt":"Alt","左 Ctrl":"Ctrl"][k.label] ?? k.label
        return Button {model.selection=i} label: {
            Text(title).font(.system(size:10.5,weight:.medium,design:.rounded)).lineLimit(1).minimumScaleFactor(0.68)
                .padding(.horizontal,1)
                .frame(width:frame.width,height:frame.height)
                .foregroundStyle(chosen ? Color.white : (custom ? Color.ink : Color.primary))
                .background(chosen ? Color.ink : (custom ? Color.ink.opacity(0.12) : Color.secondary.opacity(0.105)),in:RoundedRectangle(cornerRadius:5))
                .overlay(alignment:.topTrailing) {
                    if edited {
                        Circle().fill(Color.orange)
                            .frame(width:4,height:4).padding(3)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(i==85)
            .accessibilityLabel(k.label+" 映射为 "+p.key(i).label)
            .help(i==85 ? "Fn 保留给键盘系统功能" : k.label+" → "+p.key(i).label)
            .position(x:frame.midX,y:frame.midY)
    }
    private var actions:some View {
        Menu {
            Button("恢复为 \(original.label)") {set(original)}.disabled(active==original)
            Button("单键或组合键…") {model.combo=true}
            Menu("修饰键") {
                ForEach(0..<8,id:\.self) {i in
                    Button(VKey.modifiers[i]) {set(VKey(32,1<<i,0))}
                }
            }
            Menu("Mac 快捷键") {
                ForEach(Action.mac.indices,id:\.self) { i in
                    let pair=Action.mac[i]
                    Button(pair.0+"   "+pair.1.shortcut) {set(VKey(32,pair.1.modifiers,pair.1.code))}
                }
            }
            Menu("媒体与亮度") {
                ForEach(VKey.media.indices,id:\.self) {i in
                    Button(VKey.media[i].0) {set(VKey.media[i].1)}
                }
            }
            Menu("常用键") {
                ForEach([41,42,76,73,74,77,75,78,40,44,43,57],id:\.self) {n in
                    let key=VKey(32,0,UInt8(n))
                    Button(key.label) {set(key)}
                }
            }
        } label: {Text("更改映射")}
            .menuStyle(.borderedButton).controlSize(.large)
            .accessibilityLabel(original.label+" 的映射")
    }
    var body:some View {
        let pending = model.pendingKeys
        VStack(spacing:0) {
            ZStack(alignment:.topLeading) {
                ForEach(VKey.positions,id:\.self) {i in cap(i,edited:pending.contains(i))}
            }.frame(width:476,height:193).padding(.vertical,14)
            Divider()
            HStack(spacing:10) {
                Image(systemName:"keyboard").foregroundStyle(Color.ink)
                Text(original.label).font(.system(size:15,weight:.semibold,design:.rounded))
                Image(systemName:"arrow.right").foregroundStyle(.secondary)
                Text(active.label).lineLimit(1).fontWeight(.medium)
                Spacer()
                actions.disabled(model.base?.key(selected).allowed != true)
            }.frame(height:64).padding(.horizontal,18)
            Divider()
            HStack(spacing:7) {
                if pending.isEmpty {
                    if model.online {
                        Image(systemName:"checkmark.circle")
                        Text("键位与设备一致")
                    }
                } else {
                    Circle().fill(Color.orange).frame(width:6,height:6)
                    Text("\(pending.count) 个键位待应用")
                }
                Spacer()
                Button("恢复所选键"){set(original)}.disabled(active==original || model.base?.key(selected).allowed != true)
            }.padding(.horizontal,18).frame(height:59).foregroundStyle(.secondary).font(.callout)
        }
        .sheet(isPresented:$model.combo) { KeyCombo(model:model,key:active) }
    }
}

struct BoardView:View {
    @ObservedObject var model:BoardModel
    @Binding var keyboard:Bool
    private var options:some View {
        Menu {
            Button("导出键盘配置…"){model.export()}.disabled(model.base == nil)
            Button("从备份载入本页…"){model.importPage()}.disabled(!model.canEdit)
            Button("载入上次写入前的设置"){model.restoreLast()}.disabled(!model.canRestore)
            Button("打开自动备份文件夹"){
                if let url=try? Archive.directory(){NSWorkspace.shared.open(url)}
            }
        } label: {Image(systemName:"ellipsis.circle")}.menuIndicator(.hidden).fixedSize()
            .help("键盘备份与还原").disabled(model.busy != nil)
    }
    private var tabs:some View {
        HStack(spacing:22) {
            ForEach(BoardPage.allCases,id:\.self) { p in
                Button {model.page=p} label: {
                    HStack(spacing:6) {
                        Text(p.rawValue).font(.system(size:17,weight:model.page==p ? .bold : .medium))
                        if model.changed(p) {Circle().fill(Color.ink).frame(width:6,height:6)}
                    }.foregroundStyle(model.page==p ? Color.primary : Color.secondary)
                        .padding(.bottom,10).overlay(alignment:.bottom) {
                            if model.page==p {Capsule().fill(Color.ink).frame(height:3)}
                        }
                }.buttonStyle(.plain).disabled(model.writing)
            }
            Spacer()
            Button {
                if model.hasChanges {model.confirmRead=true} else {model.load()}
            } label:{Image(systemName:"arrow.clockwise")}.disabled(model.busy != nil).help("从键盘重新读取")
            options.padding(.leading,-13)
        }.frame(height:36)
    }
    private var message:String {
        if let busy=model.busy {return busy}
        if model.failed || !model.status.isEmpty {return model.status}
        return model.changed(model.page) ? "修改尚未写入键盘" : "设置与键盘一致"
    }
    private var summary:String {
        let items=model.changes
        let list=items.prefix(6).joined(separator:"\n")+(items.count>6 ? "\n共修改 \(items.count) 项" : "")
        return list+"\n\n写入前自动备份，完成后从键盘回读校验。请保持键盘唤醒。"
    }
    var body:some View {
        HStack(spacing:0) {
            BoardPanel(model:model,keyboard:$keyboard)
            VStack(alignment:.leading,spacing:0) {
                tabs
                Text(model.page == .settings ? "选择背光效果，设置键盘闲置多久后进入休眠。" : "点击键帽选择实体键，再从下方选择功能。Fn 键保留原功能。")
                    .font(.system(size:12)).foregroundStyle(.secondary).padding(.top,14).padding(.bottom,16)
                ZStack {
                    if model.needsAccess {
                        VStack(spacing:14) {
                            Image(systemName:"keyboard").font(.system(size:38,weight:.light)).foregroundStyle(.secondary)
                            Text("允许访问键盘").font(.title3.weight(.semibold))
                            Text("需要输入监控权限才能读取键盘电量和设置。应用不会记录键入内容。")
                                .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(width:310)
                            Button("打开输入监控设置…") { model.showAccess?() }.controlSize(.large).buttonStyle(.borderedProminent)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else if let p=model.draft {
                        if model.page == .settings {BoardSettings(model:model,p:p)}
                        else {BoardLayout(model:model,p:p)}
                    } else {
                        VStack(spacing:14) {
                            if model.busy != nil {ProgressView().controlSize(.small)}
                            else {Image(systemName:"keyboard").font(.system(size:38,weight:.light)).foregroundStyle(.secondary)}
                            Text(model.busy ?? "请确认键盘已切换到 2.4 GHz 模式。")
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                }.frame(maxWidth:.infinity).frame(height:347)
                    .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:13))
                    .clipShape(RoundedRectangle(cornerRadius:13))
                    .overlay(RoundedRectangle(cornerRadius:13).stroke(Color.primary.opacity(0.09),lineWidth:1))
                    .disabled(!model.canEdit && !model.needsAccess)
                Spacer(minLength:6)
                HStack(spacing:8) {
                    if model.busy != nil {ProgressView().controlSize(.small)}
                    else { Image(systemName:model.failed ? "exclamationmark.circle" : model.changed(model.page) ? "pencil.circle" : "checkmark.circle").foregroundStyle(model.failed ? Color.orange : Color.secondary) }
                    Text(message).lineLimit(2).font(.system(size:12)).foregroundStyle(model.failed ? Color.primary : Color.secondary)
                    Spacer(minLength:0)
                }.frame(height:35)
                HStack {
                    if !model.online {
                        Button("重新读取"){if model.hasChanges {model.confirmRead=true} else {model.load()}}.disabled(model.busy != nil)
                    } else {
                        Button("放弃修改"){model.undo()}.disabled(!model.canEdit || !model.changed(model.page))
                    }
                    Spacer()
                    Button {model.confirmWrite=true} label:{Text(model.page == .settings ? "应用设置" : "应用键位映射").frame(minWidth:98)}
                        .buttonStyle(.borderedProminent).disabled(!model.canEdit || !model.changed(model.page))
                }.controlSize(.large).padding(.top,7)
            }.padding(.horizontal,27).padding(.top,38).padding(.bottom,24).frame(width:558)
                .background(Color(nsColor:.windowBackgroundColor))
        }.frame(width:796,height:558).ignoresSafeArea().tint(.ink)
        .alert("将\(model.page.rawValue)写入键盘？",isPresented:$model.confirmWrite) {
            Button("取消",role:.cancel){}
            Button("写入键盘"){model.apply()}
        } message:{Text(summary)}
        .alert("重新读取会放弃键盘两页未应用的修改",isPresented:$model.confirmRead) {
            Button("取消",role:.cancel){}
            Button("重新读取"){model.load()}
        }
        .onAppear {model.activate()}
    }
}
