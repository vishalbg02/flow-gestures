import AppKit
for file in CommandLine.arguments.dropFirst() {
    let icon = NSWorkspace.shared.icon(forFile:file)
    let size = 122
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    icon.draw(in:NSRect(x:0,y:0,width:size,height:size))
    NSGraphicsContext.current = nil
    let visible = (0..<size).filter { (bitmap.colorAt(x:size/2,y:$0)?.alphaComponent ?? 0) > 0.5 }
    print(URL(fileURLWithPath:file).lastPathComponent,"center height:", visible.count, "of",size)
}
