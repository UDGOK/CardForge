import Foundation

public typealias RGB = SIMD3<Float>
public typealias Vec2 = SIMD2<Float>

@inlinable public func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inlinable public func mix(_ a: RGB, _ b: RGB, _ t: Float) -> RGB { a + (b - a) * t }
@inlinable public func saturate(_ x: Float) -> Float { min(max(x, 0), 1) }
@inlinable public func fract(_ x: Float) -> Float { x - x.rounded(.down) }
@inlinable public func dot(_ a: Vec2, _ b: Vec2) -> Float { a.x * b.x + a.y * b.y }
@inlinable public func dot(_ a: RGB, _ b: RGB) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
@inlinable public func length(_ a: Vec2) -> Float { dot(a, a).squareRoot() }
@inlinable public func luminance(_ c: RGB) -> Float { dot(c, RGB(0.2126, 0.7152, 0.0722)) }

@inlinable public func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    if e0 == e1 { return x < e0 ? 0 : 1 }
    let t = saturate((x - e0) / (e1 - e0))
    return t * t * (3 - 2 * t)
}

@inlinable public func rotate(_ p: Vec2, _ radians: Float) -> Vec2 {
    let c = cos(radians), s = sin(radians)
    return Vec2(p.x * c - p.y * s, p.x * s + p.y * c)
}

/// Deterministic, resolution-independent noise. Everything the engine draws is
/// a function of (position on card, seed), so an export at any size is the same
/// design with more detail, never an upscale.
public enum Noise {
    @inlinable static func hash(_ x: Int32, _ y: Int32, _ seed: UInt32) -> UInt32 {
        var h = UInt32(bitPattern: x) &* 0x8DA6_B343
        h ^= UInt32(bitPattern: y) &* 0xD816_3841
        h ^= seed &* 0xCB1A_B31F
        h ^= h >> 15; h = h &* 0x2C1B_3C6D
        h ^= h >> 12; h = h &* 0x297A_2D39
        h ^= h >> 15
        return h
    }

    /// Uniform value in 0..<1 for a lattice cell.
    @inlinable public static func cell(_ x: Int32, _ y: Int32, _ seed: UInt32) -> Float {
        Float(hash(x, y, seed) >> 8) * (1 / 16_777_216)
    }

    @inlinable static func grad(_ h: UInt32, _ x: Float, _ y: Float) -> Float {
        let u = Float(h & 0xFFFF) * (2 / 65535) - 1
        let v = Float(h >> 16) * (2 / 65535) - 1
        return u * x + v * y
    }

    /// Gradient noise, roughly -1...1.
    @inlinable public static func gradient(_ x: Float, _ y: Float, _ seed: UInt32) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int32(truncatingIfNeeded: Int(fx)), iy = Int32(truncatingIfNeeded: Int(fy))
        let dx = x - fx, dy = y - fy
        let u = dx * dx * dx * (dx * (dx * 6 - 15) + 10)
        let v = dy * dy * dy * (dy * (dy * 6 - 15) + 10)
        let a = grad(hash(ix, iy, seed), dx, dy)
        let b = grad(hash(ix &+ 1, iy, seed), dx - 1, dy)
        let c = grad(hash(ix, iy &+ 1, seed), dx, dy - 1)
        let d = grad(hash(ix &+ 1, iy &+ 1, seed), dx - 1, dy - 1)
        return mix(mix(a, b, u), mix(c, d, u), v) * 1.5
    }

    @inlinable public static func fbm(_ p: Vec2, octaves: Int, seed: UInt32, gain: Float = 0.5) -> Float {
        var q = p, amp: Float = 0.5, sum: Float = 0
        for i in 0..<octaves {
            sum += amp * gradient(q.x, q.y, seed &+ UInt32(i) &* 101)
            q = Vec2(q.x * 1.62 - q.y * 1.18 + 17.3, q.x * 1.18 + q.y * 1.62 + 9.1)
            amp *= gain
        }
        return sum
    }

    public struct Worley {
        public var f1: Float
        public var f2: Float
        public var id: UInt32
        public var offset: Vec2
    }

    public static func worley(_ p: Vec2, seed: UInt32) -> Worley {
        let cx = Int32(p.x.rounded(.down)), cy = Int32(p.y.rounded(.down))
        var f1: Float = 9, f2: Float = 9, id: UInt32 = 0, off = Vec2(0, 0)
        for j in Int32(-1)...1 {
            for i in Int32(-1)...1 {
                let h = hash(cx + i, cy + j, seed)
                let q = Vec2(Float(cx + i) + Float(h & 0xFFFF) / 65535, Float(cy + j) + Float(h >> 16) / 65535)
                let d = p - q
                let l = dot(d, d)
                if l < f1 { f2 = f1; f1 = l; id = h; off = d } else if l < f2 { f2 = l }
            }
        }
        return Worley(f1: f1.squareRoot(), f2: f2.squareRoot(), id: id, offset: off)
    }
}

/// Splits rows across cores.
enum Parallel {
    struct Ref<T>: @unchecked Sendable {
        let p: UnsafeMutablePointer<T>
        subscript(i: Int) -> T {
            @inline(__always) get { p[i] }
            @inline(__always) nonmutating set { p[i] = newValue }
        }
    }

    static func rows(_ count: Int, _ body: @Sendable (Range<Int>) -> Void) {
        guard count > 0 else { return }
        let chunk = max(8, count / (ProcessInfo.processInfo.activeProcessorCount * 4))
        let n = (count + chunk - 1) / chunk
        DispatchQueue.concurrentPerform(iterations: n) { i in
            body(i * chunk..<min(count, (i + 1) * chunk))
        }
    }
}
