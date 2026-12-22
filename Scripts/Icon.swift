import AppKit
let directory = URL(fileURLWithPath:CommandLine.arguments[1])
for base in [16,32,128,256,512] {
    for scale in 1...2 {
        let size = base*scale
        let canvas = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:canvas)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024)
        let shape = NSBezierPath(roundedRect:NSRect(x:90,y:90,width:844,height:844),xRadius:190,yRadius:190)
        NSGradient(starting:NSColor(red:0.055,green:0.13,blue:0.37,alpha:1),ending:NSColor(red:0.06,green:0.57,blue:0.98,alpha:1))!.draw(in:shape,angle:60)
        ctx.setLineCap(.round); ctx.setLineWidth(86)
        for i in 0..<2 {
            let y = CGFloat(340+i*176)
            ctx.setStrokeColor((i == 0 ? NSColor.cyan : NSColor.white).cgColor)
            ctx.move(to:CGPoint(x:264,y:y))
            ctx.addCurve(to: CGPoint(x:760,y:y+167),control1:CGPoint(x:515,y:y-42),control2:CGPoint(x:487,y:y+208))
            ctx.strokePath()
        }
        NSGraphicsContext.current = nil
        let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x":"") + ".png"
        try canvas.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(name))
    }
}
