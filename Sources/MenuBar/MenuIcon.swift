import AppKit
import CoreText

// A single fixed-width template. The menu bar chooses foreground and highlight
// colours, and AppKit rasterizes the vectors at the current display scale.
enum MenuIcon {
    static let size = NSSize(width:25,height:22)
    static func image(_ mouse:MenuLevel, _ keyboard:MenuLevel) -> NSImage {
        let image = NSImage(size:size,flipped:false) { _ in
            // Keep the approved outlines, type and spacing together at +14.3%.
            guard let context=NSGraphicsContext.current?.cgContext else {return false}
            context.saveGState()
            defer {context.restoreGState()}
            context.translateBy(x:0,y:-1)
            context.scaleBy(x:8.0/7.0,y:8.0/7.0)
            NSColor.black.setFill()
            drawMouse()
            drawKeyboard(charging:keyboard.charging)
            drawValue(mouse,center:15)
            drawValue(keyboard,center:5)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "鼠标 " + mouse.detail + "，键盘 " + keyboard.detail
        return image
    }
    private static func outline(_ rect:NSRect, radius:CGFloat) -> NSBezierPath {
        let path = NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius)
        path.windingRule = .evenOdd
        path.append(NSBezierPath(roundedRect:rect.insetBy(dx:0.9,dy:0.9),xRadius:radius-0.9,yRadius:radius-0.9))
        return path
    }
    private static func drawMouse() {
        let body = outline(NSRect(x:1,y:11,width:5.5,height:8),radius:2.75)
        body.append(NSBezierPath(roundedRect:NSRect(x:3.25,y:15,width:1,height:2.25),xRadius:0.5,yRadius:0.5))
        body.fill()
    }
    private static func drawKeyboard(charging:Bool) {
        let body = outline(NSRect(x:0,y:2,width:7.5,height:6),radius:1.25)
        if charging {
            body.append(bolt(x:2.25,y:3.05,h:3.9))
        } else {
            for i in 0..<3 {
                body.appendRect(NSRect(x:1.5+CGFloat(i)*1.75,y:5.5,width:1,height:1))
            }
            body.append(NSBezierPath(roundedRect:NSRect(x:2,y:3.5,width:3.5,height:0.9),xRadius:0.45,yRadius:0.45))
        }
        body.fill()
    }
    private static func bolt(x: CGFloat, y: CGFloat, h: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to:NSPoint(x:x+0.55*h,y:y+h))
        for (dx,dy) in [(0,0.40),(0.32,0.40),(0.21,0),(0.79,0.61),(0.44,0.61)] {
            p.line(to:NSPoint(x:x+dx*h,y:y+dy*h))
        }
        p.close()
        return p
    }
    private static func drawValue(_ level:MenuLevel, center:CGFloat) {
        guard let percent = level.percent else {
            if level.charging {bolt(x:12.5,y:center-4,h:8).fill()}
            else { NSBezierPath(roundedRect:NSRect(x:12,y:center-0.45,width:6.5,height:0.9),xRadius:0.6,yRadius:0.6).fill() }
            return
        }
        guard let g=NSGraphicsContext.current?.cgContext else {return}
        // Use a six-unit cap height in the drawing grid. Give 100 tighter tracking before
        // fitting its ink bounds so the zeroes keep their natural proportions.
        let weight:NSFont.Weight = abs(g.ctm.d) < 1.5 ? .medium : .regular
        let font=NSFont.systemFont(ofSize:9,weight:weight)
        let run=NSAttributedString(string:String(percent),attributes:[.font:font,.kern:percent==100 ? -0.4:0.12])
        let line=CTLineCreateWithAttributedString(run)
        let ink=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        guard ink.width > 0, ink.height > 0 else {return}
        g.saveGState()
        let oldTextMatrix=g.textMatrix
        g.translateBy(x:15.1,y:center)
        g.scaleBy(x:min(13.45/ink.width,1),y:6/ink.height)
        g.textMatrix = .identity
        g.textPosition = CGPoint(x:-ink.midX,y:-ink.midY)
        CTLineDraw(line,g)
        g.textMatrix=oldTextMatrix
        g.restoreGState()
    }
}
