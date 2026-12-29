import AppKit

extension Check {
    static func checkMenu() {
        let unknown = MenuLevel.unknown
        let charging = MenuLevel.mouse(Battery(state:3,percent:nil,time:Date()))
        let levels = (0...100).map { (level:Int) in MenuLevel(percent:level,charging:false,detail:"\(level)%") }
        let pairs = Array(zip(levels,levels.reversed())) + [(unknown,unknown),(charging,.keyboard(.value(VBattery([88,2])!)))]
        for (top,bottom) in pairs {
            let image=MenuIcon.image(top,bottom)
            check(image.isTemplate && image.size==NSSize(width:25,height:22))
            check(image.accessibilityDescription == "鼠标 " + top.detail + "，键盘 " + bottom.detail)
            image.isTemplate=false
            for scale in [1,2] {
                let w=25*scale, h=22*scale
                let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,
                    hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:w*4,bitsPerPixel:32)!
                rep.size=image.size
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)!
                let rect=NSRect(origin:.zero,size:image.size)
                NSGraphicsContext.current!.cgContext.clear(rect)
                image.draw(in:rect)
                NSGraphicsContext.restoreGraphicsState()
                func coverage(_ cols:Range<Int>, _ rows:Range<Int>) -> Int {
                    var sum=0
                    for y in (rows.lowerBound*scale)..<(rows.upperBound*scale) {
                        for x in (cols.lowerBound*scale)..<(cols.upperBound*scale) {
                            sum += Int(rep.bitmapData![(y*w+x)*4+3])
                        }
                    }
                    return sum
                }
                // Both pictograms and both readings must be visible. A
                // clear central gutter prevents the two rows merging.
                for rows in [0..<11,11..<22] {
                    check(coverage(0..<9,rows)>0)
                    check(coverage(9..<25,rows)>0)
                }
                check(coverage(0..<25,11..<12)==0)
            }
        }
    }
}
