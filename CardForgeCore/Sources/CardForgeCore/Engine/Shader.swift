import Foundation

/// 8-bit sRGB, RGBA, row-major, top row first.
public struct RenderedImage: Sendable {
    public let width: Int
    public let height: Int
    public var pixels: [UInt8]
}

/// Photographs the card in a virtual studio: one large softbox, one strip
/// light, and a graded room. Used for flat artwork; the 3D view lights the
/// same maps with SceneKit instead.
public enum StudioShader {
    /// Radiance arriving from direction `d` for a surface of roughness `r`.
    @inline(__always)
    static func studio(_ d: RGB, _ r: Float, _ axis: Vec2, _ shift: Float, _ key: Float, _ room: Float) -> Float {
        let t = dot(Vec2(d.x, d.y), axis) - shift
        let blur = 0.025 + 0.55 * r * r + 0.16 * r
        @inline(__always) func panel(_ c: Float, _ w: Float) -> Float {
            let x = abs(t - c)
            return (1 - smoothstep(w - blur * 0.5, w + blur, x)) * w / (w + blur * 0.55)
        }
        let grade = 0.20 + 0.24 * smoothstep(-0.55, 0.55, -d.y)
        return room * grade + key * (panel(0.13, 0.085) * 1.75 + panel(-0.19, 0.026) * 0.95 + panel(-0.52, 0.10) * 0.45 + panel(0.62, 0.12) * 0.4)
    }

    public static func render(_ m: SurfaceMaps, lighting l: LightingSpec) -> RenderedImage {
        let w = m.width, h = m.height
        let inv = 1 / Float(h)
        let aspect = Float(w) * inv
        let rad = l.angle * .pi / 180
        let axis = Vec2(cos(rad), sin(rad))
        let key = 0.25 + 1.5 * l.intensity
        let room = 0.35 + 1.3 * l.ambient
        let mirror = 0.4 + 1.2 * l.reflection
        let warm = (l.warmth - 0.5) * 2
        let tint = warm >= 0 ? mix(RGB(1, 1, 1), RGB(1.10, 0.98, 0.80), warm) : mix(RGB(1, 1, 1), RGB(0.84, 0.97, 1.14), -warm)
        // Slope is measured per card height, so relief looks the same at any size.
        let slopeScale = Float(h) * 0.5
        let coat = m.clearcoat, irid = m.iridescence
        var out = [UInt8](repeating: 255, count: w * h * 4)
        m.albedo.withUnsafeBufferPointer { A in
        m.relief.withUnsafeBufferPointer { H in
        m.metallic.withUnsafeBufferPointer { M in
        m.roughness.withUnsafeBufferPointer { R in
        m.emission.withUnsafeBufferPointer { E in
        m.film.withUnsafeBufferPointer { F in
        out.withUnsafeMutableBufferPointer { O in
            struct In: @unchecked Sendable {
                let A: UnsafeBufferPointer<RGB>, H: UnsafeBufferPointer<Float>, M: UnsafeBufferPointer<Float>
                let R: UnsafeBufferPointer<Float>, E: UnsafeBufferPointer<RGB>, F: UnsafeBufferPointer<Float>
            }
            let s = In(A: A, H: H, M: M, R: R, E: E, F: F)
            let o = Parallel.Ref(p: O.baseAddress!)
            Parallel.rows(h) { rows in
                for y in rows {
                    let up = max(y - 1, 0) * w, dn = min(y + 1, h - 1) * w
                    for x in 0..<w {
                        let i = y * w + x
                        let lf = max(x - 1, 0), rt = min(x + 1, w - 1)
                        let sx = (s.H[y * w + rt] - s.H[y * w + lf]) * slopeScale
                        let sy = (s.H[dn + x] - s.H[up + x]) * slopeScale
                        let nl = 1 / (sx * sx + sy * sy + 1).squareRoot()
                        let n = RGB(-sx * nl, -sy * nl, nl)
                        // Camera sits a little over two card heights away.
                        let px = (Float(x) + 0.5) * inv - aspect / 2, py = (Float(y) + 0.5) * inv - 0.5
                        let vl = 1 / (px * px + py * py + 5.3).squareRoot()
                        let v = RGB(-px * vl, -py * vl, 2.302 * vl)
                        let nv = max(0.05, dot(n, v))
                        let refl = n * (2 * nv) - v
                        let rough = s.R[i], metal = s.M[i], base = s.A[i]

                        let env = studio(refl, rough, axis, l.position * 0.6, key, room)
                        let fres = pow(1 - nv, 5)
                        var f0 = mix(RGB(repeating: 0.018), base, metal)
                        f0 += (RGB(repeating: 1) - f0) * fres * (1 - rough)
                        var spec = f0 * env * mix(1, mirror, 0.6 + 0.4 * metal)

                        if irid > 0 {
                            let ph = s.F[i] + refl.x * 0.9 - refl.y * 0.7 + (1 - nv) * 1.5
                            let film = RGB(
                                0.5 + 0.5 * cos(2 * .pi * ph),
                                0.5 + 0.5 * cos(2 * .pi * (ph + 0.33)),
                                0.5 + 0.5 * cos(2 * .pi * (ph + 0.67)))
                            spec *= mix(RGB(1, 1, 1), film * 1.55 + 0.12, irid)
                        }
                        let nd = saturate(n.z * 0.9 + (n.x * axis.x + n.y * axis.y) * 0.55)
                        let diffuse = base * (1 - metal) * (0.62 * room + 0.52 * key * nd)
                        var c = (diffuse + spec) * tint
                        if !s.E.isEmpty { c += s.E[i] }
                        if coat > 0 {
                            // The lacquer is flatter than what it covers.
                            let cn = RGB(n.x * 0.25, n.y * 0.25, 1)
                            let cr = cn * (2 * dot(cn, v)) - v
                            let e = studio(cr, 0.06, axis, l.position * 0.6, key, room * 0.25)
                            c = c * (1 - 0.06 * coat) + tint * (e * (0.008 + 0.35 * fres) * coat * mirror * (0.55 + 0.9 * saturate(0.5 - py)))
                        }
                        // Soft shoulder that keeps mid-tones where they are.
                        c = c * 1.22 * (1 + c * 0.16) / (1 + c * 0.62)
                        // Half-level dither keeps dark gradients free of banding.
                        let d = (Noise.cell(Int32(x), Int32(y), 77) - 0.5) / 255
                        let q = i * 4
                        o[q] = UInt8(saturate(ColorValue.toSRGB(c.x) + d) * 255 + 0.5)
                        o[q + 1] = UInt8(saturate(ColorValue.toSRGB(c.y) + d) * 255 + 0.5)
                        o[q + 2] = UInt8(saturate(ColorValue.toSRGB(c.z) + d) * 255 + 0.5)
                    }
                }
            }
        }}}}}}}
        return RenderedImage(width: w, height: h, pixels: out)
    }
}

