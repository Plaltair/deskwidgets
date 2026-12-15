#!/usr/bin/env swift
// Small helpers for Tools/make-pictures.sh. Not meant to be run by hand.
//
//   windows [pid]                   "id x y w h" of every visible DeskWidgets window (of that process, if given)
//   pointer x y                     moves the pointer (global points, y down)
//   glide x0 y0 x1 y1               moves it there in small steps, so a window sees it come in or go out
//   compose wallpaper out canvasW canvasH screenW screenH outW  (file x y w h)...
//       puts window captures on the wallpaper where they would sit on a canvas of that size: each keeps its
//       distance from the screen edge it is nearest to, like widgets do. MENUBAR=0 turns the menu bar off.
//   gif out.gif delay width frame.png...   an endlessly looping GIF from pictures
import AppKit
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func load(_ path: String) -> CGImage? {
    NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data())?.cgImage
}

func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func scaled(_ image: CGImage, toWidth width: Int) -> CGImage {
    let height = Int((Double(image.height) * Double(width) / Double(image.width)).rounded())
    let c = context(width, height)
    c.interpolationQuality = .high
    c.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return c.makeImage()!
}

switch a.count > 1 ? a[1] : "" {
case "windows":
    let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
    let only = a.count > 2 ? Int(a[2]) : nil
    for w in list where (w["kCGWindowOwnerName"] as? String) == "DeskWidgets" && (only == nil || w["kCGWindowOwnerPID"] as? Int == only) {
        let b = w["kCGWindowBounds"] as! [String: Double]
        if b["Width"]! > 20 && (w["kCGWindowIsOnscreen"] as? Bool ?? false) {
            print(w["kCGWindowNumber"]!, Int(b["X"]!), Int(b["Y"]!), Int(b["Width"]!), Int(b["Height"]!))
        }
    }

case "pointer":
    let p = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)

case "glide":
    let x0 = Double(a[2])!, y0 = Double(a[3])!, x1 = Double(a[4])!, y1 = Double(a[5])!
    let steps = 40
    for i in 0...steps {
        let t = Double(i) / Double(steps)
        let p = CGPoint(x: x0 + (x1 - x0) * t, y: y0 + (y1 - y0) * t)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(12_000)
    }

case "compose":
    let canvasW = Double(a[4])!, canvasH = Double(a[5])!, screenW = Double(a[6])!, screenH = Double(a[7])!
    let outW = Int(a[8])!
    let menuBar = Double(ProcessInfo.processInfo.environment["MENUBAR"] ?? "30")!
    guard let wall = load(a[2]) else { fatalError("no wallpaper") }
    let scale = Double(wall.width) / canvasW
    let c = context(wall.width, wall.height)
    c.draw(wall, in: CGRect(x: 0, y: 0, width: wall.width, height: wall.height))
    var i = 9
    while i + 4 < a.count {
        let x = Double(a[i + 1])!, y = Double(a[i + 2])!, w = Double(a[i + 3])!, h = Double(a[i + 4])!
        defer { i += 5 }
        guard let image = load(a[i]) else { continue }
        let cx = x + w / 2, cy = y + h / 2
        var nx = x, ny = y
        if cx > screenW * 2 / 3 { nx += canvasW - screenW } else if cx >= screenW / 3 { nx += (canvasW - screenW) / 2 }
        if cy > screenH * 2 / 3 { ny += canvasH - screenH } else if cy >= screenH / 3 { ny += (canvasH - screenH) / 2 } else { ny -= menuBar }
        c.draw(image, in: CGRect(x: nx * scale, y: (canvasH - ny - h) * scale, width: w * scale, height: h * scale))
    }
    let result = scaled(c.makeImage()!, toWidth: outW)
    let rep = NSBitmapImageRep(cgImage: result)
    let jpeg = a[3].hasSuffix(".jpg")
    try! rep.representation(using: jpeg ? .jpeg : .png, properties: jpeg ? [.compressionFactor: 0.9] : [:])!
        .write(to: URL(fileURLWithPath: a[3]))

case "gif":
    let delay = Double(a[3])!, width = Int(a[4])!
    let files = Array(a[5...])
    guard let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL,
                                                            UTType.gif.identifier as CFString, files.count, nil)
    else { fatalError("no destination") }
    CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for file in files {
        guard let image = load(file) else { continue }
        CGImageDestinationAddImage(destination, scaled(image, toWidth: width),
                                   [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else { fatalError("could not write the GIF") }

default:
    FileHandle.standardError.write(Data("see the comment at the top of this file\n".utf8)); exit(1)
}
