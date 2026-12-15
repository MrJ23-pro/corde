import AppKit

let side: CGFloat = 1024
let output = CommandLine.arguments.dropFirst().first ?? "icon.png"

let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.current?.saveGraphicsState()
    shape.addClip()
    NSGradient(colors: [NSColor(red: 0.98, green: 0.62, blue: 0.42, alpha: 1),
                        NSColor(red: 0.93, green: 0.36, blue: 0.45, alpha: 1)])?
        .draw(in: tile, angle: 90)

    let rope = NSBezierPath()
    rope.move(to: NSPoint(x: 100, y: 330))
    rope.curve(to: NSPoint(x: 924, y: 330), controlPoint1: NSPoint(x: 360, y: 430), controlPoint2: NSPoint(x: 664, y: 430))
    rope.lineWidth = 14
    NSColor(white: 1, alpha: 0.95).setStroke()
    rope.stroke()

    func card(_ rect: NSRect, angle: CGFloat, fill: NSColor) {
        NSGraphicsContext.current?.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: rect.midX, yBy: rect.minY)
        transform.rotate(byDegrees: angle)
        transform.translateX(by: -rect.midX, yBy: -rect.minY)
        transform.concat()

        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
        shadow.shadowBlurRadius = 26
        shadow.shadowOffset = NSSize(width: 0, height: -14)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 34, yRadius: 34).fill()
        NSShadow().set()

        fill.setFill()
        NSBezierPath(roundedRect: rect.insetBy(dx: 22, dy: 22), xRadius: 18, yRadius: 18).fill()

        let peg = NSRect(x: rect.midX - 15, y: rect.minY - 52, width: 30, height: 88)
        NSColor(red: 0.80, green: 0.62, blue: 0.42, alpha: 1).setFill()
        NSBezierPath(roundedRect: peg, xRadius: 9, yRadius: 9).fill()
        NSGraphicsContext.current?.restoreGraphicsState()
    }

    card(NSRect(x: 230, y: 400, width: 250, height: 300), angle: -5,
         fill: NSColor(red: 0.36, green: 0.62, blue: 0.95, alpha: 1))
    card(NSRect(x: 545, y: 400, width: 250, height: 250), angle: 4,
         fill: NSColor(red: 0.99, green: 0.86, blue: 0.40, alpha: 1))
    NSGraphicsContext.current?.restoreGraphicsState()
    return true
}

guard let tiff = image.tiffRepresentation,
      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: output))
