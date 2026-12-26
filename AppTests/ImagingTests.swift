import AppKit
import CardForgeCore
import ImageIO
import SceneKit
import Testing
@testable import CardForge

/// A folder that disappears when the test ends.
final class Scratch {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("CardForgeTests-\(UUID().uuidString)", isDirectory: true)
    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ name: String, _ data: Data) throws -> URL {
        let f = url.appendingPathComponent(name)
        try data.write(to: f)
        return f
    }
}

func solid(_ w: Int, _ h: Int, _ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGImage {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1))
    c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    return c.makeImage()!
}

/// RGBA bytes, top row first.
func bytes(_ image: CGImage) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: image.width * image.height * 4)
    p.withUnsafeMutableBytes {
        let c = CGContext(data: $0.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: .srgb,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return p
}

func pixel(_ p: [UInt8], _ width: Int, _ x: Int, _ y: Int) -> [Int] { (0..<4).map { Int(p[(y * width + x) * 4 + $0]) } }

func decoded(_ data: Data) throws -> (image: CGImage, type: String) {
    let s = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    return (try #require(CGImageSourceCreateImageAtIndex(s, 0, nil)), try #require(CGImageSourceGetType(s) as String?))
}

@Suite struct RasterizerTests {
    @Test func textIsCentredAndMovesWithItsLayer() throws {
        func centroid(_ t: LayerTransform) throws -> (x: Float, y: Float) {
            let layer = CardLayer("t", .text(TextSpec("HOH", fontName: "HelveticaNeue", size: 0.3)), transform: t)
            let b = try #require(PlatformRasterizer(assets: nil).bitmap(for: layer, width: 634, height: 400))
            var sx: Float = 0, sy: Float = 0, n: Float = 0
            for (i, c) in b.coverage.enumerated() { sx += Float(i % 634) * c; sy += Float(i / 634) * c; n += c }
            #expect(n > 1000)
            return (sx / n, sy / n)
        }
        let a = try centroid(LayerTransform())
        #expect(abs(a.x - 317) < 3 && abs(a.y - 200) < 3)
        // +y is down, in units of card height.
        let b = try centroid(LayerTransform(x: 0.2, y: 0.25))
        #expect(abs(b.x - 397) < 3 && abs(b.y - 300) < 3)
    }

    @Test func emptyTextDrawsNothing() {
        #expect(PlatformRasterizer(assets: nil).bitmap(for: CardLayer("t", .text(TextSpec(""))), width: 100, height: 63) == nil)
    }

    @Test func picturesCannotEscapeTheProjectFolder() throws {
        let s = try Scratch()
        let inner = s.url.appendingPathComponent("Assets", isDirectory: true)
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        _ = try s.file("secret.png", Exporter.encode(solid(20, 20, 1, 0, 0), as: .png))
        let layer = CardLayer("i", .image(ImageSpec(asset: "../secret.png", aspect: 1)))
        #expect(PlatformRasterizer(assets: inner).bitmap(for: layer, width: 100, height: 63) == nil)
    }
}

@Suite struct ImportTests {
    @Test(arguments: [Exporter.Format.png, .jpeg, .heic]) func importsPictures(_ format: Exporter.Format) throws {
        let s = try Scratch()
        let ext = format == .jpeg ? "jpg" : format.rawValue
        let f = try s.file("photo.\(ext)", Exporter.encode(solid(300, 200, 0.9, 0.1, 0.1), as: format))
        let i = try ImageImporter.load(f)
        #expect(abs(i.aspect - 1.5) < 0.02)
        _ = try s.file("stored.\(i.fileExtension)", i.data)
        let layer = CardLayer("i", .image(ImageSpec(asset: "stored.\(i.fileExtension)", aspect: i.aspect)), transform: LayerTransform(scale: 0.5))
        let b = try #require(PlatformRasterizer(assets: s.url).bitmap(for: layer, width: 317, height: 200))
        let centre = b.color![100 * 317 + 158]
        #expect(centre.x > 0.6 && centre.y < 0.1)
        #expect(b.coverage[0] == 0)
    }

    @Test func svgKeepsTransparencyAndOrientation() throws {
        let s = try Scratch()
        let svg = ##"<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" viewBox="0 0 200 100"><rect x="0" y="0" width="200" height="50" fill="#00ff00"/></svg>"##
        let i = try ImageImporter.load(s.file("mark.svg", Data(svg.utf8)))
        #expect(i.fileExtension == "png" && abs(i.aspect - 2) < 0.01)
        let image = try decoded(i.data).image
        #expect(image.width == 4096)
        let small = NSBitmapImageRep(cgImage: image)
        #expect(small.colorAt(x: 2048, y: 500)!.alphaComponent > 0.95)
        #expect(small.colorAt(x: 2048, y: 1700)!.alphaComponent < 0.05)
    }

    @Test func badFilesGiveClearErrors() throws {
        let s = try Scratch()
        #expect(throws: ImageImporter.Failure.unsupported("notes.txt")) { try ImageImporter.load(s.file("notes.txt", Data("hi".utf8))) }
        #expect(throws: ImageImporter.Failure.unreadable("broken.png")) { try ImageImporter.load(s.file("broken.png", Data("not a png".utf8))) }
    }
}

@Suite struct ExportTests {
    let design = Catalog.designs[0].design

    @Test(arguments: Exporter.Format.allCases) func walletSizeInEveryFormat(_ format: Exporter.Format) throws {
        let r = try decoded(Exporter.artwork(design, assets: nil, size: .wallet, format: format))
        #expect(r.image.width == 1536 && r.image.height == 969)
        #expect(r.type == format.type.identifier)
    }

    @Test func fourK() throws {
        let r = try decoded(Exporter.artwork(design, assets: nil, size: .fourK, format: .png))
        #expect(r.image.width == 3840 && r.image.height == 2423)
    }

    @Test func coloursSurviveExport() throws {
        let i = try decoded(Exporter.encode(solid(8, 8, 1, 0.5, 0), as: .png)).image
        let p = pixel(bytes(i), 8, 4, 4)
        #expect(p[0] == 255 && abs(p[1] - 128) <= 1 && p[2] == 0)
    }

    @Test func uprightPutsTheTopEdgeOnTheRight() throws {
        let c = CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        c.fill(CGRect(x: 0, y: 150, width: 300, height: 50)) // top quarter
        let u = try PassArtwork.upright(c.makeImage()!)
        #expect(u.width == 200 && u.height == 300)
        let p = bytes(u)
        #expect(pixel(p, 200, 190, 150)[0] > 200)
        #expect(pixel(p, 200, 10, 150)[0] < 50)
    }
}

@MainActor @Suite struct StageTests {
    private func textures(_ id: String) throws -> CardTextures {
        let d = try #require(Catalog.designs.first { $0.id == id })
        return RenderService.makeTextures(ArtworkKey(design: d.design, assets: nil, width: 512))
    }

    private func bitmap(_ stage: CardStage) throws -> (p: [UInt8], w: Int, h: Int) {
        let i = try #require(stage.snapshot(size: CGSize(width: 640, height: 400)).cgImage(forProposedRect: nil, context: nil, hints: nil))
        return (bytes(i), i.width, i.height)
    }

    private func light(_ p: [Int]) -> Int { p[0] + p[1] + p[2] }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func drawsALitCardOnATransparentStage() throws {
        let stage = CardStage()
        stage.show([try textures("platinum-titanium")], layout: .single)
        stage.settle()
        let b = try bitmap(stage)
        #expect(pixel(b.p, b.w, 2, 2)[3] < 10)
        #expect(pixel(b.p, b.w, b.w / 2, b.h / 2)[3] > 245)
        var sum = 0
        for x in stride(from: b.w / 3, to: b.w * 2 / 3, by: 4) { sum += light(pixel(b.p, b.w, x, b.h / 2)) }
        #expect(sum > 0)
    }

    /// Metal needs a highlight that fades across the face: neither flat grey nor blown out.
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil), arguments: ["platinum-titanium", "forged-carbon", "bullion", "nero-marble"])
    func lightingKeepsDetail(_ id: String) throws {
        let stage = CardStage()
        stage.show([try textures(id)], layout: .single)
        stage.settle()
        let b = try bitmap(stage)
        var all: [Int] = []
        for y in stride(from: b.h * 3 / 10, to: b.h * 7 / 10, by: 3) {
            for x in stride(from: b.w * 3 / 10, to: b.w * 7 / 10, by: 3) { all.append(light(pixel(b.p, b.w, x, y))) }
        }
        all.sort()
        let clipped = all.count { $0 >= 762 }
        #expect(clipped * 10 < all.count, "\(clipped) of \(all.count) samples are pure white")
        #expect(all[all.count * 95 / 100] - all[all.count * 5 / 100] > 60, "the face looks flat")
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func turningTheCardChangesItsReflections() throws {
        let stage = CardStage()
        stage.show([try textures("platinum-titanium")], layout: .single)
        stage.settle()
        let a = try bitmap(stage)
        stage.lightX.target = 1; stage.settle()
        let b = try bitmap(stage)
        #expect(zip(a.p, b.p).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } > 100_000)
    }

    @Test func springsSettleOnTheirTarget() {
        var s = Spring(0)
        s.target = 1
        for _ in 0..<240 { s.step(1.0 / 60) }
        #expect(s.isSettled && abs(s.value - 1) < 0.001)
        // A long stall must not make the motion explode.
        s.target = 0; s.step(5)
        #expect(abs(s.value) < 2)
    }
}
