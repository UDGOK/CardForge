import AppKit
import CardForgeCore
import SceneKit
import Testing
@testable import CardForge

@MainActor @Suite struct TuneTests {
    @Test func sheet() throws {
        let ids = ["platinum-titanium", "forged-carbon", "bullion", "rosette-navy", "white-ceramic", "nero-marble", "emerald-metallic", "damascus"]
        let settings: [(env: CGFloat, key: CGFloat, lamp: CGFloat, x: CGFloat, y: CGFloat, z: CGFloat)] = [(0.55, 90, 9, -0.3, 0.4, 0.95), (0.55, 90, 9, 0.1, 0.5, 0.95), (0.55, 90, 18, 0.1, 0.6, 1.5), (0.55, 90, 9, 0.5, 0.3, 0.95), (0.45, 60, 12, 0.3, 0.5, 1.2)]
        let w = 360, h = 240
        let c = CGContext(data: nil, width: w * ids.count, height: h * settings.count + 720, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (x, id) in ids.enumerated() {
            let stage = CardStage()
            let d = Catalog.designs.first { $0.id == id }!
            stage.show([RenderService.makeTextures(ArtworkKey(design: d.design, assets: nil, width: 768))], layout: .single)
            stage.settle()
            for (y, s) in settings.enumerated() {
                stage.scene.lightingEnvironment.intensity = s.env
                stage.key.light!.intensity = s.key
                stage.lamp.light!.intensity = s.lamp
                stage.lamp.position = SCNVector3(s.x, s.y, s.z)
                let i = stage.snapshot(size: CGSize(width: w, height: h)).cgImage(forProposedRect: nil, context: nil, hints: nil)!
                if id == "platinum-titanium" || id == "nero-marble", y == 1 { c.draw(stage.snapshot(size: CGSize(width: 1440, height: 720)).cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: CGRect(x: x == 0 ? 0 : 1440, y: 0, width: 1440, height: 720)) }
                c.draw(i, in: CGRect(x: x * w, y: (settings.count - 1 - y) * h + 720, width: w, height: h))
            }
        }
        try Exporter.encode(c.makeImage()!, as: .jpeg).write(to: URL(fileURLWithPath: "/tmp/tune.jpg"))
    }
}
