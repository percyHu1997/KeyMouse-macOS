import SwiftUI

private struct ActionPicker: View {
    @ObservedObject var model: Controller
    let index: Int
    let choice: Action
    var body: some View {
        Menu {
            ForEach(Action.groups.indices,id:\.self) { g in
                let entries = Action.groups[g].1
                Section(Action.groups[g].0) {
                    ForEach(entries.indices,id:\.self) { i in
                        let a = entries[i].1
                        Button { set(a) } label: {
                            if choice == a { Label(a.name,systemImage:"checkmark") } else { Text(a.name) }
                        }
                    }
                }
            }
            Divider()
            Button("自定键盘组合…") { model.editingKey = index }
            if let original = model.hardware[.keys]?.action(index), original != choice {
                Button("还原为「\(original.name)」") { set(original) }
            }
        } label: {
            HStack {
                Text(choice.name).lineLimit(1)
                Spacer()
            }
        }.menuStyle(.borderedButton).frame(width:235,alignment:.trailing).controlSize(.large)
        .accessibilityLabel(Report.labels[index]+"的功能")
    }
    func set(_ a: Action) { model.edit(.keys) { $0.assign(index,a) } }
}

private struct KeyboardEditor: View {
    @ObservedObject var model: Controller
    let index: Int
    @State var modifiers: UInt8
    @State var key: UInt8
    init(_ m: Controller,_ i: Int) {
        model = m; index = i
        let action = m.drafts[.keys]?.action(i)
        let existing = action?.type == 17 && Action.keyNames.contains { $0.0 == action?.code }
        _modifiers = State(initialValue: existing ? (action!.modifiers & 15) : 8)
        _key = State(initialValue: existing ? action!.code : 6)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:19) {
            Text(Report.labels[index]+" · 自定键盘组合").font(.title3.bold())
            HStack(spacing:7) {
                ForEach(0..<4,id:\.self) { i in
                    let mask: UInt8 = 1 << i
                    Toggle(["⌃ Control","⇧ Shift","⌥ Option","⌘ Command"][i],isOn:Binding(get:{ modifiers & mask != 0 },set:{ _ in modifiers ^= mask })).toggleStyle(.button)
                }
            }
            HStack {
                Picker("按键",selection:$key) {
                    ForEach(Action.keyNames,id:\.0) { pair in Text(pair.1).tag(pair.0) }
                }.frame(width:160)
                Spacer()
                Text(Action(17,modifiers,key).shortcut).font(.title2.monospaced())
            }
            HStack {
                Spacer()
                Button("取消") { model.editingKey = nil }.keyboardShortcut(.cancelAction)
                Button("设为此组合") {
                    model.edit(.keys) { $0.assign(index,Action(17,modifiers,key)) }
                    model.editingKey = nil
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24)
    }
}

private struct KeyList: View {
    @ObservedObject var model: Controller
    let keys: Report
    var body: some View {
        VStack(spacing:0) {
            ForEach(Report.slots.indices,id:\.self) { i in
                HStack(spacing:12) {
                    Text(String(i+1)).font(.system(size:12,weight:.semibold,design:.rounded))
                        .frame(width:23,height:23).background(model.focusedButton == i ? Color.ink : Color.secondary.opacity(0.12),in:Circle())
                        .foregroundStyle(model.focusedButton == i ? .white : Color.primary)
                    Text(Report.labels[i]).fontWeight(.medium)
                    if model.hardware[.keys]?.action(i) != keys.action(i) { Circle().fill(Color.ink).frame(width:6,height:6) }
                    Spacer()
                    ActionPicker(model:model,index:i,choice:keys.action(i))
                }
                .padding(.horizontal,16).frame(height:57).contentShape(Rectangle())
                .background(model.focusedButton == i ? Color.ink.opacity(0.06) : .clear)
                .onHover { inside in
                    if inside { model.focusedButton = i } else if model.focusedButton == i {model.focusedButton = nil}
                }
                if i < 5 { Divider().padding(.leading,16) }
            }
        }
        .sheet(isPresented:Binding(get:{model.editingKey != nil},set:{if !$0 { model.editingKey = nil }})) {
            if let i = model.editingKey { KeyboardEditor(model,i) }
        }
    }
}

private struct DPIList: View {
    @ObservedObject var model: Controller
    let dpi: Report
    @Binding var invalid: Set<Int>
    @State private var inputs: [Int:String] = [:]
    @FocusState private var focus: Int?
    var body: some View {
        VStack(spacing:0) {
            ForEach(0..<8,id:\.self) { i in
                row(i)
                if i != 7 { Divider().padding(.leading,16) }
            }
        }
        .onChange(of: dpi) { _, new in
            for i in 0...7 where !new.enabled(i) || (focus != i && !invalid.contains(i)) { inputs[i] = nil; invalid.remove(i) }
        }
    }
    private func color(_ i:Int) -> Color {
        let k = 25 + 3*i
        return Color(red:Double(dpi.bytes[k])/255,green:Double(dpi.bytes[k+1])/255,blue:Double(dpi.bytes[k+2])/255)
    }
    private func row(_ i:Int) -> some View {
        let enabled = dpi.enabled(i), current = dpi.active == i
        return HStack(spacing:12) {
            Button {
                model.edit(.dpi) { $0.select(i) }
            } label: {
                HStack(spacing:10) {
                    Image(systemName:current ? "largecircle.fill.circle" : "circle")
                        .font(.system(size:16)).foregroundStyle(current ? Color.ink : Color.secondary.opacity(0.65))
                    Circle().fill(color(i)).overlay(Circle().stroke(.black.opacity(0.17),lineWidth:1)).frame(width:11,height:11)
                    Text("第 \(i+1) 档").fontWeight(current ? .semibold : .regular)
                    if current {
                        Text(model.hardware[.dpi]?.active == i ? "当前" : "已选")
                            .font(.system(size:10,weight:.semibold)).foregroundStyle(Color.ink)
                            .padding(.horizontal,7).padding(.vertical,2).background(Color.ink.opacity(0.10),in:Capsule())
                    }
                    Spacer(minLength:1)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(!enabled).help("切换到第 \(i+1) 档")
            if enabled {
                let value = Binding<String>(get:{inputs[i] ?? String(dpi.dpi(i))},set:{ new in
                    inputs[i] = new
                    guard let n = Int(new), (50...26000).contains(n), n % 50 == 0 else { invalid.insert(i); return }
                    invalid.remove(i); model.edit(.dpi) { $0.setDPI(i,n) }
                })
                TextField("DPI",text:value)
                    .monospacedDigit().multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder)
                    .frame(width:78).focused($focus,equals:i)
                    .foregroundStyle(invalid.contains(i) ? Color.red : Color.primary)
                    .onSubmit { if !invalid.contains(i) { focus = nil } }
                    .accessibilityLabel("第 \(i+1) 档 DPI")
                Stepper("调节",value:Binding(get:{dpi.dpi(i)},set:{n in
                    focus = nil; inputs[i] = nil; invalid.remove(i)
                    model.edit(.dpi) { $0.setDPI(i,n) }
                }),in:50...26000,step:50).labelsHidden().padding(.leading,-7)
                Text("DPI").font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)
            } else { Text("未启用").font(.callout).foregroundStyle(.secondary) }
            Toggle("启用第 \(i+1) 档",isOn:Binding(get:{enabled},set:{_ in model.edit(.dpi){$0.toggle(i)} }))
                .toggleStyle(.switch).labelsHidden().controlSize(.small).disabled(current).padding(.leading,18)
                .help(current ? "若要关闭，请先选择其他档位" : "加入或移出 DPI 循环")
        }.padding(.horizontal,16).frame(height:42.5)
        .background(current ? Color.ink.opacity(0.065) : .clear)
    }
}

struct MainView: View {
    @Binding var keyboard: Bool
    @ObservedObject var model: Controller
    @State private var invalid: Set<Int> = []
    @State private var freshID = UUID()
    var body: some View {
        HStack(spacing:0) {
            DevicePanel(model:model,keyboard:$keyboard,blockSwitch:!invalid.isEmpty || model.writing)
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:22) {
                    ForEach(Group.allCases,id:\.self) { g in
                        Button {
                            guard invalid.isEmpty else {return}
                            model.page = g; model.focusedButton = nil
                            if !model.failed { model.notify() }
                        } label: {
                            HStack(spacing:6) {
                                Text(g.title).font(.system(size:17,weight:model.page == g ? .bold : .medium))
                                if model.changed(g) { Circle().fill(Color.ink).frame(width:6,height:6) }
                            }
                            .foregroundStyle(model.page == g ? Color.primary : Color.secondary)
                            .padding(.bottom,10).overlay(alignment:.bottom) {
                                if model.page == g { Capsule().fill(Color.ink).frame(height:3) }
                            }
                        }.buttonStyle(.plain).disabled(model.busy != nil || (!invalid.isEmpty && g == .keys))
                    }
                    Spacer()
                    Button {
                        if Group.allCases.contains(where:model.changed) || !invalid.isEmpty { model.confirmRefresh = true }
                        else { reload() }
                    } label: { Image(systemName:"arrow.clockwise") }.help("从鼠标重新读取").disabled(!model.live)
                    options.padding(.leading,-13)
                }.frame(height:36)
                Text(model.page == .dpi ? "选择要使用的档位，或输入 50 至 26000 之间的 50 的倍数。" : "第 6 键在滚轮后方，可自定义。短按底部小圆键可切换回报率。")
                    .font(.system(size:12)).foregroundStyle(.secondary).padding(.top,14).padding(.bottom,16)
                ZStack {
                    if let draft = model.drafts[model.page] {
                        if model.page == .dpi { DPIList(model:model,dpi:draft,invalid:$invalid).id(freshID) }
                        else { KeyList(model:model,keys:draft) }
                    } else {
                        VStack(spacing:14) {
                            if model.busy != nil { ProgressView().controlSize(.small) }
                            else { Image(systemName:"computermouse").font(.system(size:35,weight:.light)).foregroundStyle(.secondary) }
                            Text(model.busy ?? (model.failed && model.status.online ? "请移动鼠标唤醒设备" : model.status.online ? "等待读取鼠标设置" : model.status.detail)).multilineTextAlignment(.center)
                            if model.live { Button("重新读取") { reload() } }
                        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                }.frame(height:347)
                .background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:13))
                .clipShape(RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).stroke(Color.primary.opacity(0.09),lineWidth:1))
                .disabled(model.busy != nil || model.locked || (!model.live && model.drafts[model.page] != nil))
                Spacer(minLength:6)
                HStack(spacing:8) {
                    if model.busy != nil {ProgressView().controlSize(.small)}
                    else { Image(systemName:issue ? "exclamationmark.circle" : model.changed(model.page) ? "pencil.circle" : "checkmark.circle").foregroundStyle(issue ? Color.orange : Color.secondary) }
                    Text(status).lineLimit(2).font(.system(size:12)).foregroundStyle(issue ? Color.primary : Color.secondary)
                    Spacer(minLength:0)
                }.frame(height:35)
                HStack {
                    if model.locked { Button("重新读取") { model.confirmRefresh = true }.disabled(!model.live) }
                    else {
                        Button("放弃修改") { resetDraft() }
                            .disabled(!model.editable || (!model.changed(model.page) && invalid.isEmpty))
                    }
                    Spacer()
                    Button { model.confirmWrite = true } label: {
                        Text(model.page == .dpi ? "应用 DPI" : "应用按键映射").frame(minWidth:98)
                    }.buttonStyle(.borderedProminent).disabled(!canWrite)
                }.controlSize(.large).padding(.top,7)
            }
            .padding(.horizontal,27).padding(.top,38).padding(.bottom,24).frame(width:558)
            .background(Color(nsColor:.windowBackgroundColor))
        }.frame(width:796,height:558).ignoresSafeArea().tint(.ink)
        .onAppear { model.activate() }
        .onChange(of:model.hardware.isEmpty) { _, empty in if empty {invalid = []; freshID = UUID()} }
        .alert("将\(model.page.title)写入鼠标？",isPresented:$model.confirmWrite) {
            Button("取消",role:.cancel) {}
            Button("写入鼠标") { model.write() }
        } message: {
            Text(model.diff+"\n\n写入前会自动备份，完成后从鼠标回读确认。请保持鼠标唤醒。")
        }
        .alert("重新读取会放弃两页未应用的修改",isPresented:$model.confirmRefresh) {
            Button("取消",role:.cancel) {}
            Button("重新读取") { reload() }
        }
    }
    var options: some View {
        Menu {
            Button("导出设备配置…") {model.exportBackup()}.disabled(!model.editable)
            Button("从备份载入本页…") { clearInput(); model.importBackup() }.disabled(!model.editable)
            Button("打开自动备份文件夹") {model.showBackups()}
            Divider()
            Button("载入上次写入前的设置") {
                clearInput(); model.drafts[model.page] = model.previous[model.page]; model.notify()
            }.disabled(!model.editable || model.previous[model.page] == nil)
            if model.page == .keys {
                Button("载入默认按键") {
                    model.edit(.keys) { r in for i in Report.slots.indices { r.assign(i,Report.defaults[i]) } }
                }.disabled(!model.editable)
            }
        } label: { Image(systemName:"ellipsis.circle") }.menuIndicator(.hidden).fixedSize().help("备份与还原")
    }
    var canWrite: Bool { model.editable && model.changed(model.page) && invalid.isEmpty && model.drafts[model.page]?.valid == true }
    var issue: Bool { model.failed || !invalid.isEmpty || !model.status.online || model.drafts[model.page]?.valid == false }
    var status: String {
        if let busy = model.busy { return busy }
        if !model.status.online { return model.status.detail }
        if !invalid.isEmpty { return "请输入 50 至 26000 之间的 50 的倍数。" }
        if model.drafts[model.page]?.valid == false {return "左键或右键必须保留一个「左键单击」。"}
        if !model.message.isEmpty {return model.message}
        return model.changed(model.page) ? "修改尚未写入鼠标" : "设置与鼠标一致"
    }
    func clearInput() { invalid = []; freshID = UUID() }
    func reload() { clearInput(); model.reload() }
    func resetDraft() { clearInput(); model.drafts[model.page] = model.hardware[model.page]; model.notify() }
}
