import Foundation

/// A layer's pixels at output size, already positioned on the card.
public struct LayerBitmap: Sendable {
    /// Row-major alpha, 0...1.
    public var coverage: [Float]
    /// Linear, unpremultiplied colour. Nil means the layer's own colour.
    public var color: [RGB]?

    public init(coverage: [Float], color: [RGB]? = nil) {
        self.coverage = coverage
        self.color = color
    }
}

/// Supplies the layers that need platform frameworks (text and imported images).
public protocol LayerRasterizer: Sendable {
    func bitmap(for layer: CardLayer, width: Int, height: Int) -> LayerBitmap?
}

/// Used where no font or image support exists, such as on Linux.
public struct NullRasterizer: LayerRasterizer {
    public init() {}
    public func bitmap(for layer: CardLayer, width: Int, height: Int) -> LayerBitmap? { nil }
}

public struct Compositor: Sendable {
    public var rasterizer: any LayerRasterizer

    public init(rasterizer: any LayerRasterizer = NullRasterizer()) {
        self.rasterizer = rasterizer
    }

    public func maps(for design: CardDesign, width: Int, height: Int) -> SurfaceMaps {
        compose(design.layers, over: Self.stock(design.material, width: width, height: height), base: design.material)
    }

    /// The bare card stock with no layers. Cache this while layers are edited.
    public static func stock(_ material: MaterialSpec, width: Int, height: Int) -> SurfaceMaps {
        precondition(width > 0 && height > 0)
        var m = SurfaceMaps(width: width, height: height, emissive: material.kind.isEmissive, iridescence: material.iridescence)
        m.clearcoat = material.clearcoat
        let emissive = !m.emission.isEmpty, filmed = !m.film.isEmpty
        let px = 1 / Float(height)
        let program = SurfaceProgram(material, px: px)
        let hx = Float(width) * px / 2
        m.albedo.withUnsafeMutableBufferPointer { a in
        m.relief.withUnsafeMutableBufferPointer { h in
        m.metallic.withUnsafeMutableBufferPointer { me in
        m.roughness.withUnsafeMutableBufferPointer { ro in
        m.emission.withUnsafeMutableBufferPointer { em in
        m.film.withUnsafeMutableBufferPointer { fi in
            let A = Parallel.Ref(p: a.baseAddress!), H = Parallel.Ref(p: h.baseAddress!)
            let M = Parallel.Ref(p: me.baseAddress!), R = Parallel.Ref(p: ro.baseAddress!)
            // Empty arrays are never touched; the albedo pointer only fills the type.
            let E = Parallel.Ref(p: em.baseAddress ?? a.baseAddress!), F = Parallel.Ref(p: fi.baseAddress ?? h.baseAddress!)
            Parallel.rows(height) { rows in
                for y in rows {
                    for x in 0..<width {
                        let i = y * width + x
                        let s = program.sample(Vec2((Float(x) + 0.5) * px - hx, (Float(y) + 0.5) * px - 0.5))
                        A[i] = s.albedo; H[i] = s.relief; M[i] = s.metallic
                        R[i] = s.roughness
                        if emissive { E[i] = s.emission }
                        if filmed { F[i] = s.film }
                    }
                }
            }
        }}}}}}
        return m
    }

    public func compose(_ layers: [CardLayer], over stock: SurfaceMaps, base: MaterialSpec) -> SurfaceMaps {
        var maps = stock
        for layer in layers where layer.isVisible && layer.opacity > 0 {
            guard let bitmap = Self.nativeBitmap(for: layer, width: maps.width, height: maps.height)
                ?? rasterizer.bitmap(for: layer, width: maps.width, height: maps.height),
                bitmap.coverage.count == maps.albedo.count else { continue }
            Self.apply(layer, bitmap, to: &maps)
        }
        return maps
    }

