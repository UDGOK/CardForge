import Foundation

/// sRGB colour, stored as components so project files stay readable.
public struct ColorValue: Codable, Hashable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float

    public init(_ r: Float, _ g: Float, _ b: Float) {
        self.r = saturate(r); self.g = saturate(g); self.b = saturate(b)
    }

    public init(_ hex: UInt32) {
        self.init(Float(hex >> 16 & 0xFF) / 255, Float(hex >> 8 & 0xFF) / 255, Float(hex & 0xFF) / 255)
    }

    public init?(hexString: String) {
        let s = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "# \n"))
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(v)
    }

    public var hexString: String {
        String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }

    /// Linear-light value used for shading.
    public var linear: RGB { RGB(Self.toLinear(r), Self.toLinear(g), Self.toLinear(b)) }

    public static func toLinear(_ c: Float) -> Float {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    public static func toSRGB(_ c: Float) -> Float {
        let x = saturate(c)
        return x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055
    }
}

/// The procedural structure of the card's surface.
public enum SurfaceKind: String, Codable, CaseIterable, Sendable {
    case satin, brushed, sunburst, polished, sandblasted, hammered
    case twillCarbon, forgedCarbon, marble, damascus, meteorite
    case guilloche, holographic, glass, heatTint, microMesh
    case contour, facets, nebula, neonGrid

    var isEmissive: Bool { [.glass, .microMesh, .nebula, .neonGrid].contains(self) }

    public var title: String {
        switch self {
        case .satin: "Satin"
        case .brushed: "Brushed"
        case .sunburst: "Sunburst"
        case .polished: "Polished"
        case .sandblasted: "Sandblasted"
        case .hammered: "Hammered"
        case .twillCarbon: "Twill Carbon"
        case .forgedCarbon: "Forged Carbon"
        case .marble: "Marble"
        case .damascus: "Damascus"
        case .meteorite: "Meteorite"
        case .guilloche: "Guilloché"
        case .holographic: "Holographic"
        case .glass: "Glass"
        case .heatTint: "Heat Tint"
        case .microMesh: "Micro Mesh"
        case .contour: "Contour"
        case .facets: "Facets"
        case .nebula: "Nebula"
        case .neonGrid: "Neon Grid"
        }
    }
}

/// A full description of the card stock. All unit parameters are 0...1.
public struct MaterialSpec: Codable, Hashable, Sendable {
    public var kind: SurfaceKind
    public var primary: ColorValue
    public var secondary: ColorValue
    public var accent: ColorValue
    /// 0 is a dielectric such as ceramic, 1 is bare metal.
    public var metallic: Float
    public var roughness: Float
    /// Strength of the texture's relief.
    public var relief: Float
    /// Feature size: 0.5 is nominal, larger means larger features.
    public var scale: Float
    /// Texture direction in degrees.
    public var angle: Float
    /// Pattern strength (vein amount, colour contrast, and so on).
    public var intensity: Float
    /// Glossy lacquer above the surface.
    public var clearcoat: Float
    /// Thin-film rainbow response.
    public var iridescence: Float
    public var seed: UInt32

    public init(
        _ kind: SurfaceKind, _ primary: UInt32, _ secondary: UInt32? = nil, _ accent: UInt32? = nil,
        metallic: Float = 1, roughness: Float = 0.35, relief: Float = 0.5, scale: Float = 0.5,
        angle: Float = 0, intensity: Float = 0.5, clearcoat: Float = 0, iridescence: Float = 0, seed: UInt32 = 1
    ) {
        self.kind = kind
        self.primary = ColorValue(primary)
        self.secondary = ColorValue(secondary ?? primary)
        self.accent = ColorValue(accent ?? secondary ?? primary)
        self.metallic = metallic
        self.roughness = roughness
        self.relief = relief
        self.scale = scale
        self.angle = angle
        self.intensity = intensity
        self.clearcoat = clearcoat
        self.iridescence = iridescence
        self.seed = seed
    }
}

/// The studio the card is photographed in.
public struct LightingSpec: Codable, Hashable, Sendable {
    /// Direction of the main softbox in degrees.
    public var angle: Float
    /// Moves the reflection across the card, -1...1.
    public var position: Float
    public var intensity: Float
    /// How much of the studio is visible in the surface.
    public var reflection: Float
    /// 0 is cool daylight, 0.5 neutral, 1 warm tungsten.
    public var warmth: Float
    public var ambient: Float

    public init(angle: Float = 28, position: Float = 0, intensity: Float = 0.5, reflection: Float = 0.5, warmth: Float = 0.5, ambient: Float = 0.5) {
        self.angle = angle
        self.position = position
        self.intensity = intensity
        self.reflection = reflection
        self.warmth = warmth
        self.ambient = ambient
    }
}
