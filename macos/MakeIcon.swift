import AppKit

func rgb(_ r: Double, _ g: Double, _ b: Double) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: NSRect(x:x, y:y, width:w, height:h), xRadius:r, yRadius:r).fill()
}
func render(_ size: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 86, y:86, width:852, height:852), xRadius:193, yRadius:193)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width:0, height:-12)
    shadow.shadowBlurRadius = 24
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.set()
    rgb(7, 45, 59).setFill(); tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: rgb(18, 117, 129), ending: rgb(12, 41, 63))!.draw(in: tile, angle: -72)
    NSColor.white.withAlphaComponent(0.22).setStroke(); tile.lineWidth = 5; tile.stroke()
    rounded(284,197,456,580,80,rgb(5,48,66))
    rounded(284,214,456,580,80,rgb(198,226,217))
    rounded(284,230,456,564,80,rgb(247,254,249))
    rounded(380,710,264,95,34,rgb(12,83,98))
    rounded(400,732,224,86,30,rgb(90,230,184))
    rounded(459,762,106,82,32,rgb(90,230,184))
    rounded(475,790,74,23,11,rgb(12,83,98))
    let ink = rgb(15,86,97)
    let center = NSPoint(x:512,y:373)
    for radius in [116.0,215.0] {
        let arc = NSBezierPath()
        arc.appendArc(withCenter:center, radius:radius, startAngle:48, endAngle:132)
        arc.lineWidth = size <= 32 ? 57 : 47; arc.lineCapStyle = .round
        ink.setStroke(); arc.stroke()
    }
    ink.setFill(); NSBezierPath(ovalIn:NSRect(x:473,y:334,width:78,height:78)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using:.png, properties:[:])!
}
for n in [16,32,128,256,512] {
    for s in [1,2] {
        let file = "AppIcon.iconset/icon_\(n)x\(n)" + (s==2 ? "@2x" : "") + ".png"
        try render(n*s).write(to:URL(fileURLWithPath:file))
    }
}
