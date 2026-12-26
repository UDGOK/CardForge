import Foundation

/// Physically based description of the finished card face. The flat artwork
/// and the 3D card are both derived from these maps.
public struct SurfaceMaps: Sendable {
    public let width: Int
    public let height: Int
    /// Linear base colour.
    public var albedo: [RGB]
    /// Relief in card heights.
    public var relief: [Float]
    public var metallic: [Float]
    public var roughness: [Float]
    /// Linear self-illumination. Empty when nothing glows.
    public var emission: [RGB]
    /// Thin-film phase. Empty when the stock isn't iridescent.
    public var film: [Float]
    public var clearcoat: Float
    public var iridescence: Float

    init(width: Int, height: Int, emissive: Bool, iridescence: Float) {
        self.width = width
        self.height = height
        let n = width * height
        albedo = Array(repeating: .zero, count: n)
        relief = Array(repeating: 0, count: n)
        metallic = Array(repeating: 0, count: n)
        roughness = Array(repeating: 0.5, count: n)
        emission = Array(repeating: .zero, count: emissive ? n : 0)
        film = Array(repeating: 0, count: iridescence > 0 ? n : 0)
        clearcoat = 0
        self.iridescence = iridescence
    }
}

struct SurfaceSample {
    var albedo: RGB
    var relief: Float = 0
    var metallic: Float
    var roughness: Float
    var emission: RGB = .zero
    var film: Float = 0
}

/// Evaluates a `MaterialSpec` at a point on the card.
struct SurfaceProgram: Sendable {
    let kind: SurfaceKind
    let c1: RGB, c2: RGB, c3: RGB
    let metal: Float, rough: Float, relief: Float, amount: Float
    /// Frequency multiplier; larger scale slider gives lower frequency.
    let freq: Float
    let angle: Float
    let seed: UInt32
    /// Size of one output pixel in card heights, used to filter fine patterns.
    let px: Float

    init(_ m: MaterialSpec, px: Float) {
        kind = m.kind
        c1 = m.primary.linear; c2 = m.secondary.linear; c3 = m.accent.linear
        metal = m.metallic; rough = m.roughness; relief = m.relief; amount = m.intensity
        freq = pow(2, (0.5 - m.scale) * 3)
        angle = m.angle * .pi / 180
        seed = m.seed &* 7919
        self.px = px
    }

    /// Fades a pattern to its average as it nears the pixel grid.
    @inline(__always) private func lod(_ wavelength: Float) -> Float { saturate(wavelength / px - 1) }

    /// Anti-aliased line of half-width `w` around distance `d`.
    @inline(__always) private func line(_ d: Float, _ w: Float) -> Float {
        saturate((w - abs(d)) / px + 0.5) * min(1, 2 * w / px)
    }

    @inline(__always) private func streaks(_ p: Vec2) -> Float {
        // Long along x, fine across y.
        let a = Noise.gradient(p.x * 1.4, p.y * 95, seed)
        let b = Noise.gradient(p.x * 3.1 + 40, p.y * 260, seed &+ 1) * lod(1 / 260)
        let c = Noise.gradient(p.x * 7 + 80, p.y * 620, seed &+ 2) * lod(1 / 620)
        return a * 0.34 + b * 0.38 + c * 0.34
    }

