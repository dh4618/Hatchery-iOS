import SwiftUI
import UIKit
import HatcheryStore

// Drawing the pixel art: a sprite's frame becomes a bitmap once, and is shown scaled by
// whole points with no smoothing, so the pixels stay square at any size.
//
// A creature's palette is used as drawn: recolouring the art per theme would wreck it,
// and each creature carries its own outline so it reads on every palette. The app's own
// furniture — the star, the +1 — is drawn in "currentColor", which is the tint asked for.

enum Frame: Hashable, Sendable {
    case still, alt, happy
}

enum PixelFit: Sendable {
    /// Crop to the drawn pixels and fill the size with those: an icon, a shop row.
    case content
    /// Keep the whole canvas, so stages sit at their true relative sizes and an egg's
    /// wobble frame is not undone by cropping.
    case canvas
}

extension Sprite {
    func pixels(_ frame: Frame) -> [String] {
        switch frame {
        case .still: rows
        case .alt: alt ?? rows
        case .happy: happy ?? rows
        }
    }
}

@MainActor
enum PixelCache {
    private struct Key: Hashable {
        var sprite: Sprite
        var frame: Frame
        var tint: UInt32
        var upscale: Int
    }

    private static var images: [Key: CGImage] = [:]

    /// The frame as a bitmap, one pixel per sprite pixel — or `upscale` per side, for the
    /// places that cannot be told not to smooth, such as the tab bar.
    static func image(_ sprite: Sprite, _ frame: Frame = .still, tint: UInt32, upscale: Int = 1) -> CGImage? {
        let key = Key(sprite: sprite, frame: frame, tint: tint, upscale: upscale)
        if let known = images[key] { return known }
        guard let made = draw(sprite.pixels(frame), sprite: sprite, tint: tint, upscale: max(1, upscale)) else { return nil }
        images[key] = made
        return made
    }

