import AppKit
import CardForgeCore
import SceneKit
import Testing
@testable import CardForge

@MainActor @Suite struct TuneTests {
    @Test func sheet() throws {
        let ids = ["platinum-titanium", "forged-carbon", "bullion", "rosette-navy", "white-ceramic", "nero-marble", "emerald-metallic", "damascus"]
        let settings: [(env: CGFloat, key: CGFloat, lamp: CGFloat)] = [(1.25, 380, 55), (0.9, 300, 25), (0.7, 200, 25), (0.7, 200, 12), (0.5, 200, 25), (0.7, 0, 25)]
        let w = 360, h = 240
        let c = CGContext(data: nil, width: w * ids.count, height: h * settings.count, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (x, id) in ids.enumerated() {
            let stage = CardStage()
            let d = Catalog.designs.first { $0.id == id }!
            stage.show([RenderService.makeTextures(ArtworkKey(design: d.design, assets: nil, width: 768))], layout: .single)
            stage.settle()
            for (y, s) in settings.enumerated() {
                stage.scene.lightingEnvironment.intensity = s.env
                stage.key.light!.intensity = s.key
                stage.lamp.light!.intensity = s.lamp
                let i = stage.snapshot(size: CGSize(width: w, height: h)).cgImage(forProposedRect: nil, context: nil, hints: nil)!
                c.draw(i, in: CGRect(x: x * w, y: (settings.count - 1 - y) * h, width: w, height: h))
            }
        }
        try Exporter.encode(c.makeImage()!, as: .jpeg).write(to: URL(fileURLWithPath: "/tmp/tune.jpg"))
    }
}
