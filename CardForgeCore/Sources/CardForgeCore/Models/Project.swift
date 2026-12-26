import Foundation

public enum CardGeometry {
    /// The canvas size used for Wallet card artwork.
    public static let standardWidth = 1536
    public static let standardHeight = 969
    public static let aspect = Float(standardWidth) / Float(standardHeight)
}

public enum BlendMode: String, Codable, CaseIterable, Sendable {
    case normal, multiply, screen, overlay

    public var title: String { rawValue.capitalized }
}

public enum ReliefStyle: String, Codable, CaseIterable, Sendable {
    case flat, embossed, engraved

    public var title: String { rawValue.capitalized }
}

/// How a layer sits on the card stock.
public struct LayerFinish: Codable, Hashable, Sendable {
    public var relief: ReliefStyle
    /// 0...1
    public var depth: Float
    /// Softness of the raised or cut edge, 0...1.
    public var bevel: Float
    /// 0 is printed ink, 1 is metal foil.
    public var metallic: Float
    public var roughness: Float
    /// Keeps the stock's own colour, for blind emboss and blind engrave.
    public var blind: Bool

    public init(relief: ReliefStyle = .flat, depth: Float = 0.5, bevel: Float = 0.3, metallic: Float = 0, roughness: Float = 0.4, blind: Bool = false) {
        self.relief = relief
        self.depth = depth
        self.bevel = bevel
        self.metallic = metallic
        self.roughness = roughness
        self.blind = blind
    }

    public static func foil(_ relief: ReliefStyle = .flat, depth: Float = 0.5, roughness: Float = 0.22) -> Self {
        Self(relief: relief, depth: depth, metallic: 1, roughness: roughness)
    }

    public static func blind(_ relief: ReliefStyle, depth: Float = 0.6, bevel: Float = 0.3) -> Self {
        Self(relief: relief, depth: depth, bevel: bevel, blind: true)
    }
}

/// Position in card units: (0,0) is the centre, y grows downward, and 1 is the card height.
public struct LayerTransform: Codable, Hashable, Sendable {
    public var x: Float
    public var y: Float
    public var scale: Float
    /// Degrees, clockwise.
    public var rotation: Float

    public init(x: Float = 0, y: Float = 0, scale: Float = 1, rotation: Float = 0) {
        self.x = x
        self.y = y
        self.scale = scale
        self.rotation = rotation
    }
}

public enum MotifKind: String, Codable, CaseIterable, Sendable {
    case frame, stripes, chevrons, rosette, rings, gauge, diagonal, laurel
    case deco, greekKey, circuit, waves, rays, constellation, hexField, monogramRing

    public var title: String {
        switch self {
        case .frame: "Frame"
        case .stripes: "Racing Stripes"
        case .chevrons: "Chevrons"
        case .rosette: "Rosette"
        case .rings: "Rings"
        case .gauge: "Gauge"
        case .diagonal: "Diagonal"
        case .laurel: "Laurel"
        case .deco: "Deco Fans"
        case .greekKey: "Meander"
        case .circuit: "Circuit"
        case .waves: "Waves"
        case .rays: "Rays"
        case .constellation: "Constellation"
        case .hexField: "Hex Field"
        case .monogramRing: "Monogram Ring"
        }
    }
}

public struct MotifSpec: Codable, Hashable, Sendable {
    public var kind: MotifKind
    /// Stroke weight, 0...1 with 0.5 nominal.
    public var weight: Float
    /// Repetition count or density, 0...1.
    public var density: Float
    public var seed: UInt32

    public init(_ kind: MotifKind, weight: Float = 0.5, density: Float = 0.5, seed: UInt32 = 1) {
        self.kind = kind
        self.weight = weight
        self.density = density
        self.seed = seed
    }
}

public struct TextSpec: Codable, Hashable, Sendable {
    public var string: String
    public var fontName: String
    /// Cap size relative to card height.
    public var size: Float
    public var tracking: Float
    public var isMonogram: Bool

    public init(_ string: String, fontName: String = "Didot", size: Float = 0.12, tracking: Float = 0, isMonogram: Bool = false) {
        self.string = string
        self.fontName = fontName
        self.size = size
        self.tracking = tracking
        self.isMonogram = isMonogram
    }
}

public struct GradientSpec: Codable, Hashable, Sendable {
    public struct Stop: Codable, Hashable, Sendable {
        public var color: ColorValue
        public var alpha: Float
        public var location: Float

        public init(_ color: ColorValue, alpha: Float = 1, at location: Float) {
            self.color = color
            self.alpha = alpha
            self.location = location
        }
    }

    public var stops: [Stop]
    public var angle: Float
    public var isRadial: Bool

    public init(stops: [Stop], angle: Float = 0, isRadial: Bool = false) {
        self.stops = stops
        self.angle = angle
        self.isRadial = isRadial
    }
}

public struct ImageSpec: Codable, Hashable, Sendable {
    /// File name inside the project's asset folder.
    public var asset: String
    /// Width divided by height of the source.
    public var aspect: Float

    public init(asset: String, aspect: Float) {
        self.asset = asset
        self.aspect = aspect
    }
}

public enum LayerContent: Codable, Hashable, Sendable {
    case image(ImageSpec)
    case text(TextSpec)
    case motif(MotifSpec)
    case gradient(GradientSpec)

    public var symbolName: String {
        switch self {
        case .image: "photo"
        case .text(let t): t.isMonogram ? "signature" : "textformat"
        case .motif: "seal"
        case .gradient: "circle.lefthalf.filled"
        }
    }
}

public struct CardLayer: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var isVisible: Bool
    public var isLocked: Bool
    public var opacity: Float
    public var blend: BlendMode
    public var transform: LayerTransform
    public var color: ColorValue
    public var finish: LayerFinish
    public var content: LayerContent

    public init(
        _ name: String, _ content: LayerContent, color: ColorValue = ColorValue(0xFFFFFF),
        finish: LayerFinish = LayerFinish(), opacity: Float = 1, blend: BlendMode = .normal,
        transform: LayerTransform = LayerTransform(), id: UUID = UUID()
    ) {
        self.id = id
        self.name = name
        self.isVisible = true
        self.isLocked = false
        self.opacity = opacity
        self.blend = blend
        self.transform = transform
        self.color = color
        self.finish = finish
        self.content = content
    }
}

/// Everything needed to render a card at any size.
public struct CardDesign: Codable, Hashable, Sendable {
    public var material: MaterialSpec
    public var lighting: LightingSpec
    /// Bottom to top.
    public var layers: [CardLayer]

    public init(material: MaterialSpec, lighting: LightingSpec = LightingSpec(), layers: [CardLayer] = []) {
        self.material = material
        self.lighting = lighting
        self.layers = layers
    }
}

/// A saved card in the user's collection.
public struct CardProject: Codable, Hashable, Sendable, Identifiable {
    public static let currentFormat = 1

    public var format: Int
    public var id: UUID
    public var name: String
    public var created: Date
    public var modified: Date
    /// The library design this began from, if any.
    public var origin: String?
    public var design: CardDesign

    public init(name: String, design: CardDesign, origin: String? = nil, id: UUID = UUID(), now: Date = Date()) {
        self.format = Self.currentFormat
        self.id = id
        self.name = name
        self.created = now
        self.modified = now
        self.origin = origin
        self.design = design
    }
}