    /// Motifs and gradients are drawn by the engine itself.
    static func nativeBitmap(for layer: CardLayer, width: Int, height: Int) -> LayerBitmap? {
        let px = 1 / Float(height)
        let hx = Float(width) * px / 2
        let t = layer.transform
        let scale = max(t.scale, 0.001)
        let rad = -t.rotation * .pi / 180
        @Sendable func local(_ x: Int, _ y: Int) -> Vec2 {
            rotate(Vec2((Float(x) + 0.5) * px - hx - t.x, (Float(y) + 0.5) * px - 0.5 - t.y), rad) / scale
        }
        switch layer.content {
        case .motif(let spec):
            let program = MotifProgram(spec, px: px / scale)
            var out = LayerBitmap(coverage: Array(repeating: 0, count: width * height))
            out.coverage.withUnsafeMutableBufferPointer { b in
                let C = Parallel.Ref(p: b.baseAddress!)
                Parallel.rows(height) { rows in
                    for y in rows { for x in 0..<width { C[y * width + x] = saturate(program.coverage(local(x, y))) } }
                }
            }
            return out

        case .gradient(let g):
            let stops = g.stops.sorted { $0.location < $1.location }
            guard let first = stops.first, let last = stops.last else { return nil }
            let table: [(RGB, Float, Float)] = stops.map { ($0.color.linear, $0.alpha, $0.location) }
            let dir = rotate(Vec2(1, 0), g.angle * .pi / 180)
            let extent = abs(dir.x) * hx + abs(dir.y) * 0.5
            var cov = [Float](repeating: 0, count: width * height)
            var col = [RGB](repeating: .zero, count: width * height)
            cov.withUnsafeMutableBufferPointer { cb in
            col.withUnsafeMutableBufferPointer { kb in
                let C = Parallel.Ref(p: cb.baseAddress!), K = Parallel.Ref(p: kb.baseAddress!)
                Parallel.rows(height) { rows in
                    for y in rows {
                        for x in 0..<width {
                            let p = local(x, y), i = y * width + x
                            let v = g.isRadial ? length(p) / 0.9 : dot(p, dir) / (2 * extent) + 0.5
                            if v <= first.location { K[i] = table[0].0; C[i] = first.alpha; continue }
                            if v >= last.location { K[i] = table[table.count - 1].0; C[i] = last.alpha; continue }
                            var k = 1
                            while table[k].2 < v { k += 1 }
                            let a = table[k - 1], b = table[k]
                            let f = (v - a.2) / max(b.2 - a.2, 1e-5)
                            K[i] = mix(a.0, b.0, f); C[i] = mix(a.1, b.1, f)
                        }
                    }
                }
            }}
            return LayerBitmap(coverage: cov, color: col)

        case .text, .image:
            return nil
        }
    }

    static func apply(_ layer: CardLayer, _ bitmap: LayerBitmap, to m: inout SurfaceMaps) {
        let w = m.width, h = m.height
        let f = layer.finish
        if f.relief != .flat, f.depth > 0 {
            let radius = Int(((0.0008 + 0.009 * f.bevel) * Float(h)).rounded())
            let soft = Blur.box(Blur.box(bitmap.coverage, w, h, radius: radius), w, h, radius: max(1, radius / 2))
            let k = (f.relief == .embossed ? 1 : -1) * f.depth * 0.009 * layer.opacity * (0.6 + f.bevel)
            for i in 0..<soft.count { m.relief[i] += soft[i] * k }
        }
        // An engraving sits in shadow; a blind mark otherwise keeps the stock's colour.
        let shade: Float = f.relief == .engraved ? 1 - 0.45 * f.depth : 1
        let solid = layer.color.linear
        let blend = layer.blend
        let glows = !m.emission.isEmpty
        for i in 0..<bitmap.coverage.count {
            let a = bitmap.coverage[i] * layer.opacity
            if a <= 0 { continue }
            if f.blind {
                m.albedo[i] *= mix(1, shade, a)
                if glows { m.emission[i] *= mix(1, shade, a) }
                continue
            }
            let src = bitmap.color?[i] ?? solid
            let dst = m.albedo[i]
            let mixed: RGB
            switch blend {
            case .normal: mixed = src
            case .multiply: mixed = src * dst
            case .screen: mixed = src + dst - src * dst
            case .overlay:
                let lo = 2 * src * dst
                let hi = 1 - 2 * (1 - src) * (1 - dst)
                mixed = lo.replacing(with: hi, where: dst .> RGB(repeating: 0.18))
            }
            m.albedo[i] = mix(dst, mixed, a)
            m.metallic[i] = mix(m.metallic[i], f.metallic, a)
            m.roughness[i] = mix(m.roughness[i], f.roughness, a)
            if glows { m.emission[i] *= 1 - a }
        }
    }
}

enum Blur {
    /// Separable box blur with clamped edges.
    static func box(_ src: [Float], _ w: Int, _ h: Int, radius r: Int) -> [Float] {
        guard r > 0 else { return src }
        let norm = 1 / Float(2 * r + 1)
        var mid = [Float](repeating: 0, count: src.count)
        var out = mid
        src.withUnsafeBufferPointer { s in
        mid.withUnsafeMutableBufferPointer { m in
        out.withUnsafeMutableBufferPointer { o in
            for y in 0..<h {
                let row = y * w
                var sum: Float = 0
                for k in -r...r { sum += s[row + min(max(k, 0), w - 1)] }
                for x in 0..<w {
                    m[row + x] = sum * norm
                    sum += s[row + min(x + r + 1, w - 1)] - s[row + max(x - r, 0)]
                }
            }
            var sums = [Float](repeating: 0, count: w)
            for k in -r...r {
                let row = min(max(k, 0), h - 1) * w
                for x in 0..<w { sums[x] += m[row + x] }
            }
            for y in 0..<h {
                let add = min(y + r + 1, h - 1) * w, sub = max(y - r, 0) * w
                for x in 0..<w {
                    o[y * w + x] = max(0, sums[x] * norm)
                    sums[x] += m[add + x] - m[sub + x]
                }
            }
        }}}
        return out
    }
}
