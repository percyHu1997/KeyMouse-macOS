import AppKit

// Only the editor creates this panel. Drag a file URL for the currently
// running .app, never a copy, installer, helper or path from preferences.
final class AppBadge: NSView, NSDraggingSource {
    let applicationURL = Bundle.main.bundleURL
    private let icon = Bundle.main.url(forResource:"KeyboardMouse",withExtension:"icns")
        .flatMap(NSImage.init(contentsOf:)) ?? NSWorkspace.shared.icon(forFile:Bundle.main.bundlePath)
    override var mouseDownCanMoveWindow:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
    override func mouseDown(with event:NSEvent) {}
    func dragItem() -> NSDraggingItem {
        let item=NSDraggingItem(pasteboardWriter:applicationURL as NSURL)
        item.setDraggingFrame(NSRect(x:10,y:8,width:44,height:44),contents:icon)
        return item
    }
    override func mouseDragged(with event:NSEvent) {
        beginDraggingSession(with:[dragItem()],event:event,source:self)
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy,.link,.generic] : []
    }
    override func draw(_ dirtyRect:NSRect) {
        let box=NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:12,yRadius:12)
        NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
        box.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.3).setStroke()
        box.stroke()
        icon.draw(in:NSRect(x:10,y:8,width:44,height:44))
        ("键鼠设置" as NSString).draw(at:NSPoint(x:62,y:30),withAttributes:[
            .font:NSFont.systemFont(ofSize:14,weight:.semibold),.foregroundColor:NSColor.labelColor])
        ("拖动到输入监控列表" as NSString).draw(at:NSPoint(x:62,y:12),withAttributes:[
            .font:NSFont.systemFont(ofSize:12),.foregroundColor:NSColor.secondaryLabelColor])
        NSColor.tertiaryLabelColor.setFill()
        for x in [bounds.width-24,bounds.width-19] {
            for y:CGFloat in [24,29,34] { NSBezierPath(ovalIn:NSRect(x:x,y:y,width:2.5,height:2.5)).fill() }
        }
    }
}

final class AccessGuide: NSPanel {
    var restart: (() -> Void)?
    init() {
        super.init(contentRect:NSRect(x:0,y:0,width:306,height:244),
                   styleMask:[.titled,.closable,.nonactivatingPanel,.fullSizeContentView],backing:.buffered,defer:false)
        title="键鼠设置"
        titlebarAppearsTransparent=true
        isFloatingPanel=true
        level = .floating
        hidesOnDeactivate=false
        isReleasedWhenClosed=false
        isMovableByWindowBackground=true
        collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary,.transient]
        func label(_ text:String,_ y:CGFloat,_ h:CGFloat,_ font:NSFont,_ color:NSColor) {
            let f=NSTextField(wrappingLabelWithString:text)
            f.frame=NSRect(x:19,y:y,width:268,height:h)
            f.font=font
            f.textColor=color
            contentView?.addSubview(f)
        }
        label("允许读取键盘电量和设置",184,25,.systemFont(ofSize:17,weight:.semibold),.labelColor)
        label("将下方应用拖入“输入监控”，然后打开开关。已有此项时，直接打开开关即可。",137,44,.systemFont(ofSize:13),.secondaryLabelColor)
        let badge=AppBadge(frame:NSRect(x:20,y:76,width:266,height:60))
        badge.toolTip = "按住并拖到系统设置中的输入监控列表"
        badge.setAccessibilityElement(true)
        badge.setAccessibilityRole(.image)
        badge.setAccessibilityLabel("可拖动的键鼠设置应用")
        contentView?.addSubview(badge)
        let finder=NSButton(title:"在访达中显示",target:self,action:#selector(reveal))
        finder.frame=NSRect(x:14,y:16,width:116,height:34)
        contentView?.addSubview(finder)
        let done=NSButton(title:"已授权，重启应用",target:self,action:#selector(finish))
        done.frame=NSRect(x:135,y:16,width:156,height:34)
        done.bezelColor = .controlAccentColor
        contentView?.addSubview(done)
    }
    func show(beside screen:NSScreen?) {
        if let r=(screen ?? NSScreen.main)?.visibleFrame {
            let x=max(r.minX+16,r.midX-360-frame.width)
            setFrameOrigin(NSPoint(x:x,y:r.midY-frame.height/2))
        }
        orderFrontRegardless()
        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
    @objc private func finish() { restart?() }
}
