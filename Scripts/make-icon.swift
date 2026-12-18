// Draws NotchHub's app icon: a dark squircle with a notch and a glowing island of section colours.
// Usage: swift Scripts/make-icon.swift <output.png>   (1024×1024)
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }

// Body: macOS icon grid leaves ~100 px margin; continuous-corner rounded square.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: rgb(0, 0, 0, 0.45))
ctx.addPath(bodyPath)
ctx.setFillColor(rgb(0.09, 0.09, 0.11))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()
let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [rgb(0.17, 0.16, 0.22), rgb(0.05, 0.05, 0.07)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

// The notch, hanging from the top edge.
let notch = CGPath(roundedRect: CGRect(x: 332, y: 790, width: 360, height: 180), cornerWidth: 60, cornerHeight: 60, transform: nil)
ctx.addPath(notch)
ctx.setFillColor(rgb(0, 0, 0))
ctx.fillPath()

// The island: a wide pill below it, glowing.
let island = CGRect(x: 212, y: 420, width: 600, height: 190)
let islandPath = CGPath(roundedRect: island, cornerWidth: 95, cornerHeight: 95, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 60, color: rgb(0.55, 0.5, 1, 0.55))
ctx.addPath(islandPath)
ctx.setFillColor(rgb(0, 0, 0))
ctx.fillPath()
ctx.restoreGState()

// Section colours as dots inside the island: calendar, music, tasks, claude, github.
let colours = [rgb(0.40, 0.62, 1.0), rgb(1.0, 0.42, 0.62), rgb(1.0, 0.80, 0.30), rgb(0.85, 0.47, 0.34), rgb(0.70, 0.62, 1.0)]
for (i, c) in colours.enumerated() {
    let x = 300 + CGFloat(i) * 106
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 22, color: c)
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: x - 34, y: 481, width: 68, height: 68))
    ctx.restoreGState()
}

// A thin progress line under the island.
ctx.setFillColor(rgb(1, 1, 1, 0.14))
ctx.addPath(CGPath(roundedRect: CGRect(x: 262, y: 330, width: 500, height: 16), cornerWidth: 8, cornerHeight: 8, transform: nil))
ctx.fillPath()
ctx.setFillColor(rgb(0.35, 0.85, 0.95))
let line = CGPath(roundedRect: CGRect(x: 262, y: 330, width: 300, height: 16), cornerWidth: 8, cornerHeight: 8, transform: nil)
ctx.addPath(line)
ctx.fillPath()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
