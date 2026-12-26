import AppKit
import CardForgeCore

extension CGColorSpace {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
}

extension RenderedImage {
    func cgImage(linearData: Bool = false) -> CGImage {
        let space = linearData ? CGColorSpace(name: CGColorSpace.linearSRGB)! : .srgb
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

extension ColorValue {
    var cgColor: CGColor { CGColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1) }

    init(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? .gray
        self.init(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent))
    }
}
