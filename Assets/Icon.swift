import AppKit

let root = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
typealias Shape = NSBezierPath
func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->Shape {
    Shape(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
}
func color(_ value:Int, _ opacity:CGFloat=1) -> NSColor {
    NSColor(srgbRed:CGFloat((value>>16)&255)/255,green:CGFloat((value>>8)&255)/255,
            blue:CGFloat(value&255)/255,alpha:opacity)
}
func paint(_ shape:Shape,_ value:Int,_ alpha:CGFloat=1) {
    color(value,alpha).setFill();shape.fill()
}
func gradient(_ shape:Shape,_ colors:[Int],_ angle:CGFloat=90) {
    NSGradient(colors:colors.map{color($0)})!.draw(in:shape,angle:angle)
}
func edge(_ shape:Shape,_ value:Int,_ width:CGFloat,_ opacity:CGFloat=1) {
    color(value,opacity).setStroke();shape.lineWidth=width;shape.stroke()
}
func group(_ x:CGFloat=0,_ y:CGFloat=0,_ angle:CGFloat=0,_ draw:()->Void) {
    NSGraphicsContext.saveGraphicsState()
    let t=NSAffineTransform()
    t.translateX(by:x,yBy:y); t.rotate(byDegrees:angle); t.concat()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}
var scale:CGFloat=1
func cast(_ shape:Shape,_ down:CGFloat,_ blur:CGFloat,_ strength:CGFloat) {
    group {
        let shadow=NSShadow()
        shadow.shadowColor=color(0x080e32,strength)
        shadow.shadowOffset=NSSize(width:0,height:-down*scale)
        shadow.shadowBlurRadius=blur*scale
        shadow.set()
        paint(shape,0x151c4b)
    }
}
func keyboard(_ n:Int) {
    group(490,500,10) {
        let outer=box(-335,-159,670,328,38)
        cast(outer,27,40,0.55)
        gradient(outer,[0x636bac,0xd3dcff],112)
        let rim=box(-335,-141,670,310,38)
        gradient(rim,[0x9ca8e5,0xeaf0ff],80)
        edge(rim,0xffffff,2,0.55)
        gradient(box(-318,-124,636,276,22),[0x27305c,0x4a5492])
        // Compact wireless keyboard. Replace key legends with a few colour accents.
        let rows:[[CGFloat]] = n<=32
            ? [[1,1,1,1,1,1,1,1],[1.5,1,1,1,1,1,1.5],[1,1,4,1,1]]
            : [[1,1,1,1,1,1,1,1,1,1,1,1],
               [1.5,1,1,1,1,1,1,1,1,1,1,0.5],
               [1.8,1,1,1,1,1,1,1,1,1,1.2],
               [2.2,1,1,1,1,1,1,1,1,1.8],
               [1.25,1.25,1.25,5,1.25,1,1]]
        let step:CGFloat=260/CGFloat(rows.count)
        let gap:CGFloat=n<=32 ? 13:6
        for (row,keys) in rows.enumerated() {
            let unit:CGFloat=620/keys.reduce(0,+)
            let y=144-CGFloat(row+1)*step+gap/2
            var x:CGFloat = -310+gap/2
            for (col,len) in keys.enumerated() {
                let w=unit*len-gap,h=step-gap
                let accent=col==0 && row==0
                let special=len>1 && len<3
                let top:[Int]=accent ? [0x36dfc9,0x9fffe2] : special ? [0x7986dd,0xb9c6ff] : [0xb7c5f5,0xf2f5ff]
                paint(box(x,y,w,h,8),accent ? 0x218eac : special ? 0x515baa:0x7789c9)
                let cap=box(x+1.5,y+6,w-3,h-6,7)
                gradient(cap,top,80)
                if n>=128 {edge(cap,0xffffff,1.7,0.42)}
                x+=unit*len
            }
        }
    }
}
func mouse(_ n:Int) {
    group(629,520,-17) {
        // Split front shell, two shoulder buttons and the M600's rounded palm.
        let shell=Shape()
        shell.move(to:NSPoint(x:0,y:259))
        func arc(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ c:CGFloat,_ d:CGFloat) {
            shell.curve(to:NSPoint(x:x,y:y),controlPoint1:NSPoint(x:a,y:b),controlPoint2:NSPoint(x:c,y:d))
        }
        arc(117,222,44,257,85,236)
        arc(132,-26,153,204,138,55)
        arc(0,-259,132,-111,170,-259)
        arc(-132,-26,-170,-259,-132,-111)
        arc(-117,222,-138,55,-153,204)
        arc(0,259,-85,236,-44,257)
        shell.close()
        cast(shell,31,48,0.65)
        cast(shell,12,16,0.47)
        if n>32 {
            for y:CGFloat in [-53,22] {
                let side=box(-146,y,24,64,10)
                gradient(side,[0x8d9abd,0xf1f6ff],5)
                edge(side,0x626f9f,2)
            }
        }
        gradient(shell,[0xc4ccdf,0xf9faff,0xffffff],74)
        edge(shell,0xffffff,4,0.75)
        group {
            shell.addClip()
            let split=Shape()
            split.move(to:NSPoint(x:-139,y:80))
            split.line(to:NSPoint(x:-121,y:17))
            split.curve(to:NSPoint(x:-83,y:-11),controlPoint1:NSPoint(x:-116,y:-3),controlPoint2:NSPoint(x:-106,y:-11))
            split.line(to:NSPoint(x:83,y:-11))
            split.curve(to:NSPoint(x:121,y:17),controlPoint1:NSPoint(x:106,y:-11),controlPoint2:NSPoint(x:116,y:-3))
            split.line(to:NSPoint(x:139,y:80))
            split.move(to:NSPoint(x:0,y:-11));split.line(to:NSPoint(x:0,y:n<=32 ? 275 : 210))
            split.lineCapStyle = .round
            group(0,-4) {edge(split,0xffffff,10)}
            edge(split,0x46506c,n<=32 ? 14:5)
        }
        if n>32 {
            gradient(box(-28,31,56,191,25),[0xb2bacc,0x949cb0])
            gradient(box(-24,36,48,180,21),[0xffffff,0xcad1e1])
            paint(box(-11,52,22,50,11),0x6f7791)
            gradient(box(-8,56,16,44,8),[0xe7eaff,0xffffff])
        }
        let wheel=box(-25,112,50,103,24)
        paint(wheel,0x14192a)
        gradient(box(-17,119,34,89,16),[0x171b2e,0x42485e,0x171b2e],8)
        if n>=128 {
            for i in 0..<7 {paint(box(-13,132+CGFloat(i)*10,26,3,1.5),0x090b1b,0.72)}
        }
        if n>32 {paint(box(-11,231,22,5,2.5),0x363e60)}
    }
}
for side in [16,32,128,256,512] {
    for multiplier in [1,2] {
        let n=side*multiplier
        if n>512 {continue}
        let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,
            hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context=NSGraphicsContext(bitmapImageRep:image)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current=context
        scale=CGFloat(n)/1024
        context.cgContext.scaleBy(x:scale,y:scale)
        let plate=box(100,100,824,824,190)
        cast(plate,14,24,0.34)
        gradient(plate,[0x242957,0x4454cb,0x8694ff],68)
        edge(plate,0xffffff,4,0.22)
        keyboard(n);mouse(n)
        NSGraphicsContext.restoreGraphicsState()
        let suffix = multiplier == 2 ? "@2x" : ""
        try image.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("icon_\(side)x\(side)"+suffix+".png"))
    }
}