    /// `p` is centred, with x in ±aspect/2 and y in ±0.5.
    func sample(_ p0: Vec2) -> SurfaceSample {
        let p = rotate(p0, -angle)
        var s = SurfaceSample(albedo: c1, metallic: metal, roughness: rough)
        switch kind {
        case .satin:
            let n = Noise.fbm(p * 3 * freq, octaves: 3, seed: seed)
            let g = Noise.gradient(p.x * 420, p.y * 420, seed &+ 3) * lod(1 / 420)
            s.albedo = mix(c1, c2, saturate(0.5 + p0.y * 0.9 + n * 0.5) * amount)
            s.relief = g * 0.00016 * relief
            s.roughness = saturate(rough + g * 0.05)

        case .brushed:
            let q = Vec2(p.x, p.y) * freq
            let v = streaks(q)
            let deep = smoothstep(0.42, 0.62, Noise.gradient(q.x * 0.9 + 7, q.y * 150, seed &+ 5))
            let drift = Noise.fbm(p * 1.3, octaves: 3, seed: seed &+ 9)
            s.albedo = mix(c1, c2, saturate(0.5 + v * 0.9 * amount + drift * 0.35))
            s.albedo *= 1 - deep * 0.28 * relief
            s.relief = v * 0.00055 * relief - deep * 0.0003 * relief
            s.roughness = saturate(rough + v * 0.13)

        case .sunburst:
            let c = p0 - Vec2(0, 0)
            let r = length(c) * freq
            let a = atan2(c.y, c.x)
            let v = Noise.gradient(cos(a) * 46, sin(a) * 46, seed) * 0.45
                + Noise.gradient(cos(a) * 130, sin(a) * 130, seed &+ 1) * 0.4
                + Noise.gradient(r * 160, a * 2, seed &+ 2) * 0.18 * lod(1 / 160)
            // Anisotropic turning: four bright lobes, as on a watch dial.
            let lobes = pow(abs(cos(a + angle)), 6) + 0.55 * pow(abs(sin(a + angle)), 14)
            s.albedo = mix(c1, c2, saturate(lobes * amount * 1.5 + v * 0.35))
            s.relief = v * 0.0004 * relief
            s.roughness = saturate(rough + v * 0.1)

        case .polished:
            let q = p * freq
            let w = Vec2(Noise.fbm(q * 1.3, octaves: 2, seed: seed), Noise.fbm(q * 1.3 + 31, octaves: 2, seed: seed &+ 4))
            let n = Noise.fbm(q * 1.1 + w * 1.4, octaves: 2, seed: seed &+ 8)
            s.relief = n * 0.055 * relief
            s.albedo = mix(c1, c2, saturate(0.5 + n * 1.3 * amount))

        case .sandblasted:
            let q = p * freq
            let g = Noise.gradient(q.x * 240, q.y * 240, seed) * 0.6 * lod(1 / 240)
                + Noise.gradient(q.x * 520, q.y * 520, seed &+ 1) * 0.5 * lod(1 / 520)
            let cloud = Noise.fbm(p * 2.2, octaves: 4, seed: seed &+ 3)
            s.albedo = mix(c1, c2, saturate(0.5 + cloud * amount * 1.3 + g * 0.3))
            s.relief = g * 0.0007 * relief
            s.roughness = saturate(rough + cloud * 0.1)

        case .hammered:
            let w = Noise.worley(p * 11 * freq, seed: seed)
            let bowl = w.f1 * w.f1
            let edge = smoothstep(0, 0.16, w.f2 - w.f1)
            let g = Noise.gradient(p.x * 300, p.y * 300, seed &+ 2) * lod(1 / 300)
            s.relief = (bowl * 0.02 / freq + g * 0.00012) * relief
            s.albedo = mix(c2, c1, 0.45 + 0.55 * edge) * (1 - 0.25 * amount * (1 - edge))

        case .twillCarbon:
            carbonTwill(p, &s)

        case .forgedCarbon:
            forged(p, &s)

        case .marble:
            marble(p, &s)

        case .damascus:
            let q = p * freq
            let w1 = Noise.fbm(q * Vec2(1.7, 2.6), octaves: 4, seed: seed)
            let w2 = Noise.fbm(q * Vec2(2.4, 3.4) + w1 * 1.6 + 11, octaves: 4, seed: seed &+ 7)
            let f = q.y * 11 + w1 * 5.5 + w2 * 6
            // Irregular layer thickness keeps it from looking like contour lines.
            let layer = f + 0.35 * sin(f * 0.71) + 0.2 * Noise.gradient(f * 0.8, 3, seed &+ 2)
            let t = abs(fract(layer) * 2 - 1)
            let etch = smoothstep(0.38, 0.62, t)
            let fine = smoothstep(0.3, 0.7, abs(fract(layer * 3.02 + 0.3) * 2 - 1))
            let k = saturate(etch * 0.78 + fine * 0.22)
            let g = Noise.gradient(p.x * 380, p.y * 380, seed &+ 5) * lod(1 / 380)
            s.albedo = mix(c1, c2, mix(0.5, k, 0.35 + 0.65 * amount)) * (1 + g * 0.08)
            s.relief = (k * 0.0016 + g * 0.0001) * relief
            s.roughness = saturate(mix(rough + 0.16, rough - 0.06, k))

        case .meteorite:
            meteorite(p, &s)

        case .guilloche:
            let g = guilloche(p)
            s.relief = -g * 0.0011 * relief
            s.albedo = mix(c1, c2, g * amount)
            s.roughness = saturate(rough + 0.1 * g)

        case .holographic:
            let q = p * freq
            let warp = Noise.fbm(q * 1.4, octaves: 3, seed: seed)
            let facet = Noise.worley(q * 5 + warp, seed: seed &+ 3)
            let tilt = Float(facet.id & 0xFF) / 255
            let grain = Noise.gradient(q.x * 2.4, q.y * 190, seed &+ 6) * 0.5 + Noise.gradient(p.x * 460, p.y * 460, seed &+ 1) * 0.35 * lod(1 / 460)
            s.film = q.x * 1.15 + q.y * 0.55 + warp * 1.5 + (tilt - 0.5) * 0.35 * amount + grain * 0.12
            s.albedo = mix(c1, c2, saturate(0.5 + warp + (tilt - 0.5) * 0.4 * amount))
            s.relief = grain * 0.0004 * relief
            s.roughness = saturate(rough + (tilt - 0.5) * 0.15)

        case .glass:
            let q = p * freq
            let n = Noise.fbm(q * 0.9 + 3, octaves: 2, seed: seed)
            let sheet = Noise.fbm(q * Vec2(1.2, 0.7) + Vec2(n, -n) * 1.2, octaves: 2, seed: seed &+ 5)
            // Edge glow: light piped to the rim of a thick slab.
            let hx = CardGeometry.aspect / 2 - abs(p0.x), hy = 0.5 - abs(p0.y)
            let rim = exp(-min(hx, hy) * 60)
            s.albedo = mix(c1, c2, saturate(0.5 + p0.y * 0.7 + p0.x * 0.35 + sheet * 1.4 * amount))
            s.albedo = mix(s.albedo, c3, rim * 0.75)
            s.emission = s.albedo * (0.16 + 0.5 * rim) + c3 * smoothstep(0.1, 0.65, sheet) * 0.16
            s.relief = sheet * 0.03 * relief
            s.film = q.x * 0.7 + sheet * 1.6

        case .heatTint:
            let v = streaks(p * freq)
            let n = Noise.fbm(p * 1.6 * freq, octaves: 4, seed: seed)
            let t = saturate(0.5 + (p.x / CardGeometry.aspect) * 1.05 + n * 0.55 * amount)
            // Oxide colours in the order titanium takes them: straw, bronze, violet, blue, pale.
            let stops: [RGB] = [c1, RGB(0.55, 0.36, 0.12), RGB(0.32, 0.1, 0.24), c3, c2]
            let f = t * 4
            let i = min(3, Int(f))
            s.albedo = mix(stops[i], stops[i + 1], smoothstep(0, 1, f - Float(i))) * (1 + v * 0.25)
            s.relief = v * 0.0004 * relief
            s.roughness = saturate(rough + v * 0.1)

        case .microMesh:
            let n: Float = 46 * freq
            let q = rotate(p, .pi / 4) * n
            let c = Vec2(fract(q.x) - 0.5, fract(q.y) - 0.5)
            let d = max(abs(c.x), abs(c.y))
            let hole = 1 - smoothstep(0.24, 0.31, length(c) * 0.55 + d * 0.45)
            let k = hole * lod(1 / n)
            s.albedo = mix(c1, c2, k)
            s.relief = -k * 0.004 / freq * relief
            s.roughness = mix(rough, 0.85, k)
            s.metallic = mix(metal, metal * 0.3, k)
            s.emission = c2 * k * smoothstep(0.42, 0, length(c)) * amount * 0.9

        case .contour:
            let h = Noise.fbm(p * 1.35 * freq, octaves: 3, seed: seed) * 15
            let e: Float = 0.002
            let hx = Noise.fbm((p + Vec2(e, 0)) * 1.35 * freq, octaves: 3, seed: seed) * 15
            let hy = Noise.fbm((p + Vec2(0, e)) * 1.35 * freq, octaves: 3, seed: seed) * 15
            let slope = max(0.6, length(Vec2(hx - h, hy - h)) / e)
            let index = h.rounded()
            let major = Int(index) % 4 == 0
            let l = line((h - index) / slope, major ? 0.0022 : 0.0010)
            s.albedo = mix(c1, major ? c3 : c2, l * (0.4 + 0.6 * amount))
            s.relief = -l * 0.0016 * relief
            s.roughness = mix(rough, 0.25, l)
            s.metallic = mix(metal, 1, l)

        case .facets:
            facets(p, &s)

        case .nebula:
            let q = p * 1.5 * freq
            let w = Vec2(Noise.fbm(q, octaves: 5, seed: seed), Noise.fbm(q + 23, octaves: 5, seed: seed &+ 1))
            let r = Vec2(Noise.fbm(q + w * 2.6 + 5, octaves: 5, seed: seed &+ 2), Noise.fbm(q + w * 2.6 + 47, octaves: 5, seed: seed &+ 3))
            let n = Noise.fbm(q + r * 2.4, octaves: 5, seed: seed &+ 4)
            let k = saturate(0.5 + n * 1.5)
            s.albedo = mix(c1, c2, smoothstep(0.35, 0.9, k))
            s.albedo = mix(s.albedo, c3, smoothstep(0.12, 0.55, abs(r.x) * 1.5) * amount)
            let star = Noise.worley(p * 46, seed: seed &+ 9)
            let big = Float(star.id & 0x3FF) / 1023
            let lum = max(0, 1 - star.f1 / (0.03 + 0.10 * big * big)) * (big > 0.72 ? 1 : 0)
            s.emission = s.albedo * 0.3 * amount + RGB(repeating: lum * lum * 0.9 * amount)
            s.relief = n * 0.006 * relief

        case .neonGrid:
            neon(p0, &s)
        }
        return s
    }

