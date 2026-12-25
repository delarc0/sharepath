// Produce all macOS icon sizes from the same vector drawing, without a design tool.
import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let navy = NSColor(srgbRed: 0.095, green: 0.14, blue: 0.33, alpha: 1)
let sky = NSColor(srgbRed: 0.17, green: 0.45, blue: 0.98, alpha: 1)
let mint = NSColor(srgbRed: 0.36, green: 1, blue: 0.83, alpha: 1)

func draw(pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12*scale), blur: 20*scale, color: navy.withAlphaComponent(0.35).cgColor)
    navy.setFill()
    tile.fill()
    context.restoreGState()
    NSGradient(starting: navy, ending: sky)!.draw(in: tile, angle: 65)
    tile.lineWidth = 6
    NSColor.white.withAlphaComponent(0.22).setStroke()
    tile.stroke()

    let folder = NSBezierPath()
    folder.move(to: NSPoint(x: 245, y: 560))
    folder.line(to: NSPoint(x: 245, y: 662))
    folder.curve(to: NSPoint(x: 308, y: 725), controlPoint1: NSPoint(x: 245, y: 702), controlPoint2: NSPoint(x: 270, y: 725))
    folder.line(to: NSPoint(x: 432, y: 725))
    folder.line(to: NSPoint(x: 503, y: 654))
    folder.line(to: NSPoint(x: 719, y: 654))
    folder.curve(to: NSPoint(x: 779, y: 594), controlPoint1: NSPoint(x: 750, y: 654), controlPoint2: NSPoint(x: 779, y: 630))
    folder.line(to: NSPoint(x: 779, y: 555))
    folder.close()
    mint.setFill()
    folder.fill()
    let face = NSBezierPath(roundedRect: NSRect(x: 224, y: 287, width: 576, height: 326), xRadius: 70, yRadius: 70)
    NSGradient(starting: NSColor(srgbRed: 0.79, green: 0.88, blue: 1, alpha: 1), ending: .white)!.draw(in: face, angle: 90)
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 371, y: 410))
    path.line(to: NSPoint(x: 460, y: 410))
    path.line(to: NSPoint(x: 546, y: 496))
    path.line(to: NSPoint(x: 649, y: 496))
    path.lineWidth = 36
    path.lineJoinStyle = .round
    sky.setStroke()
    path.stroke()
    for (x,y) in [(371,410),(649,496)] {
        let endpoint = NSBezierPath(ovalIn: NSRect(x: x-49, y: y-49, width: 98, height: 98))
        navy.setFill()
        endpoint.fill()
    }
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        try draw(pixels: size * scale).write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
