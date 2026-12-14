import Cocoa
import CoreGraphics

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

let rect = CGRect(x: 0, y: 0, width: size, height: size)
let pad: CGFloat = 88
let cardRect = rect.insetBy(dx: pad, dy: pad)
let radius: CGFloat = 190

// 1. Soft drop shadow + macOS squircle card
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor(calibratedWhite: 0, alpha: 0.45).cgColor)
let squircle = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)
NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.14, alpha: 1.0).setFill()
squircle.fill()
cg.restoreGState()

// Clip to squircle for all interior artwork
cg.saveGState()
squircle.addClip()

// 2. Deep midnight-obsidian to slate-navy gradient
let bgColors = [
    NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.12, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.22, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.05, green: 0.18, blue: 0.20, alpha: 1.0).cgColor,
] as CFArray
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
cg.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
    end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
    options: []
)

// 3. Subtle radial emerald-cyan ambient glow in center
let glowColors = [
    NSColor(calibratedRed: 0.06, green: 0.78, blue: 0.65, alpha: 0.34).cgColor,
    NSColor(calibratedRed: 0.02, green: 0.65, blue: 0.85, alpha: 0.12).cgColor,
    NSColor(calibratedRed: 0.02, green: 0.65, blue: 0.85, alpha: 0.0).cgColor,
] as CFArray
let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0])!
let center = CGPoint(x: size / 2, y: size / 2)
cg.drawRadialGradient(glowGrad, startCenter: center, startRadius: 10, endCenter: center, endRadius: 360, options: [])

// 4. Dual glowing routing orbits / arcs (representing 2-tier router: FreeLLMAPI + 9Router)
func drawArcRing(radius r: CGFloat, lineWidth: CGFloat, color: NSColor, glow: NSColor) {
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 24, color: glow.cgColor)
    cg.setStrokeColor(color.cgColor)
    cg.setLineWidth(lineWidth)
    cg.setLineCap(.round)
    cg.addArc(center: center, radius: r, startAngle: 0.28, endAngle: .pi - 0.28, clockwise: false)
    cg.strokePath()
    cg.addArc(center: center, radius: r, startAngle: .pi + 0.28, endAngle: 2 * .pi - 0.28, clockwise: false)
    cg.strokePath()
    cg.restoreGState()
}

drawArcRing(
    radius: 255,
    lineWidth: 26,
    color: NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 0.95),
    glow: NSColor(calibratedRed: 0.06, green: 0.85, blue: 0.60, alpha: 0.8)
)
drawArcRing(
    radius: 175,
    lineWidth: 22,
    color: NSColor(calibratedRed: 0.02, green: 0.71, blue: 0.83, alpha: 0.95),
    glow: NSColor(calibratedRed: 0.02, green: 0.82, blue: 0.96, alpha: 0.8)
)

// 5. Left & Right luminous gateway endpoint nodes
func drawNode(at pt: CGPoint, r: CGFloat, color: NSColor) {
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 22, color: color.cgColor)
    cg.setFillColor(color.cgColor)
    cg.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
    cg.setFillColor(NSColor.white.withAlphaComponent(0.92).cgColor)
    let ir = r * 0.45
    cg.fillEllipse(in: CGRect(x: pt.x - ir, y: pt.y - ir, width: ir * 2, height: ir * 2))
    cg.restoreGState()
}

drawNode(at: CGPoint(x: center.x - 255, y: center.y), r: 30, color: NSColor(calibratedRed: 0.06, green: 0.82, blue: 0.58, alpha: 1))
drawNode(at: CGPoint(x: center.x + 255, y: center.y), r: 30, color: NSColor(calibratedRed: 0.04, green: 0.78, blue: 0.92, alpha: 1))

// 6. Central crisp lightning bolt emblem
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -6), blur: 28, color: NSColor(calibratedRed: 0.2, green: 0.95, blue: 0.85, alpha: 0.75).cgColor)
let bolt = CGMutablePath()
bolt.move(to: CGPoint(x: center.x + 24, y: center.y + 132))
bolt.addLine(to: CGPoint(x: center.x - 86, y: center.y - 10))
bolt.addLine(to: CGPoint(x: center.x - 10, y: center.y - 10))
bolt.addLine(to: CGPoint(x: center.x - 32, y: center.y - 132))
bolt.addLine(to: CGPoint(x: center.x + 86, y: center.y + 12))
bolt.addLine(to: CGPoint(x: center.x + 8, y: center.y + 12))
bolt.closeSubpath()

cg.addPath(bolt)
cg.clip()
let boltColors = [
    NSColor.white.cgColor,
    NSColor(calibratedRed: 0.72, green: 0.98, blue: 0.94, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.16, green: 0.88, blue: 0.74, alpha: 1.0).cgColor,
] as CFArray
let boltGrad = CGGradient(colorsSpace: colorSpace, colors: boltColors, locations: [0.0, 0.55, 1.0])!
cg.drawLinearGradient(
    boltGrad,
    start: CGPoint(x: center.x, y: center.y + 140),
    end: CGPoint(x: center.x, y: center.y - 140),
    options: []
)
cg.restoreGState()

// 7. Subtle glass top rim highlight
let rim = NSBezierPath(roundedRect: cardRect.insetBy(dx: 2, dy: 2), xRadius: radius - 2, yRadius: radius - 2)
rim.lineWidth = 4
NSColor.white.withAlphaComponent(0.18).setStroke()
rim.stroke()

cg.restoreGState()
NSGraphicsContext.restoreGraphicsState()

let outPath = "/Users/chloe/Documents/Project/router/router-control-app/AppIcon-1024.png"
let pngData = rep.representation(using: .png, properties: [:])!
try! pngData.write(to: URL(fileURLWithPath: outPath))
print("Rendered \(outPath)")