    private func carbonTwill(_ p: Vec2, _ s: inout SurfaceSample) {
        let n: Float = 27 * freq
        let q = rotate(p, .pi / 4) * n
        let ix = q.x.rounded(.down), iy = q.y.rounded(.down)
        let fx = q.x - ix - 0.5, fy = q.y - iy - 0.5
        // 2x2 twill: the warp is on top for two of every four crossings.
        let phase = ((Int(ix) + Int(iy)) % 4 + 4) % 4
        let warp = phase < 2
        let across = warp ? fx : fy
        let along = warp ? fy : fx
        let first = warp ? phase == 0 : phase == 2
        let run = (first ? along + 0.5 : along - 0.5) * 0.5
        let tow = Noise.cell(Int32(warp ? ix : iy), warp ? 1 : 2, seed)
        let strand = Noise.gradient(across * 26 + tow * 90, along * 0.6, seed &+ 3) * lod(1 / (n * 26))
        let crown = 1 - across * across * 3.2
        let bend = 1 - run * run * 2.6
        let k = saturate(crown * bend)
        // Fibre direction decides how much light comes back.
        let dir: Float = warp ? 1 : 0.34
        let tone = saturate(dir * (0.35 + 0.65 * k) + strand * 0.22 + (tow - 0.5) * 0.12)
        s.albedo = mix(c1, c2, tone * (0.45 + 0.55 * amount))
        s.relief = (k * 0.0048 + strand * 0.0004) / freq * relief
        s.metallic = metal
        s.roughness = saturate(rough + (1 - k) * 0.2)
    }

