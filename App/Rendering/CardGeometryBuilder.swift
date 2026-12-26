import CardForgeCore
import SceneKit

/// Builds a card with rounded corners and a polished bevel, sized so the height is 1.
enum CardGeometryBuilder {
    static let width = CGFloat(CardGeometry.aspect)
    static let cornerRadius: CGFloat = 3.18 / 53.98
    static let thickness: CGFloat = 0.022
    static let bevel: CGFloat = 0.006

    private static func outline(inset: CGFloat, segments: Int = 14) -> [CGPoint] {
        let hx = width / 2 - inset, hy = 0.5 - inset, r = cornerRadius - inset
        let corners = [(hx - r, hy - r, 0.0), (-hx + r, hy - r, 0.5), (-hx + r, -hy + r, 1.0), (hx - r, -hy + r, 1.5)]
        return corners.flatMap { cx, cy, start in
            (0...segments).map { i in
                let a = (start + 0.5 * Double(i) / Double(segments)) * .pi
                return CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
            }
        }
    }

    /// Elements: 0 front, 1 back, 2 edge.
    static func make() -> SCNGeometry {
        var positions: [SCNVector3] = [], normals: [SCNVector3] = [], uvs: [CGPoint] = [], tangents: [SIMD4<Float>] = []
        var front: [Int32] = [], back: [Int32] = [], edge: [Int32] = []
        let inner = outline(inset: bevel), outer = outline(inset: 0), n = inner.count, z = thickness / 2

        func add(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ nx: CGFloat, _ ny: CGFloat, _ nz: CGFloat, flip: Bool = false) -> Int32 {
            positions.append(SCNVector3(x, y, z)); normals.append(SCNVector3(nx, ny, nz))
            let u = x / width + 0.5
            uvs.append(CGPoint(x: flip ? 1 - u : u, y: 0.5 - y))
            tangents.append(SIMD4(flip ? -1 : 1, 0, 0, 1))
            return Int32(positions.count - 1)
        }
        for side in [CGFloat(1), -1] {
            let centre = add(0, 0, z * side, 0, 0, side, flip: side < 0)
            let ring = inner.map { add($0.x, $0.y, z * side, 0, 0, side, flip: side < 0) }
            for i in 0..<n {
                let a = ring[i], b = ring[(i + 1) % n]
                if side > 0 { front += [centre, a, b] } else { back += [centre, b, a] }
            }
        }
        // Bevel, wall, bevel. Duplicated rings keep each edge crisp.
        func band(_ p: [CGPoint], _ pz: CGFloat, _ q: [CGPoint], _ qz: CGFloat, _ tilt: CGFloat) {
            func normal(_ i: Int) -> (CGFloat, CGFloat) {
                let dx = outer[i].x - inner[i].x, dy = outer[i].y - inner[i].y, l = max(hypot(dx, dy), 1e-6)
                return (dx / l, dy / l)
            }
            let k = sqrt(1 - tilt * tilt)
            let a = (0..<n).map { i in let m = normal(i); return add(p[i].x, p[i].y, pz, m.0 * k, m.1 * k, tilt) }
            let b = (0..<n).map { i in let m = normal(i); return add(q[i].x, q[i].y, qz, m.0 * k, m.1 * k, tilt) }
            for i in 0..<n {
                let j = (i + 1) % n
                edge += [a[i], b[i], b[j], a[i], b[j], a[j]]
            }
        }
        band(inner, z, outer, z - bevel, 0.7071)
        band(outer, z - bevel, outer, -z + bevel, 0)
        band(outer, -z + bevel, inner, -z, -0.7071)

        let tangentSource = SCNGeometrySource(
            data: tangents.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .tangent, vectorCount: tangents.count,
            usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        return SCNGeometry(
            sources: [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals), SCNGeometrySource(textureCoordinates: uvs), tangentSource],
            elements: [front, back, edge].map { SCNGeometryElement(indices: $0, primitiveType: .triangles) })
    }
}

