#!/usr/bin/env swift
// Rendert den Ring des App-Icons freigestellt (transparent) für den Startbildschirm.
// Aufruf: swift tools/render-launch-ring.swift [Ausgabeordner]
// Geometrie und Farben wie tools/render-app-icon.swift; Spur neutral halbtransparent,
// damit sie auf hellem wie dunklem Papier leise bleibt.
import AppKit
import CoreGraphics

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "iOS/Assets.xcassets/LaunchRing.imageset"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
let copper = rgb(0.72, 0.45, 0.30)
let sage = rgb(0.49, 0.62, 0.53)
let track = rgb(0.5, 0.48, 0.45, 0.16)
func deg(_ d: CGFloat) -> CGFloat { d * .pi / 180 }

// Punktgröße 96 pt; Ring füllt sie wie im Icon-Verhältnis (Radius 0.285, Linie 0.062 bezogen auf 1024).
let points: CGFloat = 96
for scale in [1, 2, 3] {
    let s = points * CGFloat(scale)
    let ctx = CGContext(data: nil, width: Int(s), height: Int(s), bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let unit = s / (0.285 * 2 + 0.062 + 0.01)      // Ring + Linienbreite + Luft
    let radius = unit * 0.285, line = unit * 0.062
    let c = CGPoint(x: s / 2, y: s / 2)
    ctx.setLineCap(.round); ctx.setLineWidth(line)
    ctx.setStrokeColor(track)
    ctx.addArc(center: c, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false); ctx.strokePath()
    let top = deg(90), gap = deg(16), work = deg(232), rest = deg(360) - work - 2 * gap
    func arc(_ col: CGColor, _ from: CGFloat, _ sweep: CGFloat) {
        ctx.setStrokeColor(col); ctx.addArc(center: c, radius: radius, startAngle: from, endAngle: from - sweep, clockwise: true); ctx.strokePath()
    }
    arc(copper, top - gap / 2, work)
    arc(sage, top - gap / 2 - work - gap, rest)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let name = scale == 1 ? "LaunchRing.png" : "LaunchRing@\(scale)x.png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name)"))
    print("geschrieben: \(dir)/\(name)")
}
