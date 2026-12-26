import Foundation

/// Resolution-independent ornament, evaluated as coverage in 0...1.
struct MotifProgram: Sendable {
    let kind: MotifKind
    let weight: Float
    let density: Float
    let seed: UInt32
    /// One output pixel in the motif's local space.
    let px: Float

    init(_ m: MotifSpec, px: Float) {
        kind = m.kind
        weight = pow(2, (m.weight - 0.5) * 3)
        density = m.density
        seed = m.seed &* 104_729
        self.px = max(px, 1e-5)
    }

    @inline(__always) private func fill(_ d: Float) -> Float { saturate(0.5 - d / px) }
    @inline(__always) private func stroke(_ d: Float, _ w: Float) -> Float {
        saturate((w - abs(d)) / px + 0.5) * min(1, 2 * w / px)
    }
    @inline(__always) private func box(_ p: Vec2, _ h: Vec2, _ r: Float) -> Float {
        let q = Vec2(abs(p.x) - h.x + r, abs(p.y) - h.y + r)
        return length(Vec2(max(q.x, 0), max(q.y, 0))) + min(max(q.x, q.y), 0) - r
    }
    @inline(__always) private func segment(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Float {
        let pa = p - a, ba = b - a
        return length(pa - ba * saturate(dot(pa, ba) / max(dot(ba, ba), 1e-9)))
    }

    func coverage(_ p: Vec2) -> Float {
        let hx = CardGeometry.aspect / 2
        switch kind {
        case .frame:
            let outer = box(p, Vec2(hx - 0.050, 0.450), 0.045)
            let inner = box(p, Vec2(hx - 0.066, 0.434), 0.034)
            return max(stroke(outer, 0.0030 * weight), stroke(inner, 0.0011 * weight))

        case .stripes:
            // A broad centre band with pinstripes either side.
            let w = 0.055 * weight
            let d = abs(p.x)
            var c = fill(d - w)
            let n = 1 + Int(density * 4)
            for i in 0..<n {
                let o = w + 0.022 + Float(i) * 0.02
                c = max(c, stroke(d - o, 0.0038 * max(0.4, 1 - Float(i) * 0.22)))
            }
            return c

        case .chevrons:
            let n = 3 + density * 14
            let y = p.x + abs(p.y) * 0.9
            let f = fract(y * n) - 0.5
            return fill((abs(f) - 0.16 * weight) / n * 0.74) * smoothstep(-0.8, 0.5, p.x)

        case .rosette:
            let r = length(p), a = atan2(p.y, p.x)
            guard r < 0.42 else { return 0 }
            let lobes = Float(6 + Int(density * 18))
            var c: Float = 0
            let families = 9
            for k in 0..<families {
                let ph = Float(k) / Float(families) * 2 * .pi
                for m in 0..<3 {
                    let base = 0.11 + Float(m) * 0.105
                    let amp: Float = 0.052
                    let ang = a * lobes + ph
                    let target = base + amp * sin(ang)
                    let slope = amp * lobes * cos(ang) / max(r, 0.02)
                    c = max(c, stroke((r - target) / (1 + slope * slope).squareRoot(), 0.0009 * weight))
                }
            }
            return max(c, max(stroke(r - 0.40, 0.0026 * weight), stroke(r - 0.387, 0.0009 * weight)))

        case .rings:
            let r = length(p)
            let n = 8 + density * 46
            let d = abs(fract(r * n) - 0.5) / n
            return stroke(d, 0.0013 * weight) * smoothstep(0.9, 0.2, r) * smoothstep(0.02, 0.05, r)

        case .gauge:
            let r = length(p), a = atan2(p.x, -p.y)
            let sweep: Float = 2.25
            let hub = max(stroke(r - 0.05, 0.0024 * weight), fill(r - 0.012))
            guard abs(a) < sweep + 0.05 else { return hub }
            let n = Float(24 + Int(density * 6) * 12)
            let t = (a + sweep) / (2 * sweep) * n
            let i = t.rounded()
            let d = (t - i) / n * 2 * sweep * r
            let major = Int(i) % 6 == 0
            let within = i >= 0 && i <= n
            let inner: Float = major ? 0.325 : 0.355
            var c = within ? stroke(d, (major ? 0.0032 : 0.0013) * weight) * fill(inner - r) * fill(r - 0.39) : 0
            c = max(c, stroke(r - 0.402, 0.0016 * weight))
            let needle = Vec2(sin(sweep * 0.62), -cos(sweep * 0.62))
            let along = dot(p, needle)
            if along > 0.05 { c = max(c, fill(abs(p.x * needle.y - p.y * needle.x) - 0.0055 * weight * (1 - along / 0.36)) * fill(along - 0.34)) }
            return max(c, hub)

        case .diagonal:
            let d = p.x * 0.52 + p.y * 0.854
            return max(fill(-d + 0.0), 0)

        case .laurel:
            var c: Float = 0
            let n = 9 + Int(density * 6)
            let q = Vec2(abs(p.x), p.y)
            let r = length(q), a = atan2(q.x, q.y)
            let lo: Float = 0.06, hi: Float = 2.62
            if a > lo, a < hi { c = stroke(r - 0.30, 0.0020 * weight) }
            for i in 0..<n {
                let t = Float(i) / Float(n - 1)
                let ang = mix(lo + 0.16, hi, t)
                let base = Vec2(sin(ang), cos(ang)) * 0.30
                let size = mix(0.078, 0.046, t)
                for side in [Float(-1), 1] {
                    let dir = Vec2(cos(ang), -sin(ang))
                    let out = Vec2(sin(ang), cos(ang)) * side
                    let axis = dir * 0.80 + out * 0.60
                    let centre = base + axis * size * 0.54
                    let d = q - centre
                    let u = dot(d, axis) / (size * 0.54)
                    let v = (d.x * axis.y - d.y * axis.x) / (size * 0.20)
                    // Leaf pointed at both ends.
                    let e = abs(v) - (1 - u * u)
                    if abs(u) < 1.1 { c = max(c, fill(e * size * 0.15) * (1 - stroke(v * size * 0.2, 0.0011))) }
                }
                if i == n - 1 { break }
            }
            return c

        case .deco:
            // Overlapping scalloped fans.
            let w = mix(0.36, 0.13, density)
            var c: Float = 0
            let row = (p.y / (w * 0.5)).rounded(.down)
            for j in stride(from: Float(2), through: 0, by: -1) {
                let ry = row + j
                let off = Int(ry) & 1 == 0 ? Float(0) : 0.5
                let cx = ((p.x / w - off).rounded() + off) * w
                let d = length(p - Vec2(cx, ry * w * 0.5 + w * 0.5)) / (w * 0.5)
                guard d <= 1.0 else { continue }
                c = 0
                for ring in [Float(1.0), 0.80, 0.60, 0.40, 0.2] {
                    c = max(c, stroke((d - ring + 0.02) * w * 0.5, 0.0017 * weight * (ring == 1 ? 1.7 : 1)))
                }
            }
            return c

        case .greekKey:
            // Meander border running round the card.
            let u: Float = 0.058
            let hy: Float = 0.5
            let e = min(hx - abs(p.x), hy - abs(p.y))
            let onSide = hx - abs(p.x) < hy - abs(p.y)
            let v = (e - 0.045) / u
            let t = onSide ? p.y * (p.x > 0 ? 1 : -1) : p.x * (p.y > 0 ? -1 : 1)
            var c = max(stroke(e - 0.038, 0.0015 * weight), stroke(e - 0.045 - u - 0.007, 0.0015 * weight))
            guard v >= 0, v <= 1 else { return c }
            let f = fract(t / u + 0.5)
            let q = Vec2(f * 5, (1 - v) * 5)
            let pts: [Vec2] = [Vec2(0, 4.5), Vec2(0.5, 4.5), Vec2(0.5, 0.5), Vec2(4.0, 0.5), Vec2(4.0, 3.4), Vec2(2.3, 3.4), Vec2(2.3, 2.0)]
            for i in 0..<pts.count - 1 { c = max(c, stroke(segment(q, pts[i], pts[i + 1]) * u / 5, 0.0030 * weight)) }
            return max(c, stroke(segment(q, Vec2(0.5, 4.5), Vec2(5, 4.5)) * u / 5, 0.0030 * weight))

        case .circuit:
            // Traces on a grid; each cell routes one bend and may end in a pad.
            let n = 7 + density * 12
            let q = p * n
            let ix = Int32(q.x.rounded(.down)), iy = Int32(q.y.rounded(.down))
            let f = Vec2(q.x - Float(ix) - 0.5, q.y - Float(iy) - 0.5)
            var c: Float = 0
            // Links shared by both neighbours so traces always connect.
            let right = Noise.cell(ix, iy, seed) > 0.44, left = Noise.cell(ix - 1, iy, seed) > 0.44
            let down = Noise.cell(ix, iy, seed &+ 1) > 0.52, up = Noise.cell(ix, iy - 1, seed &+ 1) > 0.52
            let w = 0.0024 * weight
            let ends: [(Bool, Vec2)] = [(right, Vec2(0.5, 0)), (left, Vec2(-0.5, 0)), (down, Vec2(0, 0.5)), (up, Vec2(0, -0.5))]
            let live = ends.filter(\.0).map(\.1)
            if live.count == 2, abs(dot(live[0], live[1])) < 0.01 {
                // 45° corner.
                let a = live[0] * 0.5, b = live[1] * 0.5
                c = max(stroke(segment(f, live[0], a) / n, w), max(stroke(segment(f, a, b) / n, w), stroke(segment(f, b, live[1]) / n, w)))
            } else {
                for e in live { c = max(c, stroke(segment(f, e, Vec2(0, 0)) / n, w)) }
                if live.count == 1 || live.count > 2 {
                    let r = length(f) / n
                    c = max(c * fill(0.010 * weight - r), stroke(r - 0.0095 * weight, w))
                }
            }
            return c

        case .waves:
            let n = 10 + density * 34
            let h = 0.10 * sin(p.x * 3.1 + 0.6) + 0.055 * sin(p.x * 6.7 + p.y * 2.2)
            let v = p.y + h * (0.6 + p.y)
            let slope = 1 + abs(0.31 * cos(p.x * 3.1 + 0.6)) * 0.6
            let d = abs(fract(v * n) - 0.5) / n / slope
            return stroke(d, 0.0013 * weight)

        case .rays:
            let a = atan2(p.y, p.x), r = length(p)
            let n = Float(12 + Int(density * 48))
            let t = a / (2 * .pi) * n
            let d = abs(fract(t) - 0.5) - 0.25
            return fill(d / n * 2 * .pi * r) * smoothstep(0.06, 0.12, r)

        case .constellation:
            let n = 3.2 + density * 4
            let q = p * n
            let ix = Int32(q.x.rounded(.down)), iy = Int32(q.y.rounded(.down))
            func star(_ i: Int32, _ j: Int32) -> (Vec2, Float) {
                (Vec2(Float(i) + 0.15 + 0.7 * Noise.cell(i, j, seed), Float(j) + 0.15 + 0.7 * Noise.cell(i, j, seed &+ 1)), Noise.cell(i, j, seed &+ 2))
            }
            var c: Float = 0
            for j in iy - 1...iy + 1 {
                for i in ix - 1...ix + 1 {
                    let (s, m) = star(i, j)
                    let r = length(q - s) / n
                    c = max(c, fill(r - (0.0022 + 0.0065 * m * m) * weight))
                    if m > 0.8 { c = max(c, stroke(r - 0.017 * weight, 0.0009 * weight)) }
                    if Noise.cell(i, j, seed &+ 3) > 0.42 {
                        let (e, _) = star(i + 1, j)
                        c = max(c, stroke(segment(q, s, e) / n, 0.0009 * weight) * 0.75)
                    }
                    if Noise.cell(i, j, seed &+ 4) > 0.58 {
                        let (e, _) = star(i, j + 1)
                        c = max(c, stroke(segment(q, s, e) / n, 0.0009 * weight) * 0.75)
                    }
                }
            }
            return c

        case .hexField:
            let n = 9 + density * 16
            let q = p * n
            let k = Vec2(1, 1.7320508)
            func wrap(_ v: Vec2) -> Vec2 { Vec2(v.x - (v.x / k.x).rounded() * k.x, v.y - (v.y / k.y).rounded() * k.y) }
            let a = wrap(q), b = wrap(q - k * 0.5)
            let g = dot(a, a) < dot(b, b) ? a : b
            let id = q - g
            let d = max(abs(g.x), abs(g.x) * 0.5 + abs(g.y) * 0.8660254)
            let size = saturate(0.5 + id.x / n * 0.85 + Noise.fbm(id * 0.22, octaves: 2, seed: seed) * 0.9)
            return fill((d - 0.47 * size * min(weight, 1.6)) / n) * (size > 0.06 ? 1 : 0)

        case .monogramRing:
            let r = length(p), a = atan2(p.y, p.x)
            let n = Float(48 + Int(density * 72))
            let bead = Vec2((fract(a / (2 * .pi) * n) - 0.5) / n * 2 * .pi * r, r - 0.262)
            return max(stroke(r - 0.285, 0.0036 * weight), max(stroke(r - 0.240, 0.0014 * weight), fill(length(bead) - 0.0042 * weight)))
        }
    }
}