    private func forged(_ p: Vec2, _ s: inout SurfaceSample) {
        // Overlapping chopped tows, each with one fibre direction.
        var tone: Float = 0, height: Float = 0, total: Float = 0
        for layer in 0..<4 {
            let l = UInt32(layer)
            let f = (4.6 + Float(layer) * 2.3) * freq
            let base = rotate(p, Float(layer) * 0.9 + 0.3)
            let warp = Vec2(Noise.fbm(base * 2.2, octaves: 3, seed: seed &+ l), Noise.fbm(base * 2.2 + 19, octaves: 3, seed: seed &+ l &+ 40))
            let q = (base * Vec2(1, 2.3) + warp * 0.22) * f
            let w = Noise.worley(q, seed: seed &+ l &* 13)
            let a = Float(w.id & 0xFFFF) / 65535 * .pi
            let along = rotate(p, a)
            let fibre = Noise.gradient(along.x * 9, along.y * 230, seed &+ (w.id & 63)) * lod(1 / 230)
                + Noise.gradient(along.x * 5, along.y * 80, seed &+ (w.id & 31)) * 0.6
            let facing = pow(abs(cos(a - 0.6)), 2.2)
            let presence = Float((w.id >> 9) & 0xFF) / 255
            let edge = smoothstep(0.0, 0.07, w.f2 - w.f1)
            let weight = pow(presence, 3) * edge + 0.02
            tone += weight * saturate(facing * 0.85 + 0.06 + fibre * 0.3)
            height += weight * presence
            total += weight
        }
        tone /= total; height /= total
        let k = smoothstep(0.06, 0.85, tone)
        s.albedo = mix(c1, c2, k * (0.4 + 0.6 * amount))
        s.albedo = mix(s.albedo, c3, smoothstep(0.72, 1, tone) * 0.35 * amount)
        s.relief = (height * 0.0016 + tone * 0.0016) * relief
        s.roughness = saturate(rough + (1 - k) * 0.18)
    }

