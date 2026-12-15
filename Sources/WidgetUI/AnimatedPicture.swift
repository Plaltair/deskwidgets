import AppKit
import ImageIO

/// The frames of an animated picture (a GIF), decoded when they are first needed and kept for the next lap.
/// Nothing here runs by itself: the view asks for a frame only while the picture is playing.
final class AnimatedPicture {
    let count: Int
    /// Seconds each frame stays, never less than 0.02 (what browsers do for the 0 or 1 that many files carry).
    let delays: [Double]
    let total: Double
    let pixelSize: CGSize
    private let source: CGImageSource
    private let frames = NSCache<NSNumber, CGImage>()

    /// `nil` unless the file is a picture with more than one frame.
    init?(url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return nil }
        self.source = source
        self.count = count
        delays = (0..<count).map { Self.delay(of: source, at: $0) }
        total = delays.reduce(0, +)
        let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        pixelSize = CGSize(width: first?[kCGImagePropertyPixelWidth] as? Double ?? 0,
                           height: first?[kCGImagePropertyPixelHeight] as? Double ?? 0)
        frames.countLimit = 240
    }

    /// The frame at `index` (from 0), or the nearest one that exists.
    func frame(_ index: Int) -> CGImage? {
        let index = min(max(index, 0), count - 1)
        if let hit = frames.object(forKey: NSNumber(value: index)) { return hit }
        guard let image = CGImageSourceCreateImageAtIndex(source, index, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        frames.setObject(image, forKey: NSNumber(value: index))
        return image
    }

    /// The frame showing `seconds` after the start, going round and round.
    func index(at seconds: Double) -> Int {
        guard total > 0 else { return 0 }
        var left = seconds.truncatingRemainder(dividingBy: total)
        if left < 0 { left += total }
        for (index, delay) in delays.enumerated() {
            if left < delay { return index }
            left -= delay
        }
        return count - 1
    }

    private static func delay(of source: CGImageSource, at index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let value = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        return value < 0.02 ? 0.1 : value
    }
}