    private static func draw(_ rows: [String], sprite: Sprite, tint: UInt32, upscale k: Int) -> CGImage? {
        let w = sprite.w * k, h = sprite.h * k
        guard w > 0, h > 0 else { return nil }
        let colours = sprite.palette.map { hex($0) ?? tint }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for (y, row) in rows.enumerated() where y < sprite.h {
            for (x, ch) in row.enumerated() where x < sprite.w && ch != "." {
                guard let i = Sprites.alphabet.firstIndex(of: ch), i < colours.count else { continue }
                let c = colours[i]
                for dy in 0..<k {
                    for dx in 0..<k {
                        let o = ((y * k + dy) * w + (x * k + dx)) * 4
                        bytes[o] = UInt8((c >> 16) & 0xFF)
                        bytes[o + 1] = UInt8((c >> 8) & 0xFF)
                        bytes[o + 2] = UInt8(c & 0xFF)
                        bytes[o + 3] = 255
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// "#RRGGBB"; nil for anything else, which takes the tint.
    private static func hex(_ paint: String) -> UInt32? {
        guard paint.hasPrefix("#"), paint.count == 7 else { return nil }
        return UInt32(paint.dropFirst(), radix: 16)
    }

    /// The pixel egg, as a tab bar icon. Cropped to its drawn pixels, which fill only part of
    /// its frame, and drawn at four screen pixels a pixel on a three-times screen: about 21
    /// points tall, as tall as the bar's other icons, and still crisp.
    static func tabIcon(_ sprite: Sprite) -> Image {
        let k = 4
        let box = Sprites.contentBox(sprite.pixels(.still), w: sprite.w, h: sprite.h)
        guard let cg = image(sprite, tint: 0x000000, upscale: k),
              let cropped = cg.cropping(to: CGRect(x: box.x * k, y: box.y * k, width: box.w * k, height: box.h * k))
        else { return Image(systemName: "circle") }
        return Image(decorative: cropped, scale: 3).renderingMode(.template)
    }

    /// The same egg with a small dot at its top right, for something new on the Pet tab. The tab
    /// bar's own badge is a large red circle, with no way to make it smaller. The bar can't tint
    /// part of an icon, so this one is coloured in here instead: `color` is what the bar would
    /// have tinted the egg (its accent when the tab is on, the label colour when not).
    static func tabIcon(_ sprite: Sprite, color: UIColor, dot: UIColor) -> Image {
        let key = "\(sprite.w)x\(sprite.h) \(color.hexKey) \(dot.hexKey)"
        if let done = dotted[key] { return done }
        let k = 4
        let box = Sprites.contentBox(sprite.pixels(.still), w: sprite.w, h: sprite.h)
        guard let cg = image(sprite, tint: 0x000000, upscale: k),
              let cropped = cg.cropping(to: CGRect(x: box.x * k, y: box.y * k, width: box.w * k, height: box.h * k))
        else { return Image(systemName: "circle") }
        let egg = UIImage(cgImage: cropped, scale: 3, orientation: .up).withTintColor(color, renderingMode: .alwaysOriginal)
        // Room on every side for the dot, so the egg stays in the middle of its place.
        let pad: CGFloat = 3, side: CGFloat = 7
        let size = CGSize(width: egg.size.width + pad * 2, height: egg.size.height + pad * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            egg.draw(at: CGPoint(x: pad, y: pad))
            dot.setFill()
            UIBezierPath(ovalIn: CGRect(x: size.width - side, y: 0, width: side, height: side)).fill()
        }
        let done = Image(uiImage: drawn.withRenderingMode(.alwaysOriginal))
        dotted[key] = done
        return done
    }

    private static var dotted: [String: Image] = [:]
}

/// A sprite, `size` points across its larger side.
struct PixelView: View {
    let sprite: Sprite
    var size: CGFloat
    var fit: PixelFit = .content
    var frame: Frame = .still
    /// What "currentColor" paints in; nil means the theme's accent.
    var tint: UInt32?
    @Environment(\.palette) private var palette

    var body: some View {
        let rows = sprite.pixels(frame)
        let box = fit == .canvas ? PixelBox(x: 0, y: 0, w: sprite.w, h: sprite.h) : Sprites.contentBox(rows, w: sprite.w, h: sprite.h)
        let scale = size / CGFloat(max(1, max(box.w, box.h)))
        if let cg = PixelCache.image(sprite, frame, tint: tint ?? palette.accentHex) {
            Image(decorative: cg, scale: 1)
                .resizable()
                .interpolation(.none)
                .frame(width: CGFloat(sprite.w) * scale, height: CGFloat(sprite.h) * scale)
                .offset(x: -CGFloat(box.x) * scale, y: -CGFloat(box.y) * scale)
                .frame(width: CGFloat(box.w) * scale, height: CGFloat(box.h) * scale, alignment: .topLeading)
                .clipped()
                .accessibilityHidden(true)
        }
    }
}

/// A picture from the asset catalogue, drawn at a whole-number scale without smoothing.
struct ArtView: View {
    let name: String
    let w: Int
    let h: Int
    let scale: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .interpolation(.none)
            .frame(width: CGFloat(w) * scale, height: CGFloat(h) * scale)
            .accessibilityHidden(true)
    }
}

/// One frame of a strip of them, side by side in one picture.
struct ArtFrame: View {
    let name: String
    let w: Int
    let h: Int
    let frames: Int
    let frame: Int
    let scale: CGFloat

    var body: some View {
        ArtView(name: name, w: w * frames, h: h, scale: scale)
            .offset(x: -CGFloat(w * frame) * scale)
            .frame(width: CGFloat(w) * scale, height: CGFloat(h) * scale, alignment: .leading)
            .clipped()
    }
}

/// The egg blind box, shut: as big as fits `height` with every pixel of it the same size.
struct EggBoxView: View {
    let height: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let size = (w: 32, h: 36) // art/box/egg_box.png
        ArtView(name: "egg_box", w: size.w, h: size.h,
                scale: max(1, (height * displayScale / CGFloat(size.h)).rounded(.down)) / displayScale)
    }
}

private extension UIColor {
    /// Its red, green, blue and alpha, to tell one colour from another in a cache.
    var hexKey: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02x%02x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255), Int(a * 255))
    }
}
