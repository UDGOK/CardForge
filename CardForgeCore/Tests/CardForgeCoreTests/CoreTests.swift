import Foundation
import Testing
@testable import CardForgeCore

@Suite struct CatalogTests {
    @Test func hasAtLeastFiftyUniqueDesigns() {
        #expect(Catalog.designs.count >= 50)
        #expect(Set(Catalog.designs.map(\.id)).count == Catalog.designs.count)
        #expect(Set(Catalog.designs.map(\.name)).count == Catalog.designs.count)
        #expect(Set(Catalog.designs.map(\.collection)) == Set(CardCollection.allCases))
    }

    @Test(arguments: Catalog.designs) func rendersARealPicture(_ d: CatalogDesign) {
        let image = CardRenderer.render(d.design, width: 160)
        #expect(image.width == 160 && image.height == 101)
        let px = image.pixels.map(Int.init)
        let lum: [Int] = stride(from: 0, to: px.count, by: 4).map { (i: Int) -> Int in px[i] + px[i + 1] + px[i + 2] }
        #expect(lum.max()! > lum.min()!, "\(d.id) is a flat fill")
        // No more than a third of the card may clip to white.
        let clipped = lum.count { $0 >= 762 }
        #expect(clipped * 3 < lum.count, "\(d.id) is blown out")
    }

    @Test func allDesignsLookDifferent() {
        var seen: [[UInt8]: String] = [:]
        for d in Catalog.designs {
            let p = CardRenderer.render(d.design, width: 48).pixels
            #expect(seen[p] == nil, "\(d.id) matches \(seen[p] ?? "")")
            seen[p] = d.id
        }
    }

    @Test func layerIDsAreStable() {
        let layers = Catalog.designs.flatMap(\.design.layers)
        #expect(Set(layers.map(\.id)).count == layers.count)
    }
}

@Suite struct EngineTests {
    @Test func standardExportSize() {
        let i = CardRenderer.render(CardDesign(material: .init(.satin, 0x808080)))
        #expect(i.width == 1536 && i.height == 969)
    }

    @Test func rendersAreRepeatable() {
        let d = Catalog.design(id: "forged-carbon")!.design
        #expect(CardRenderer.render(d, width: 200).pixels == CardRenderer.render(d, width: 200).pixels)
    }

    /// The same design at double size, averaged down, should match: exports gain detail without moving.
    @Test(arguments: ["nero-marble", "praetor-black", "pit-lane", "emerald-metallic"]) func exportSizeKeepsTheDesign(_ id: String) {
        let d = Catalog.design(id: id)!.design
        let a = CardRenderer.render(d, width: 384, height: 242), b = CardRenderer.render(d, width: 768, height: 484)
        var diff = 0
        for y in 0..<242 { for x in 0..<384 {
            let i = (y * 384 + x) * 4
            let j = (y * 2 * 768 + x * 2) * 4
            var sum = Int(b.pixels[j])
            sum += Int(b.pixels[j + 4])
            sum += Int(b.pixels[j + 768 * 4])
            sum += Int(b.pixels[j + 768 * 4 + 4])
            let avg = sum / 4
            diff += abs(Int(a.pixels[i]) - avg)
        } }
        #expect(diff / (384 * 242) < 12)
    }

