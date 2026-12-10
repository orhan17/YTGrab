// Renders the app icon. Run from the repo root: swift scripts/make-icon.swift
// Writes Resources/AppIcon.icns and docs/icon.png.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
}

func context(_ side: Int) -> CGContext {
    CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

func drawIcon() -> CGImage {
    let ctx = context(1024)
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0, 0, 0, 0.35))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0.6, 0.08, 0.12))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([color(1.0, 0.42, 0.30), color(0.74, 0.08, 0.20)]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: []
    )
    ctx.drawLinearGradient(
        gradient([color(1, 1, 1, 0.16), color(1, 1, 1, 0)]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: []
    )
    ctx.restoreGState()

    // A down arrow dropping into a tray.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0.3, 0, 0.05, 0.45))
    ctx.setFillColor(color(1, 1, 1))
    ctx.setStrokeColor(color(1, 1, 1))
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)

    let shaft = CGRect(x: 462, y: 470, width: 100, height: 310)
    ctx.addPath(CGPath(roundedRect: shaft, cornerWidth: 50, cornerHeight: 50, transform: nil))
    ctx.fillPath()

    ctx.setLineWidth(40)
    ctx.move(to: CGPoint(x: 330, y: 530))
    ctx.addLine(to: CGPoint(x: 694, y: 530))
    ctx.addLine(to: CGPoint(x: 512, y: 330))
    ctx.closePath()
    ctx.drawPath(using: .fillStroke)

    ctx.setLineWidth(64)
    ctx.move(to: CGPoint(x: 262, y: 360))
    ctx.addLine(to: CGPoint(x: 262, y: 236))
    ctx.addLine(to: CGPoint(x: 762, y: 236))
    ctx.addLine(to: CGPoint(x: 762, y: 360))
    ctx.strokePath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

func scaled(_ image: CGImage, to side: Int) -> CGImage {
    let ctx = context(side)
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try data.write(to: url)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let icon = drawIcon()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try writePNG(scaled(icon, to: base), to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try writePNG(scaled(icon, to: base * 2), to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()

try FileManager.default.createDirectory(at: root.appendingPathComponent("docs"), withIntermediateDirectories: true)
try writePNG(scaled(icon, to: 256), to: root.appendingPathComponent("docs/icon.png"))
print(iconutil.terminationStatus == 0 ? "wrote Resources/AppIcon.icns and docs/icon.png" : "iconutil failed")
