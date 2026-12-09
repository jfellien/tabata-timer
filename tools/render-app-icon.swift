#!/usr/bin/env swift
// Rendert das App-Icon (1024×1024, opak, ohne Alpha, ohne abgerundete Ecken).
// Aufruf: swift tools/render-app-icon.swift [Ausgabepfad]
// Farben entsprechen iOS/Theme.swift (graphite, copper, sage).
import AppKit
import CoreGraphics

let size = 1024
let out = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "iOS/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

let space = CGColorSpace(name: CGColorSpace.sRGB)!
// noneSkipLast => kein Alphakanal im Ergebnis
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
let graphite = rgb(0.10, 0.105, 0.11)
let graphiteLift = rgb(0.17, 0.172, 0.178)
let copper = rgb(0.72, 0.45, 0.30)
let sage = rgb(0.49, 0.62, 0.53)
let trackColor = rgb(0.21, 0.205, 0.205)

let s = CGFloat(size)
let c = CGPoint(x: s / 2, y: s / 2)

// Hintergrund: Graphit mit sanftem Licht von oben
ctx.setFillColor(graphite); ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
let glow = CGGradient(colorsSpace: space, colors: [graphiteLift, graphite] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: s / 2, y: s * 0.62), startRadius: 0,
                       endCenter: CGPoint(x: s / 2, y: s * 0.62), endRadius: s * 0.62, options: [.drawsAfterEndLocation])

// Ring: radius so gewählt, dass er auch in der runden Watch-Maske Luft hat
let radius = s * 0.285
let line = s * 0.062
ctx.setLineCap(.round)
ctx.setLineWidth(line)

// leise Spur des vollen Kreises
ctx.setStrokeColor(trackColor)
ctx.addArc(center: c, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Winkel: 12 Uhr = .pi/2, im Uhrzeigersinn = abnehmender Winkel (CG-Koordinaten, y nach oben)
func deg(_ d: CGFloat) -> CGFloat { d * .pi / 180 }
let top = deg(90)
let gap = deg(16)                     // Abstand zwischen den Bögen (inkl. Kappen)
let workSweep = deg(232)              // Kupfer: Arbeitsphase
let restSweep = deg(360) - workSweep - 2 * gap  // Salbei: Pause

func arc(_ color: CGColor, from: CGFloat, sweep: CGFloat) {
    ctx.setStrokeColor(color)
    ctx.addArc(center: c, radius: radius, startAngle: from, endAngle: from - sweep, clockwise: true)
    ctx.strokePath()
}
arc(copper, from: top - gap / 2, sweep: workSweep)
arc(sage, from: top - gap / 2 - workSweep - gap, sweep: restSweep)

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
let data = rep.representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: out))
print("geschrieben: \(out)")
