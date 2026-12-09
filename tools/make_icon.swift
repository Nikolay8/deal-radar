// Generates the app icon (price tag with a % sign). Run from the project root:
//   swift tools/make_icon.swift
//   iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns && rm -rf Resources/AppIcon.iconset
import AppKit

let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}

// Background: macOS-style rounded square
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
ctx.saveGState()
let shadow = NSShadow(); shadow.shadowColor = c(0x000000, 0.35); shadow.shadowBlurRadius = 24; shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
c(0x1b2838).setFill(); bg.fill()
ctx.restoreGState()
ctx.saveGState()
bg.addClip()
NSGradient(colors: [c(0x2f5573), c(0x1b2838), c(0x0d1620)], atLocations: [0, 0.55, 1], colorSpace: .deviceRGB)!
    .draw(in: rect, angle: -60)
// soft light blob
NSGradient(colors: [c(0x66c0f4, 0.28), c(0x66c0f4, 0)])!
    .draw(fromCenter: CGPoint(x: 330, y: 800), radius: 0, toCenter: CGPoint(x: 330, y: 800), radius: 520, options: [])
ctx.restoreGState()

// Price tag, rotated
ctx.saveGState()
ctx.translateBy(x: S / 2 + 10, y: S / 2 - 5)
ctx.rotate(by: -.pi / 9)
let inset: CGFloat = 26
let tag = NSBezierPath()
tag.move(to: CGPoint(x: -105 + inset, y: 165 - inset))
tag.line(to: CGPoint(x: 250 - inset, y: 165 - inset))
tag.line(to: CGPoint(x: 250 - inset, y: -165 + inset))
tag.line(to: CGPoint(x: -105 + inset, y: -165 + inset))
tag.line(to: CGPoint(x: -285 + inset, y: 0))
tag.close()
tag.lineJoinStyle = .round; tag.lineWidth = inset * 2
let tshadow = NSShadow(); tshadow.shadowColor = c(0x000000, 0.45); tshadow.shadowBlurRadius = 30; tshadow.shadowOffset = NSSize(width: 0, height: -16)
ctx.saveGState(); tshadow.set(); c(0x8bc31a).setFill(); c(0x8bc31a).setStroke(); tag.fill(); tag.stroke(); ctx.restoreGState()
// gradient fill clipped to tag
ctx.saveGState()
let outline = tag.cgPath.copy(strokingWithWidth: tag.lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)
ctx.addPath(tag.cgPath); ctx.addPath(outline); ctx.clip()
NSGradient(colors: [c(0xb6e23a), c(0x6fa80f)])!.draw(in: CGRect(x: -300, y: -200, width: 600, height: 400), angle: -70)
ctx.restoreGState()
// hole
let hole = NSBezierPath(ovalIn: CGRect(x: -215, y: -38, width: 76, height: 76))
c(0x1b2838).setFill(); hole.fill()
// % sign
let para = NSMutableParagraphStyle(); para.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 300, weight: .black),
    .foregroundColor: c(0x10202e),
    .paragraphStyle: para]
let str = NSAttributedString(string: "%", attributes: attrs)
str.draw(in: CGRect(x: -60, y: -190, width: 320, height: 360))
ctx.restoreGState()
img.unlockFocus()

// Export iconset
let fm = FileManager.default
let iconset = "Resources/AppIcon.iconset"
try? fm.removeItem(atPath: iconset)
try fm.createDirectory(atPath: iconset, withIntermediateDirectories: true)
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
func save(_ px: Int, _ name: String) {
    let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
    NSGraphicsContext.current?.imageInterpolation = .high
    rep.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(iconset)/\(name).png"))
}
for (px, name) in [(16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"), (64, "icon_32x32@2x"), (128, "icon_128x128"),
                   (256, "icon_128x128@2x"), (256, "icon_256x256"), (512, "icon_256x256@2x"), (512, "icon_512x512"), (1024, "icon_512x512@2x")] {
    save(px, name)
}
