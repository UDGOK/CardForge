import AppKit
import CardForgeCore

struct ArtworkKey: Hashable, Sendable {
    var design: CardDesign
    var assets: URL?
    var width: Int
}

/// Textures for one 3D card.
struct CardTextures: @unchecked Sendable {
    var albedo: CGImage
    var normal: CGImage
    var metalRough: CGImage
    var emission: CGImage?
    var clearcoat: Float
}

/// Renders off the main thread and remembers recent results within a memory budget.
final class RenderService: Sendable {
    static let shared = RenderService()

    private final class Key: NSObject, Sendable {
        let value: AnyHashableSendable
        init(_ v: AnyHashableSendable) { value = v }
        override var hash: Int { value.hashValue }
        override func isEqual(_ o: Any?) -> Bool { (o as? Key)?.value == value }
    }

    private enum AnyHashableSendable: Hashable, Sendable { case artwork(ArtworkKey), textures(ArtworkKey) }
    private final class Box: Sendable {
        let image: CGImage?
        let textures: CardTextures?
        init(image: CGImage? = nil, textures: CardTextures? = nil) { self.image = image; self.textures = textures }
    }

    private nonisolated(unsafe) let cache = NSCache<Key, Box>()
    // One at a time: each render already uses every core.
    private let queue = DispatchQueue(label: "app.cardforge.render", qos: .userInitiated)

    init() { cache.totalCostLimit = 256 << 20 }

    func cached(_ key: ArtworkKey) -> CGImage? { cache.object(forKey: Key(.artwork(key)))?.image }

    func artwork(_ key: ArtworkKey) async -> CGImage? {
        if let hit = cached(key) { return hit }
        return await run { [self] in
            if let hit = cached(key) { return hit }
            let image = CardRenderer.render(key.design, width: key.width, rasterizer: PlatformRasterizer(assets: key.assets)).cgImage()
            cache.setObject(Box(image: image), forKey: Key(.artwork(key)), cost: image.width * image.height * 4)
            return image
        }
    }

    func textures(_ key: ArtworkKey) async -> CardTextures? {
        if let hit = cache.object(forKey: Key(.textures(key)))?.textures { return hit }
        return await run { [self] in
            let t = Self.makeTextures(key)
            cache.setObject(Box(textures: t), forKey: Key(.textures(key)), cost: t.albedo.width * t.albedo.height * 16)
            return t
        }
    }

    static func makeTextures(_ key: ArtworkKey) -> CardTextures {
        let h = Int((Float(key.width) / CardGeometry.aspect).rounded())
        let maps = Compositor(rasterizer: PlatformRasterizer(assets: key.assets)).maps(for: key.design, width: key.width, height: h)
        return CardTextures(albedo: maps.albedoImage().cgImage(), normal: maps.normalImage().cgImage(linearData: true),
                            metalRough: maps.metalRoughImage().cgImage(linearData: true), emission: maps.emissionImage()?.cgImage(), clearcoat: maps.clearcoat)
    }

    /// Skips work whose caller has already gone away, such as a card scrolled off screen.
    func run<T: Sendable>(_ body: @escaping @Sendable () -> T) async -> T? {
        let flag = CancelFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in
                queue.async { c.resume(returning: flag.isCancelled ? nil : body()) }
            }
        } onCancel: { flag.cancel() }
    }
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isCancelled: Bool { lock.withLock { value } }
    func cancel() { lock.withLock { value = true } }
}

/// Live rendering for the editor. Keeps the bare stock so moving a layer never re-renders the material.
final class LiveRenderer: @unchecked Sendable {
    private var stock: (material: MaterialSpec, width: Int, maps: SurfaceMaps)?

    func render(_ design: CardDesign, assets: URL?, width: Int) async -> CGImage? {
        await RenderService.shared.run { [self] in
            // Touched only on the render queue.
            let maps: SurfaceMaps
            if let s = stock, s.material == design.material, s.width == width {
                maps = s.maps
            } else {
                maps = Compositor.stock(design.material, width: width, height: Int((Float(width) / CardGeometry.aspect).rounded()))
                stock = (design.material, width, maps)
            }
            let done = Compositor(rasterizer: PlatformRasterizer(assets: assets)).compose(design.layers, over: maps, base: design.material)
            return StudioShader.render(done, lighting: design.lighting).cgImage()
        }
    }
}
