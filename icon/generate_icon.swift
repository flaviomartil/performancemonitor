import AppKit
import CoreGraphics

// Usage: swift generate_icon.swift out.png
// A glowing ring gauge with a live sparkline, on the dashboard's dark surface.
// Colours are the default theme's: CPU blue, memory violet, GPU cyan.

let size: CGFloat = 1024
let rect = CGRect(x: 0, y: 0, width: size, height: size)
let space = CGColorSpaceCreateDeviceRGB()

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("no context") }

// Squircle background with a soft top-left light, like a card in the app.
let corner = size * 0.225
ctx.addPath(CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil))
ctx.clip()
ctx.setFillColor(rgb(0x0B0D12))
ctx.fill(rect)
let bg = CGGradient(colorsSpace: space, colors: [rgb(0x1D212C), rgb(0x0B0D12)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(bg, startCenter: CGPoint(x: size * 0.3, y: size * 0.78), startRadius: 0,
                       endCenter: CGPoint(x: size * 0.3, y: size * 0.78), endRadius: size * 0.95, options: [])

let center = CGPoint(x: size / 2, y: size / 2)
let radius = size * 0.335
let lineWidth = size * 0.085

// Track: the full ring, faint.
ctx.setLineWidth(lineWidth)
ctx.setLineCap(.round)
ctx.setStrokeColor(rgb(0xF2F4F8, 0.07))
ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Value arc: 270° gap at the bottom-left, drawn as short segments so the colour
// can sweep blue → violet → cyan along it. Glow underneath first.
let start = CGFloat.pi * 1.25          // 225°, bottom-left
let sweep = CGFloat.pi * 1.5           // 270° clockwise to bottom-right
let stops: [UInt32] = [0x4C9AFF, 0xA78BFA, 0x2DD4EE]
func color(at t: CGFloat) -> CGColor {
    let scaled = t * CGFloat(stops.count - 1)
    let i = min(Int(scaled), stops.count - 2)
    let f = scaled - CGFloat(i)
    func comp(_ h: UInt32, _ s: UInt32) -> CGFloat { CGFloat((h >> s) & 0xFF) / 255 }
    let a = stops[i], b = stops[i + 1]
    return CGColor(red: comp(a, 16) + (comp(b, 16) - comp(a, 16)) * f,
                   green: comp(a, 8) + (comp(b, 8) - comp(a, 8)) * f,
                   blue: comp(a, 0) + (comp(b, 0) - comp(a, 0)) * f, alpha: 1)
}
let segments = 180
func drawArc(glow: Bool) {
    for s in 0..<segments {
        let t0 = CGFloat(s) / CGFloat(segments), t1 = CGFloat(s + 1) / CGFloat(segments)
        let a0 = start - sweep * t0, a1 = start - sweep * min(t1 + 0.004, 1)
        ctx.setStrokeColor(color(at: t0))
        ctx.setLineCap(s == 0 || s == segments - 1 ? .round : .butt)
        ctx.addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: true)
        ctx.strokePath()
    }
}
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: size * 0.06, color: rgb(0x4C9AFF, 0.75))
drawArc(glow: true)
ctx.restoreGState()
drawArc(glow: false)

// Sparkline inside the ring, with a glowing end dot.
let pts: [CGFloat] = [0.18, 0.30, 0.22, 0.46, 0.38, 0.58, 0.50, 0.74, 0.64, 0.88]
let w = size * 0.36, h = size * 0.2
let origin = CGPoint(x: size / 2 - w / 2, y: size / 2 - h / 2 - size * 0.01)
let path = CGMutablePath()
var last = CGPoint.zero
for (i, v) in pts.enumerated() {
    let p = CGPoint(x: origin.x + w * CGFloat(i) / CGFloat(pts.count - 1), y: origin.y + h * v)
    i == 0 ? path.move(to: p) : path.addLine(to: p)
    last = p
}
ctx.setLineJoin(.round)
ctx.setLineCap(.round)
ctx.setLineWidth(size * 0.03)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: size * 0.035, color: rgb(0x2DD4EE, 0.8))
ctx.setStrokeColor(rgb(0xF2F4F8))
ctx.addPath(path)
ctx.strokePath()
ctx.restoreGState()
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: size * 0.05, color: rgb(0x2DD4EE, 1))
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: last.x - size * 0.024, y: last.y - size * 0.024, width: size * 0.048, height: size * 0.048))
ctx.restoreGState()

// Hairline edge, as on the app's cards.
ctx.resetClip()
ctx.setLineWidth(size * 0.004)
ctx.setStrokeColor(rgb(0xF2F4F8, 0.10))
ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: size * 0.002, dy: size * 0.002), cornerWidth: corner, cornerHeight: corner, transform: nil))
ctx.strokePath()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("failed to encode PNG")
}
let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try pngData.write(to: outputURL)
print("Wrote \(outputURL.path)")
