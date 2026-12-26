import AppKit
import CardForgeCore
import ImageIO
import UniformTypeIdentifiers

enum ImageImporter {
    enum Failure: LocalizedError, Equatable {
        case unsupported(String)
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .unsupported(let n): "“\(n)” isn't a supported image. Use PNG, JPEG, HEIC or SVG."
            case .unreadable(let n): "“\(n)” couldn't be read. It may be damaged."
            }
        }
    }

    struct Imported: Sendable {
        var data: Data
        var fileExtension: String
        var aspect: Float
    }

    static let types: [UTType] = [.png, .jpeg, .heic, .heif, .svg]

    /// Checks the picture and prepares it for storage. SVG becomes a large PNG
    /// so projects never depend on how a later system draws the vector.
    static func load(_ url: URL) throws -> Imported {
        let name = url.lastPathComponent
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let type = UTType(filenameExtension: url.pathExtension), types.contains(where: type.conforms(to:)) else { throw Failure.unsupported(name) }
        guard let data = try? Data(contentsOf: url) else { throw Failure.unreadable(name) }

        if type.conforms(to: .svg) {
            guard let vector = NSImage(data: data), vector.size.width > 0, vector.size.height > 0 else { throw Failure.unreadable(name) }
            let k = 4096 / max(vector.size.width, vector.size.height)
            let w = max(1, Int(vector.size.width * k)), h = max(1, Int(vector.size.height * k))
            guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Failure.unreadable(name) }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            vector.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
            NSGraphicsContext.restoreGraphicsState()
            guard let image = ctx.makeImage() else { throw Failure.unreadable(name) }
            return Imported(data: try Exporter.encode(image, as: .png), fileExtension: "png", aspect: Float(w) / Float(h))
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = thumbnail(source, 512), image.height > 0 else { throw Failure.unreadable(name) }
        return Imported(data: data, fileExtension: url.pathExtension.lowercased(), aspect: Float(image.width) / Float(image.height))
    }

    /// Decodes at no more than the size needed, with the camera's orientation applied.
    static func decode(url: URL, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, min(maxPixels, 8192)) }
    }

    static func decode(_ data: Data, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { thumbnail($0, maxPixels) }
    }

    private static func thumbnail(_ source: CGImageSource, _ size: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size, kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
}
