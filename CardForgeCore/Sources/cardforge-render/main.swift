import CardForgeCore
import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

// Renders the design library to disk.
// Usage: cardforge-render <output folder> [--width 1536] [--only id,id]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func write(_ image: RenderedImage, to base: URL) throws {
    #if canImport(ImageIO)
    guard let provider = CGDataProvider(data: Data(image.pixels) as CFData),
          let space = CGColorSpace(name: CGColorSpace.sRGB),
          let cg = CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: image.width * 4, space: space,
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
          let dest = CGImageDestinationCreateWithURL(base.appendingPathExtension("png") as CFURL, "public.png" as CFString, 1, nil)
    else { fail("Could not encode \(base.lastPathComponent)") }
    CGImageDestinationAddImage(dest, cg, nil)
    guard CGImageDestinationFinalize(dest) else { fail("Could not write \(base.lastPathComponent)") }
    #else
    var data = Data("P6\n\(image.width) \(image.height)\n255\n".utf8)
    var rgb = [UInt8]()
    rgb.reserveCapacity(image.width * image.height * 3)
    for i in stride(from: 0, to: image.pixels.count, by: 4) { rgb.append(contentsOf: image.pixels[i..<i + 3]) }
    data.append(contentsOf: rgb)
    try data.write(to: base.appendingPathExtension("ppm"))
    #endif
}

var args = Array(CommandLine.arguments.dropFirst())
var width = CardGeometry.standardWidth
var only: Set<String>?
if let i = args.firstIndex(of: "--width"), i + 1 < args.count {
    guard let w = Int(args[i + 1]), (64...16384).contains(w) else { fail("--width must be between 64 and 16384") }
    width = w
    args.removeSubrange(i...i + 1)
}
if let i = args.firstIndex(of: "--only"), i + 1 < args.count {
    only = Set(args[i + 1].split(separator: ",").map(String.init))
    args.removeSubrange(i...i + 1)
}
guard let path = args.first else { fail("Usage: cardforge-render <output folder> [--width 1536] [--only id,id]") }
let folder = URL(fileURLWithPath: path, isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for d in Catalog.designs where only?.contains(d.id) ?? true {
    let start = Date()
    try write(CardRenderer.render(d.design, width: width), to: folder.appendingPathComponent(d.id))
    print("\(d.id) \(Int(Date().timeIntervalSince(start) * 1000)) ms")
}