    private func marble(_ p: Vec2, _ s: inout SurfaceSample) {
        let q = rotate(p, 0.55) * freq
        let w = Vec2(Noise.fbm(q * 1.7, octaves: 5, seed: seed), Noise.fbm(q * 1.7 + 37, octaves: 5, seed: seed &+ 3))
        let cloud = Noise.fbm(q * 2.1 + w * 1.5, octaves: 5, seed: seed &+ 6)
        func vein(_ f: Float, _ warp: Float, _ width: Float, _ sd: UInt32) -> Float {
            let at = q * f + w * warp + Float(sd) * 3.7
            let n = Noise.fbm(at, octaves: 5, seed: seed &+ sd, gain: 0.5)
            // Dividing by the slope turns the field into a distance, so veins stay
            // hairline fractures instead of pooling where the noise is flat.
            let e: Float = 0.02
            let gx = Noise.fbm(at + Vec2(e, 0), octaves: 3, seed: seed &+ sd, gain: 0.5) - Noise.fbm(at - Vec2(e, 0), octaves: 3, seed: seed &+ sd, gain: 0.5)
            let gy = Noise.fbm(at + Vec2(0, e), octaves: 3, seed: seed &+ sd, gain: 0.5) - Noise.fbm(at - Vec2(0, e), octaves: 3, seed: seed &+ sd, gain: 0.5)
            let slope = max(0.75, length(Vec2(gx, gy)) / (2 * e))
            // Thickness wanders so veins swell, thin out and break.
            let swell = saturate(0.42 + Noise.fbm(q * 1.9 + Float(sd), octaves: 3, seed: seed &+ sd &+ 50) * 2.1)
            let t = width * (0.12 + 2.2 * swell * swell)
            return 1 - smoothstep(t * 0.4, t + px * f, abs(n) / slope)
        }
        let main = vein(0.85, 0.55, 0.013, 11)
        let second = vein(1.6, 0.8, 0.008, 23) * 0.85
        let hair = vein(3.2, 1.0, 0.009, 31) * 0.4
        let v = saturate(max(main, second, hair) * (0.35 + amount))
        let halo = saturate(vein(0.85, 0.55, 0.06, 11)) * 0.16 * amount
        s.albedo = mix(c1, c2, saturate(0.42 + cloud * 1.2))
        s.albedo = mix(s.albedo, c3, halo * 0.6)
        s.albedo = mix(s.albedo, c3, v)
        s.metallic = mix(metal, 1, v)
        s.roughness = mix(rough, 0.24, v)
        s.relief = v * 0.0010 * relief + cloud * 0.0004 * relief
    }

