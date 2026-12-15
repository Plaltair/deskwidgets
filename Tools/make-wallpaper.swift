#!/usr/bin/env swift
// Draws the neutral light wallpaper of the README pictures: `swift Tools/make-wallpaper.swift out.png 1680 1050 [scale]`
// A soft white-to-grey ground with a few very wide, faint lights, like the light macOS wallpapers.
import AppKit

let args = CommandLine.arguments
guard args.count >= 4, let width = Int(args[2]), let height = Int(args[3]) else {
    FileHandle.standardError.write(Data("usage: make-wallpaper.swift out.png width height [scale]\n".utf8)); exit(1)
}
let scale = args.count > 4 ? Int(args[4]) ?? 2 : 2
let w = width * scale, h = height * scale
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

// Ground: from a cool white at the top left to a slightly deeper grey at the bottom right.
let ground = CGGradient(colorsSpace: space, colors: [color(0xF7F7F9), color(0xE6E7EB)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(ground, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: CGFloat(w), y: 0), options: [])

// Wide soft lights (centers in fractions of the picture, y from the top).
let lights: [(x: CGFloat, y: CGFloat, radius: CGFloat, hex: UInt32, alpha: CGFloat)] = [
    (0.18, 0.10, 0.70, 0xFFFFFF, 0.95),
    (0.85, 0.20, 0.55, 0xDDE3EE, 0.55),
    (0.55, 1.00, 0.70, 0xFFFFFF, 0.70),
    (0.05, 0.95, 0.50, 0xEADFD8, 0.45),
]
for light in lights {
    let center = CGPoint(x: light.x * CGFloat(w), y: (1 - light.y) * CGFloat(h))
    let radial = CGGradient(colorsSpace: space, colors: [color(light.hex, light.alpha), color(light.hex, 0)] as CFArray,
                            locations: [0, 1])!
    context.drawRadialGradient(radial, startCenter: center, startRadius: 0, endCenter: center,
                               endRadius: light.radius * CGFloat(max(w, h)), options: [])
}

let image = context.makeImage()!
let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: args[1]))
print("wrote \(args[1]) (\(w)x\(h))")
