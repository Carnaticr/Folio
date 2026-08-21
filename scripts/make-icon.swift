#!/usr/bin/env swift
// Draws Folio's app icon (a dog-eared page on the app's terracotta accent) and
// writes every size the macOS asset catalogue needs.
//
//   ./scripts/make-icon.swift [output-appiconset-dir]
//
// Edit the constants below to restyle the icon, then re-run.

import AppKit

let canvas: CGFloat = 1024
let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath + "/Folio/Resources/Assets.xcassets/AppIcon.appiconset"

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

let bgTop     = srgb(244, 152, 116)
let bgBottom  = srgb(206,  86,  58)
let pageTop   = srgb(255, 255, 255)
let pageBot   = srgb(246, 242, 239)
let foldColor = srgb(226, 216, 208)
let titleInk  = srgb(214,  94,  62)
let bodyInk   = srgb(201, 193, 186)

/// Apple-style squircle (superellipse), n=5.
func squircle(_ rect: CGRect, n: CGFloat = 5) -> NSBezierPath {
    let p = NSBezierPath()
    let a = rect.width / 2, b = rect.height / 2
    let steps = 1440
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = rect.midX + a * copysign(pow(abs(ct), 2 / n), ct)
        let y = rect.midY + b * copysign(pow(abs(st), 2 / n), st)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.line(to: CGPoint(x: x, y: y))
    }
    p.close()
    return p
}

func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                 xRadius: h / 2, yRadius: h / 2).fill()
}

// MARK: - Draw the 1024pt master

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Rounded body, inset on Apple's 824/1024 icon grid.
let body = CGRect(x: 100, y: 108, width: 824, height: 824)
let shape = squircle(body)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.shadowBlurRadius = 26
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.set()
NSColor.black.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

shape.addClip()
NSGradient(starting: bgTop, ending: bgBottom)!.draw(in: body, angle: -90)
// Soft sheen across the top.
NSGradient(starting: NSColor.white.withAlphaComponent(0.20), ending: NSColor.white.withAlphaComponent(0))!
    .draw(in: CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)
NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Page with a dog-eared top-right corner.
let x0: CGFloat = 316, x1: CGFloat = 708
let y0: CGFloat = 268, y1: CGFloat = 772
let fold: CGFloat = 132
let r: CGFloat = 20, rf: CGFloat = 10

let p1 = CGPoint(x: x0, y: y0), p2 = CGPoint(x: x0, y: y1)
let p3 = CGPoint(x: x1 - fold, y: y1), p4 = CGPoint(x: x1, y: y1 - fold)
let p5 = CGPoint(x: x1, y: y0)

let page = NSBezierPath()
page.move(to: CGPoint(x: x0, y: (y0 + y1) / 2))
page.appendArc(from: p2, to: p3, radius: r)
page.appendArc(from: p3, to: p4, radius: rf)
page.appendArc(from: p4, to: p5, radius: rf)
page.appendArc(from: p5, to: p1, radius: r)
page.appendArc(from: p1, to: p2, radius: r)
page.close()

let pageShadow = NSShadow()
pageShadow.shadowOffset = NSSize(width: 0, height: -10)
pageShadow.shadowBlurRadius = 24
pageShadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
pageShadow.set()
NSColor.white.setFill()
page.fill()

NSGraphicsContext.restoreGraphicsState()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

page.addClip()
NSGradient(starting: pageTop, ending: pageBot)!
    .draw(in: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), angle: -90)

// The folded flap: the cut corner reflected back onto the page.
let flap = NSBezierPath()
flap.move(to: p3)
flap.line(to: p4)
flap.line(to: CGPoint(x: x1 - fold, y: y1 - fold))
flap.close()
foldColor.setFill()
flap.fill()

// Text: an accent-coloured title rule, then body rules.
let lx = x0 + 52
bar(lx, 636, 196, 34, titleInk)
for (i, w) in [CGFloat(300), 300, 254, 300, 188].enumerated() {
    bar(lx, 560 - CGFloat(i) * 54, w, 24, bodyInk)
}
NSGraphicsContext.restoreGraphicsState()

// MARK: - Emit every catalogue size

let master = NSImage(size: NSSize(width: canvas, height: canvas))
master.addRepresentation(rep)

let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

for (name, px) in sizes {
    let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    out.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
    NSGraphicsContext.current?.imageInterpolation = .high
    master.draw(in: CGRect(x: 0, y: 0, width: px, height: px),
                from: CGRect(x: 0, y: 0, width: canvas, height: canvas),
                operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let data = out.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
    print("wrote \(name).png (\(px)x\(px))")
}