    private func meteorite(_ p: Vec2, _ s: inout SurfaceSample) {
        let q = p * freq
        let warp = Noise.fbm(q * 1.5, octaves: 2, seed: seed) * 0.05
        var tone: Float = 0.42, h: Float = 0
        // Kamacite bands along three crystal directions.
        for (i, a) in [Float(0.18), 1.24, 2.27].enumerated() {
            let l = UInt32(i)
            let r = rotate(q, a) + warp
            let rowF = r.y * (11 + Float(i) * 2)
            let row = rowF.rounded(.down)
            let shift = Noise.cell(Int32(row), Int32(i), seed) * 9
            let len = 1.3 + 1.8 * Noise.cell(Int32(row), Int32(i) + 9, seed)
            let colF = r.x * len + shift
            let col = colF.rounded(.down)
            let h1 = Noise.cell(Int32(row) &* 31 &+ Int32(i), Int32(col), seed &+ l)
            let fy = abs(rowF - row - 0.5), fx = abs(colF - col - 0.5) / len * (11 + Float(i) * 2)
            let half: Float = 0.14 + 0.32 * h1
            guard h1 > 0.36, fy < half + 0.03 else { continue }
            let endCap = 0.5 / len * (11 + Float(i) * 2)
            let d = min(half - fy, endCap - fx)
            let inside = smoothstep(0, 0.05, d)
            let border = inside * (1 - smoothstep(0.05, 0.13, d))
            let along = Noise.gradient(r.x * 5, r.y * 260, seed &+ l) * lod(1 / 260)
            let t = 0.3 + 0.62 * fract(h1 * 7.31) + along * 0.14 - border * 0.24
            tone = mix(tone, t, inside)
            h = mix(h, 0.4 + 0.6 * h1, inside)
        }
        let g = Noise.gradient(p.x * 330, p.y * 330, seed &+ 8) * lod(1 / 330)
        s.albedo = mix(c1, c2, saturate(mix(0.5, tone, 0.3 + 0.7 * amount) + g * 0.06))
        s.relief = (h * 0.0010 + g * 0.0001) * relief
        s.roughness = saturate(rough + (0.5 - tone) * 0.2)
    }

    private func guilloche(_ p: Vec2) -> Float {
        // Engine turning: families of phase-shifted waves around an off-centre rosette.
        let c = p - Vec2(-0.32, 0)
        let r = length(c), a = atan2(c.y, c.x)
        var cover: Float = 0
        let rings: Float = 34 * freq
        for k in 0..<3 {
            let ph = Float(k) * 2 * .pi / 3
            let f = r * rings + 0.55 * sin(a * 24 + ph) * smoothstep(0.02, 0.2, r) + 0.35 * sin(a * 8 - ph + r * 9)
            let env = smoothstep(0.02, 0.2, r)
            let dr = rings + 3.15 * cos(a * 8 - ph + r * 9)
            let da = (13.2 * env * cos(a * 24 + ph) + 2.8 * cos(a * 8 - ph + r * 9)) / max(r, 0.02)
            let d = abs(fract(f) - 0.5) / length(Vec2(dr, da))
            cover = max(cover, line(d, 0.0011))
        }
        let sweep = p.y * 40 * freq + 1.3 * sin(p.x * 13) + 0.5 * sin(p.x * 31 + 1)
        let back = line(abs(fract(sweep) - 0.5) / (40 * freq), 0.0008) * 0.6
        return mix(cover, back, smoothstep(0.40, 0.44, r))
    }