enum CardMaterials {
    @MainActor static func apply(_ t: CardTextures, to geometry: SCNGeometry) {
        let face = SCNMaterial()
        face.lightingModel = .physicallyBased
        face.diffuse.contents = t.albedo
        face.metalness.contents = t.metalRough
        face.metalness.textureComponents = .red
        face.roughness.contents = t.metalRough
        face.roughness.textureComponents = .green
        face.normal.contents = t.normal
        face.normal.intensity = 0.7
        if let e = t.emission { face.emission.contents = e }
        if t.clearcoat > 0 {
            face.clearCoat.contents = CGFloat(t.clearcoat)
            face.clearCoatRoughness.contents = CGFloat(0.04)
        }
        for p in [face.diffuse, face.metalness, face.roughness, face.normal, face.emission] {
            p.maxAnisotropy = 16
            p.mipFilter = .linear
            p.wrapS = .clamp
            p.wrapT = .clamp
        }
        geometry.materials = [face, back, rim]
    }

    @MainActor static let back = metal(white: 0.10, roughness: 0.42)
    @MainActor static let rim = metal(white: 0.62, roughness: 0.2)

    @MainActor private static func metal(white: CGFloat, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(white: white, alpha: 1)
        m.metalness.contents = CGFloat(1)
        m.roughness.contents = roughness
        return m
    }
}

/// The room reflected in the cards: a dark studio with softboxes, in high dynamic range.
enum StudioEnvironment {
    static let image: CGImage = {
        let w = 1024, h = 512
        var px = [Float](repeating: 1, count: w * h * 4)
        struct Panel { var yaw, pitch, width, height, power: Float; var tint: SIMD3<Float> }
        let panels = [
            Panel(yaw: -0.75, pitch: 0.62, width: 0.62, height: 0.30, power: 9, tint: [1, 0.985, 0.96]),
            Panel(yaw: 0.95, pitch: 0.35, width: 0.10, height: 0.62, power: 7, tint: [0.95, 0.98, 1]),
            Panel(yaw: 0.12, pitch: 1.12, width: 1.1, height: 0.12, power: 5, tint: [1, 1, 1]),
            Panel(yaw: -0.2, pitch: -0.75, width: 0.9, height: 0.07, power: 1.6, tint: [1, 0.97, 0.93]),
            Panel(yaw: 2.6, pitch: 0.4, width: 0.5, height: 0.35, power: 5, tint: [0.96, 0.98, 1]),
            Panel(yaw: -2.5, pitch: 0.2, width: 0.12, height: 0.7, power: 6, tint: [1, 1, 1]),
        ]
        for y in 0..<h {
            let pitch: Float = (0.5 - (Float(y) + 0.5) / Float(h)) * .pi
            for x in 0..<w {
                // The centre of the image faces +Z, toward the viewer.
                let yaw: Float = ((Float(x) + 0.5) / Float(w) - 0.5) * 2 * .pi
                var c = SIMD3<Float>(repeating: 0.055 + 0.20 * smoothstep(-0.5, 1.4, pitch))
                for p in panels {
                    var dx = abs(yaw - p.yaw)
                    if dx > .pi { dx = 2 * .pi - dx }
                    let sx: Float = 1 - smoothstep(p.width - 0.05, p.width + 0.05, dx * max(0.2, cos(pitch)))
                    let sy: Float = 1 - smoothstep(p.height - 0.05, p.height + 0.05, abs(pitch - p.pitch))
                    // Softboxes are hotter in the middle.
                    let falloff: Float = 1 - 0.3 * dx / max(p.width, 0.01)
                    let power: Float = p.power * sx * sy * falloff
                    c += p.tint * power
                }
                let i = (y * w + x) * 4
                px[i] = max(0, c.x); px[i + 1] = max(0, c.y); px[i + 2] = max(0, c.z)
            }
        }
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let info = CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        return CGImage(width: w, height: h, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: w * 16,
                       space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, bitmapInfo: CGBitmapInfo(rawValue: info),
                       provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()
}