    @Test(arguments: SurfaceKind.allCases) func mapsStayFinite(_ kind: SurfaceKind) {
        for v in [Float(0), 0.5, 1] {
            let m = Compositor().maps(for: CardDesign(material: .init(kind, 0x334455, 0xAABBCC, 0xFFCC00, metallic: v, roughness: v, relief: v, scale: v, angle: v * 180, intensity: v)), width: 97, height: 61)
            #expect(m.relief.allSatisfy(\.isFinite) && m.roughness.allSatisfy(\.isFinite) && m.film.allSatisfy(\.isFinite))
            #expect(m.albedo.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        }
    }

    @Test(arguments: MotifKind.allCases) func motifsDrawSomething(_ kind: MotifKind) throws {
        for v in [Float(0), 0.5, 1] {
            let layer = CardLayer("m", .motif(.init(kind, weight: v, density: v)))
            let b = try #require(Compositor.nativeBitmap(for: layer, width: 634, height: 400))
            #expect(b.coverage.allSatisfy { (0...1).contains($0) })
            #expect(b.coverage.contains { $0 > 0.2 })
            #expect(b.coverage.contains { $0 < 0.1 })
        }
    }

    @Test func embossAndEngraveAreOpposite() {
        func relief(_ r: ReliefStyle) -> [Float] {
            let l = CardLayer("l", .motif(.init(.monogramRing)), finish: .foil(r))
            return Compositor().maps(for: CardDesign(material: .init(.satin, 0x808080, relief: 0), layers: [l]), width: 200, height: 126).relief
        }
        let up = relief(.embossed), down = relief(.engraved)
        #expect(up.max()! > 0 && down.min()! < 0)
        #expect(zip(up, down).allSatisfy { abs($0 + $1) < 1e-6 })
        #expect(relief(.flat).allSatisfy { $0 == 0 })
    }

    @Test func foilChangesMetalnessAndHiddenLayersDoNothing() {
        var l = CardLayer("l", .motif(.init(.diagonal)), finish: .foil())
        let base = MaterialSpec(.satin, 0x202020, metallic: 0)
        #expect(Compositor().maps(for: CardDesign(material: base, layers: [l]), width: 80, height: 50).metallic.contains(1))
        l.isVisible = false
        #expect(!Compositor().maps(for: CardDesign(material: base, layers: [l]), width: 80, height: 50).metallic.contains(1))
    }

    @Test func gradientInterpolates() throws {
        let g = GradientSpec(stops: [.init(ColorValue(0), alpha: 0, at: 0), .init(ColorValue(0xFFFFFF), at: 1)])
        let b = try #require(Compositor.nativeBitmap(for: CardLayer("g", .gradient(g)), width: 101, height: 64))
        #expect(b.coverage[0] < 0.02 && b.coverage[100] > 0.98 && abs(b.coverage[50] - 0.5) < 0.01)
    }

    @Test func customRasterizerIsUsed() {
        struct Half: LayerRasterizer {
            func bitmap(for layer: CardLayer, width: Int, height: Int) -> LayerBitmap? {
                LayerBitmap(coverage: (0..<width * height).map { $0 % width < width / 2 ? 1 : 0 })
            }
        }
        let l = CardLayer("t", .text(TextSpec("A")), color: ColorValue(0xFF0000))
        let m = Compositor(rasterizer: Half()).maps(for: CardDesign(material: .init(.satin, 0x000000), layers: [l]), width: 64, height: 40)
        #expect(m.albedo[0].x > 0.99 && m.albedo[63].x < 0.01)
    }

    @Test func normalMapIsFlatOnAFlatCard() {
        let m = Compositor().maps(for: CardDesign(material: .init(.satin, 0x808080, relief: 0)), width: 32, height: 20)
        let n = m.normalImage()
        #expect(n.pixels[0] == 128 && n.pixels[1] == 128 && n.pixels[2] == 255)
    }

    @Test func colorsRoundTrip() {
        #expect(ColorValue(hexString: "#E8B54A")?.hexString == "E8B54A")
        #expect(ColorValue(hexString: "nope") == nil)
        for v in [Float(0), 0.02, 0.4, 1] { #expect(abs(ColorValue.toSRGB(ColorValue.toLinear(v)) - v) < 1e-4) }
    }
}

@Suite struct HistoryTests {
    @Test func undoRedo() {
        var h = History(1)
        h.commit(2); h.commit(3)
        h.undo(); #expect(h.current == 2)
        h.redo(); #expect(h.current == 3)
        h.undo(); h.commit(9)
        #expect(!h.canRedo && h.current == 9)
        h.undo(); h.undo(); h.undo()
        #expect(h.current == 1 && !h.canUndo)
    }

    @Test func dragsCollapse() {
        var h = History(0)
        for i in 1...50 { h.commit(i, coalescing: "scale") }
        h.seal()
        h.commit(99, coalescing: "scale")
        h.undo(); #expect(h.current == 50)
        h.undo(); #expect(h.current == 0)
    }

    @Test func isBounded() {
        var h = History(0, limit: 3)
        for i in 1...10 { h.commit(i) }
        while h.canUndo { h.undo() }
        #expect(h.current == 7)
    }
}

@Suite struct StoreTests {
    let store = try! ProjectStore(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))

    @Test func roundTripsEveryLibraryDesign() throws {
        for d in Catalog.designs { try store.save(CardProject(name: d.name, design: d.design, origin: d.id)) }
        let l = try store.list()
        #expect(l.projects.count == Catalog.designs.count && l.unreadable.isEmpty)
        for p in l.projects { #expect(p.design == Catalog.design(id: p.origin!)!.design) }
    }

    @Test func roundTripsAllLayerKinds() throws {
        let p = CardProject(name: "x", design: CardDesign(material: .init(.glass, 1), layers: [
            CardLayer("a", .text(TextSpec("Ünï", isMonogram: true))), CardLayer("b", .image(ImageSpec(asset: "a.png", aspect: 2))),
            CardLayer("c", .gradient(GradientSpec(stops: [.init(ColorValue(5), at: 0)]))), CardLayer("d", .motif(MotifSpec(.rays))),
        ]), now: Date(timeIntervalSince1970: 1_700_000_000.25))
        try store.save(p)
        #expect(try store.load(folder: store.folder(for: p.id)) == p)
    }

    @Test func damagedProjectsAreReportedNotDeleted() throws {
        let bad = store.folder(for: UUID())
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: bad.appendingPathComponent("project.json"))
        #expect(try store.list().unreadable == [bad.lastPathComponent])
        #expect(FileManager.default.fileExists(atPath: bad.path))
    }

    @Test func refusesNewerFormat() throws {
        var p = CardProject(name: "future", design: Catalog.designs[0].design)
        p.format = 99
        try store.save(p)
        #expect(throws: ProjectStore.Failure.newerFormat(name: "future")) { try store.load(folder: store.folder(for: p.id)) }
    }

    @Test func duplicatesCopyAssets() throws {
        let p = CardProject(name: "x", design: CardDesign(material: .init(.satin, 0), layers: [CardLayer("i", .image(ImageSpec(asset: "a.png", aspect: 1)))]))
        try store.save(p)
        try store.addAsset(Data([1, 2, 3]), named: "a.png", to: p.id)
        let c = try store.duplicate(p, name: "y")
        try store.delete(p.id)
        #expect(try store.assetData("a.png", in: c.id) == Data([1, 2, 3]))
    }

    @Test(arguments: ["../x.png", "/etc/x", "", ".hidden", "a/b.png"]) func rejectsUnsafeAssetNames(_ n: String) {
        #expect(throws: ProjectStore.Failure.unsafeAssetName(n)) { try store.addAsset(Data(), named: n, to: UUID()) }
    }
}
