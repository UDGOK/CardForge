import AppKit
import CardForgeCore
import CoreText

/// Draws text with Core Text and imported pictures with Core Graphics.
struct PlatformRasterizer: LayerRasterizer {
    /// Folder holding the project's imported images.
    var assets: URL?

    func bitmap(for layer: CardLayer, width: Int, height: Int) -> LayerBitmap? {
        switch layer.content {
        case .text(let spec): text(spec, layer.transform, width, height)
        case .image(let spec): image(spec, layer.transform, width, height)
        case .motif, .gradient: nil
        }
    }

    /// Moves the origin to the layer's centre, in pixels, with y up.
    private func place(_ ctx: CGContext, _ t: LayerTransform, _ width: Int, _ height: Int) {
        let h = CGFloat(height)
        ctx.translateBy(x: CGFloat(width) / 2 + CGFloat(t.x) * h, y: h / 2 - CGFloat(t.y) * h)
        ctx.rotate(by: -CGFloat(t.rotation) * .pi / 180)
        ctx.scaleBy(x: CGFloat(t.scale), y: CGFloat(t.scale))
    }

    static func line(_ spec: TextSpec, size: CGFloat) -> CTLine {
        let font = CTFontCreateWithName(spec.fontName as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): CGFloat(spec.tracking) * size,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: spec.string, attributes: attributes))
    }

    private func text(_ spec: TextSpec, _ t: LayerTransform, _ width: Int, _ height: Int) -> LayerBitmap? {
        guard !spec.string.isEmpty else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            place(ctx, t, width, height)
            ctx.setAllowsFontSmoothing(false)
            let line = Self.line(spec, size: CGFloat(spec.size) * CGFloat(height))
            let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard !box.isNull, box.width > 0 else { return false }
            ctx.textPosition = CGPoint(x: -box.midX, y: -box.midY)
            CTLineDraw(line, ctx)
            return true
        }
        guard drawn else { return nil }
        return LayerBitmap(coverage: pixels.map { Float($0) / 255 })
    }

    private func image(_ spec: ImageSpec, _ t: LayerTransform, _ width: Int, _ height: Int) -> LayerBitmap? {
        guard let url = assets?.appendingPathComponent(spec.asset), spec.asset == url.lastPathComponent,
              let picture = ImageImporter.decode(url: url, maxPixels: max(1024, Int(Float(max(width, height)) * max(1, t.scale)))) else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: .srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            place(ctx, t, width, height)
            ctx.interpolationQuality = .high
            // At scale 1 a picture is exactly as tall as the card.
            let h = CGFloat(height), w = h * CGFloat(spec.aspect)
            ctx.draw(picture, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        var out = LayerBitmap(coverage: Array(repeating: 0, count: width * height), color: Array(repeating: .zero, count: width * height))
        let table = (0..<256).map { ColorValue.toLinear(Float($0) / 255) }
        for i in 0..<width * height {
            let a = pixels[i * 4 + 3]
            guard a > 0 else { continue }
            out.coverage[i] = Float(a) / 255
            func channel(_ k: Int) -> Float { table[min(255, Int(pixels[i * 4 + k]) * 255 / Int(a))] }
            out.color![i] = RGB(channel(0), channel(1), channel(2))
        }
        return out
    }
}
