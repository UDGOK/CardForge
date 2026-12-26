import AppKit
import CardForgeCore
import ImageIO
import UniformTypeIdentifiers

enum Exporter {
    enum Format: String, CaseIterable, Identifiable, Sendable {
        case png, heic, jpeg, tiff
        var id: String { rawValue }
        var title: String { rawValue.uppercased() }
        var type: UTType {
            switch self {
            case .png: .png
            case .heic: .heic
            case .jpeg: .jpeg
            case .tiff: .tiff
            }
        }
    }

    enum Size: Int, CaseIterable, Identifiable, Sendable {
        case wallet = 1536, double = 3072, fourK = 3840
        var id: Int { rawValue }
        var height: Int { self == .wallet ? CardGeometry.standardHeight : Int((Float(rawValue) / CardGeometry.aspect).rounded()) }
        var title: String {
            switch self {
            case .wallet: "Wallet"
            case .double: "Double"
            case .fourK: "4K"
            }
        }
        var dimensions: String { "\(rawValue) × \(height)" }
    }

    struct Failure: LocalizedError { var errorDescription: String? { "The image couldn't be encoded." } }

    static func encode(_ image: CGImage, as format: Format) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil) else { throw Failure() }
        CGImageDestinationAddImage(dest, image, [
            kCGImageDestinationLossyCompressionQuality: 0.95, kCGImagePropertyDPIWidth: 300, kCGImagePropertyDPIHeight: 300,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure() }
        return data as Data
    }

    static func artwork(_ design: CardDesign, assets: URL?, size: Size, format: Format) throws -> Data {
        try encode(CardRenderer.render(design, width: size.rawValue, height: size.height, rasterizer: PlatformRasterizer(assets: assets)).cgImage(), as: format)
    }

    /// Fills `size` with the artwork, cropping evenly.
    static func cropped(_ image: CGImage, to size: CGSize) throws -> CGImage {
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: .srgb,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure() }
        ctx.interpolationQuality = .high
        let k = max(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
        let w = CGFloat(image.width) * k, h = CGFloat(image.height) * k
        ctx.draw(image, in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        guard let out = ctx.makeImage() else { throw Failure() }
        return out
    }
}
