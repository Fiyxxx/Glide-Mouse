import AppKit

// draws the 1024px app icon: dark squircle with a light mouse whose scroll wheel glides
let size: CGFloat = 1024
let ink = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.115, alpha: 1)
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    ink.setFill()
    NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185).fill()
    NSColor(white: 1, alpha: 0.09).setStroke()
    let edge = NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 183, yRadius: 183)
    edge.lineWidth = 4
    edge.stroke()

    // mouse body
    let body = NSRect(x: 372, y: 262, width: 280, height: 500)
    NSColor(white: 0.9, alpha: 1).setFill()
    NSBezierPath(roundedRect: body, xRadius: 140, yRadius: 140).fill()

    // button split
    ink.setStroke()
    let split = NSBezierPath()
    split.move(to: NSPoint(x: 372, y: 560))
    split.line(to: NSPoint(x: 652, y: 560))
    split.move(to: NSPoint(x: 512, y: 560))
    split.line(to: NSPoint(x: 512, y: 762))
    split.lineWidth = 16
    split.stroke()

    // scroll wheel
    ink.setFill()
    NSBezierPath(roundedRect: NSRect(x: 488, y: 600, width: 48, height: 96), xRadius: 24, yRadius: 24).fill()
    return true
}
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
