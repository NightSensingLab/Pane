import Cocoa

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
func rgb(_ value: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16)/255, green: CGFloat((value >> 8)&255)/255,
            blue:CGFloat(value&255)/255, alpha:1)
}
func drawIcon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:pixels, pixelsHigh:pixels,
        bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false,
        colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
    func pane(_ rect: NSRect, _ radius: CGFloat, _ a: Int, _ b: Int, _ shadowSize: CGFloat) {
        let outline = NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = shadowSize
        shadow.shadowOffset = NSSize(width:0,height:-shadowSize * 0.55)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
        shadow.set()
        rgb(b).setFill()
        outline.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting:rgb(a),ending:rgb(b))!.draw(in:outline,angle:-68)
        NSColor.white.withAlphaComponent(0.27).setStroke()
        outline.lineWidth = 4
        outline.stroke()
    }
    pane(NSRect(x:100,y:100,width:824,height:824),186,0x54ACFF,0x2544DA,26)
    pane(NSRect(x:224,y:244,width:264,height:536),51,0xFFFFFF,0xD9F0FF,15)
    pane(NSRect(x:536,y:536,width:264,height:244),51,0xEDF9FF,0xBBE4FF,15)
    pane(NSRect(x:536,y:244,width:264,height:244),51,0xA4E6FF,0x68BBFF,15)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using:.png, properties:[:])!
}
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try drawIcon(points * scale).write(to:folder.appendingPathComponent(name))
    }
}