    private func facets(_ p: Vec2, _ s: inout SurfaceSample) {
        // Jittered triangle mesh with one tone and tilt per facet.
        let n: Float = 5.2 * freq
        let q = p * n
        let ix = Int32(q.x.rounded(.down)), iy = Int32(q.y.rounded(.down))
        func pt(_ i: Int32, _ j: Int32) -> Vec2 {
            Vec2(Float(i) + 0.76 * (Noise.cell(i, j, seed) - 0.5), Float(j) + 0.76 * (Noise.cell(i, j, seed &+ 1) - 0.5))
        }
        func cross(_ a: Vec2, _ b: Vec2) -> Float { a.x * b.y - a.y * b.x }
        for j in iy - 1...iy + 1 {
            for i in ix - 1...ix + 1 {
                let a = pt(i, j), b = pt(i + 1, j), c = pt(i, j + 1), d = pt(i + 1, j + 1)
                for t in 0..<2 {
                    let (u, v, w) = t == 0 ? (a, b, c) : (b, d, c)
                    let e0 = cross(v - u, q - u), e1 = cross(w - v, q - v), e2 = cross(u - w, q - w)
                    guard e0 >= 0, e1 >= 0, e2 >= 0 else { continue }
                    let k = Noise.cell(i &* 2 &+ Int32(t), j, seed &+ 5)
                    let tilt = Noise.cell(i &* 2 &+ Int32(t), j, seed &+ 6) - 0.5
                    let edge = min(e0 / length(v - u), e1 / length(w - v), e2 / length(u - w)) / n
                    let l = 1 - saturate(edge / max(px, 0.0009))
                    s.albedo = mix(c1, c2, saturate(0.5 + (k - 0.5) * (0.5 + amount)))
                    s.albedo = mix(s.albedo, c3, l * 0.7 * amount)
                    let g = (q - u) / n
                    s.relief = (g.x * (k - 0.5) + g.y * tilt) * 0.34 * relief
                    s.roughness = saturate(rough + (k - 0.5) * 0.18)
                    return
                }
            }
        }
    }

    private func neon(_ p: Vec2, _ s: inout SurfaceSample) {
        let horizon: Float = 0.06
        let below = p.y - horizon
        var glow = RGB.zero
        if below > 0 {
            let z = 0.16 / (below + 0.012)
            let x = p.x * z * 5.2 * freq
            let y = (z * 1.9 + 0.35) * freq
            let wx = abs(fract(x + 0.5) - 0.5) / (z * 5.2 * freq)
            let dz = max(0.0001, 0.16 / ((below + 0.012) * (below + 0.012)) * 1.9 * freq)
            let wy = abs(fract(y + 0.5) - 0.5) / dz
            let fade = smoothstep(0, 0.09, below)
            let core = max(line(wx, 0.0018), line(wy, 0.0018))
            let halo = exp(-min(wx, wy) * 90) * 0.42
            glow += mix(c3, c2, smoothstep(0, 0.44, below)) * (core * 1.5 + halo) * fade
        } else {
            let c = p - Vec2(0, horizon - 0.02)
            let r = length(c)
            let sun = smoothstep(0.262, 0.262 - max(px, 0.002), r)
            let slot = fract(c.y * 24)
            let gap = smoothstep(-0.02, -0.26, c.y) * 0.8 + 0.16
            let bars = c.y > -0.17 ? saturate((gap - slot) * 24) : 1
            glow += mix(c2, c3, saturate(-c.y / 0.26)) * sun * bars * 1.05
            glow += c2 * exp(-max(0, r - 0.26) * 11) * 0.3
            let star = Noise.worley(p * 30, seed: seed)
            if star.id & 7 == 0 { glow += RGB(repeating: max(0, 1 - star.f1 * 18) * 0.7 * (1 - sun)) }
        }
        glow += mix(c2, c3, 0.5) * exp(-abs(below) * 60) * 0.9
        s.albedo = c1
        s.emission = glow * (0.4 + 1.2 * amount)
        s.roughness = rough
    }
}