/// Texture encodings for a physically based 3D renderer.
extension SurfaceMaps {
    private func encode(_ body: @Sendable (Int) -> SIMD3<Float>) -> RenderedImage {
        var out = [UInt8](repeating: 255, count: width * height * 4)
        let w = width
        out.withUnsafeMutableBufferPointer { b in
            let o = Parallel.Ref(p: b.baseAddress!)
            Parallel.rows(height) { rows in
                for i in rows.lowerBound * w..<rows.upperBound * w {
                    let c = body(i)
                    o[i * 4] = UInt8(saturate(c.x) * 255 + 0.5)
                    o[i * 4 + 1] = UInt8(saturate(c.y) * 255 + 0.5)
                    o[i * 4 + 2] = UInt8(saturate(c.z) * 255 + 0.5)
                }
            }
        }
        return RenderedImage(width: width, height: height, pixels: out)
    }

    /// sRGB base colour. Thin-film colour is folded in because SceneKit has no iridescence input.
    public func albedoImage() -> RenderedImage {
        encode { i in
            var c = albedo[i]
            if iridescence > 0 {
                let p = film[i]
                let f = RGB(0.5 + 0.5 * cos(2 * .pi * p), 0.5 + 0.5 * cos(2 * .pi * (p + 0.33)), 0.5 + 0.5 * cos(2 * .pi * (p + 0.67)))
                c *= mix(RGB(1, 1, 1), f * 1.4 + 0.15, iridescence)
            }
            return RGB(ColorValue.toSRGB(c.x), ColorValue.toSRGB(c.y), ColorValue.toSRGB(c.z))
        }
    }

    /// Nil when the card doesn't glow.
    public func emissionImage() -> RenderedImage? {
        guard !emission.isEmpty else { return nil }
        return encode { i in
            let c = emission[i]
            return RGB(ColorValue.toSRGB(c.x), ColorValue.toSRGB(c.y), ColorValue.toSRGB(c.z))
        }
    }

    /// R holds metalness, G holds roughness.
    public func metalRoughImage() -> RenderedImage { encode { RGB(metallic[$0], roughness[$0], 0) } }

    /// Tangent-space normals with +Y up.
    public func normalImage(strength: Float = 1) -> RenderedImage {
        let k = Float(height) * 0.5 * strength, w = width, h = height
        return encode { i in
            let x = i % w, y = i / w
            let sx = (relief[y * w + min(x + 1, w - 1)] - relief[y * w + max(x - 1, 0)]) * k
            let sy = (relief[min(y + 1, h - 1) * w + x] - relief[max(y - 1, 0) * w + x]) * k
            let l = 1 / (sx * sx + sy * sy + 1).squareRoot()
            return RGB(-sx * l, sy * l, l) * 0.5 + 0.5
        }
    }
}

public enum CardRenderer {
    public static func render(_ design: CardDesign, width: Int = CardGeometry.standardWidth, height: Int? = nil, rasterizer: any LayerRasterizer = NullRasterizer()) -> RenderedImage {
        let h = height ?? Int((Float(width) / CardGeometry.aspect).rounded())
        let maps = Compositor(rasterizer: rasterizer).maps(for: design, width: width, height: h)
        return StudioShader.render(maps, lighting: design.lighting)
    }
}
