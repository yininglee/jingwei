import AppKit

let canvas = NSImage(size: NSSize(width: 1024, height: 1024))
canvas.lockFocus()
let tile = NSBezierPath(roundedRect: NSRect(x: 85, y: 85, width: 854, height: 854), xRadius: 196, yRadius: 196)
NSColor(srgbRed: 0.16, green: 0.34, blue: 0.84, alpha: 1).setFill()
tile.fill()

let points = [NSPoint(x: 322, y: 512), NSPoint(x: 661, y: 687), NSPoint(x: 661, y: 337)]
let lines = NSBezierPath()
lines.lineWidth = 25
lines.lineCapStyle = .round
lines.move(to: points[1])
lines.line(to: points[0])
lines.line(to: points[2])
NSColor(srgbRed: 0.74, green: 0.83, blue: 1, alpha: 1).setStroke()
lines.stroke()
for (index, point) in points.enumerated() {
    let radius: CGFloat = index == 0 ? 66 : 50
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: point.x - radius, y: point.y - radius,
                                width: radius * 2, height: radius * 2)).fill()
}
canvas.unlockFocus()

guard let tiff = canvas.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Unable to render the app icon")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
