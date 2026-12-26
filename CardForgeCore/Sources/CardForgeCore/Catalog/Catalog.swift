import Foundation

public enum CardCollection: String, Codable, CaseIterable, Sendable, Identifiable {
    case noir, metals, gold, carbon, stone, light, motorsport, engraved, ceramic, future

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .noir: "Noir"
        case .metals: "Titanium & Steel"
        case .gold: "Precious"
        case .carbon: "Carbon"
        case .stone: "Stone"
        case .light: "Glass & Light"
        case .motorsport: "Motorsport"
        case .engraved: "Engraved"
        case .ceramic: "Ceramic & Lacquer"
        case .future: "Future"
        }
    }
}

public struct CatalogDesign: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let collection: CardCollection
    public let summary: String
    public let design: CardDesign

    init(_ id: String, _ name: String, _ collection: CardCollection, _ summary: String,
         _ material: MaterialSpec, _ lighting: LightingSpec = LightingSpec(), _ layers: [CardLayer] = []) {
        self.id = id
        self.name = name
        self.collection = collection
        self.summary = summary
        // Layer ids derive from the design id so rendering and caching are repeatable.
        var fixed = layers
        for i in fixed.indices { fixed[i].id = Self.stableID("\(id)/\(i)") }
        design = CardDesign(material: material, lighting: lighting, layers: fixed)
    }

    private static func stableID(_ s: String) -> UUID {
        let d = SHA1.hash(Array(s.utf8))
        return UUID(uuid: (d[0], d[1], d[2], d[3], d[4], d[5], d[6], d[7], d[8], d[9], d[10], d[11], d[12], d[13], d[14], d[15]))
    }
}

private func motif(
    _ kind: MotifKind, _ color: UInt32 = 0xFFFFFF, _ finish: LayerFinish = .foil(.embossed), weight: Float = 0.5, density: Float = 0.5,
    x: Float = 0, y: Float = 0, scale: Float = 1, rotation: Float = 0, opacity: Float = 1, seed: UInt32 = 1
) -> CardLayer {
    CardLayer(kind.title, .motif(MotifSpec(kind, weight: weight, density: density, seed: seed)), color: ColorValue(color),
              finish: finish, opacity: opacity, transform: LayerTransform(x: x, y: y, scale: scale, rotation: rotation))
}

private func light(_ angle: Float = 28, _ position: Float = 0, _ intensity: Float = 0.5, reflection: Float = 0.5, warmth: Float = 0.5, ambient: Float = 0.5) -> LightingSpec {
    LightingSpec(angle: angle, position: position, intensity: intensity, reflection: reflection, warmth: warmth, ambient: ambient)
}

public enum Catalog {
    public static let designs: [CatalogDesign] = noir + metals + gold + carbon + stone + glass + motorsport + engraved + ceramic + future

    public static func design(id: String) -> CatalogDesign? { index[id] }
    private static let index = Dictionary(uniqueKeysWithValues: designs.map { ($0.id, $0) })

    static let noir: [CatalogDesign] = [
        .init("praetor-black", "Praetor Black", .noir, "Anodised black titanium, platinum frame and a struck laurel.",
              .init(.brushed, 0x1B1C1F, 0x34363B, roughness: 0.42, relief: 0.35, intensity: 0.4, seed: 3), light(24, -0.1, 0.55),
              [motif(.frame, 0xC9CCD2), motif(.laurel, 0xC9CCD2, .foil(.embossed, depth: 0.8), scale: 0.82)]),
        .init("obsidian", "Obsidian", .noir, "Volcanic glass, broken along broad conchoidal planes.",
              .init(.facets, 0x0C0C0E, 0x1B1B1F, 0x2A2A2F, metallic: 0.7, roughness: 0.34, relief: 0.35, scale: 0.95, intensity: 0.3, clearcoat: 0.25, seed: 5), light(40, 0.1, 0.55)),
        .init("stealth", "Stealth", .noir, "Black hexagons on black. Only the light gives it away.",
              .init(.sandblasted, 0x121214, 0x1D1D20, metallic: 0.7, roughness: 0.58, relief: 0.5, intensity: 0.4, seed: 8), light(32, 0, 0.6),
              [motif(.hexField, 0x050506, LayerFinish(relief: .engraved, depth: 0.5, bevel: 0.1, metallic: 0.9, roughness: 0.16), density: 0.35, seed: 4)]),
        .init("black-gold", "Midas Noir", .noir, "Black lacquer, 24K inlay.",
              .init(.satin, 0x0B0B0C, 0x17171A, metallic: 0, roughness: 0.3, relief: 0.1, intensity: 0.5, clearcoat: 1, seed: 6), light(30, 0.05, 0.55),
              [motif(.greekKey, 0xE8B54A), motif(.monogramRing, 0xE8B54A, scale: 0.9)]),
        .init("gunmetal", "Gunmetal", .noir, "Parkerised steel with one machined line.",
              .init(.brushed, 0x33363B, 0x565A61, roughness: 0.36, relief: 0.6, angle: 90, intensity: 0.6, seed: 12), light(18, -0.15, 0.55)),
        .init("nocturne", "Nocturne", .noir, "Black guilloché under deep lacquer.",
              .init(.guilloche, 0x26272B, 0x08080A, metallic: 1, roughness: 0.28, relief: 0.7, scale: 0.55, intensity: 0.7, clearcoat: 0.8, seed: 2), light(26, 0, 0.6)),
    ]

    static let metals: [CatalogDesign] = [
        .init("platinum-titanium", "Platinum Titanium", .metals, "Long-grain brushed titanium with a platinum cast.",
              .init(.brushed, 0xB4B5B8, 0xDCDDE0, roughness: 0.34, relief: 0.5, intensity: 0.5, seed: 21), light(24, 0, 0.5)),
        .init("aerospace", "Grade Five", .metals, "Bead-blasted 6Al-4V, the way it leaves the airframe shop.",
              .init(.sandblasted, 0x8B8A88, 0xA6A4A0, roughness: 0.48, relief: 0.8, intensity: 0.4, seed: 22), light(34, 0.1, 0.55),
              [motif(.circuit, 0xFFFFFF, .blind(.engraved, depth: 0.45, bevel: 0.05), weight: 0.6, density: 0.15, opacity: 0.8, seed: 5)]),
        .init("midnight-titanium", "Midnight Titanium", .metals, "Blue-black PVD over brushed titanium.",
              .init(.brushed, 0x16264A, 0x2E4A86, roughness: 0.33, relief: 0.45, intensity: 0.5, seed: 23), light(26, -0.05, 0.6)),
        .init("damascus", "Damascus", .metals, "Pattern-welded steel, acid etched.",
              .init(.damascus, 0x44464A, 0xD0D2D6, roughness: 0.34, relief: 0.7, scale: 0.5, intensity: 0.8, seed: 24), light(30, 0, 0.5)),
        .init("damascus-bronze", "Damascus Bronze", .metals, "Copper and dark steel folded together.",
              .init(.damascus, 0x2A1D18, 0xD98E5A, roughness: 0.32, relief: 0.7, scale: 0.58, angle: 25, intensity: 0.8, seed: 31), light(30, 0, 0.52)),
        .init("mercury", "Mercury", .metals, "Liquid chrome at rest.",
              .init(.polished, 0xE4E6EA, 0xFFFFFF, roughness: 0.05, relief: 1, scale: 0.5, intensity: 0.3, seed: 26), light(30, 0, 0.55, ambient: 0.35)),
        .init("meteorite", "Muonionalusta", .metals, "Widmanstätten lattice from a cooled asteroid core.",
              .init(.meteorite, 0x62656B, 0xD4D7DC, roughness: 0.34, relief: 0.8, scale: 0.5, intensity: 0.8, seed: 27), light(28, 0, 0.5)),
        .init("burnt-titanium", "Heat Tint", .metals, "Torch-coloured titanium, straw through violet to blue.",
              .init(.heatTint, 0xB9B4A6, 0x9FC4E0, 0x1E4FB8, roughness: 0.28, relief: 0.4, intensity: 0.55, seed: 28), light(24, 0, 0.58)),
        .init("hammered-steel", "Forge", .metals, "Hand-planished steel.",
              .init(.hammered, 0xA9ADB3, 0x6E7278, roughness: 0.24, relief: 0.8, scale: 0.5, intensity: 0.5, seed: 29), light(30, 0, 0.5)),
        .init("sundial", "Sunray", .metals, "Turned silver that fans open under light.",
              .init(.sunburst, 0x9DA1A8, 0xF1F3F6, roughness: 0.26, relief: 0.5, angle: 20, intensity: 0.7, seed: 30), light(20, 0, 0.48)),
        .init("emerald-metallic", "Emerald Sunray", .metals, "Green enamel over an engine-turned base.",
              .init(.sunburst, 0x01301F, 0x0F9A63, metallic: 0.95, roughness: 0.24, relief: 0.4, angle: 35, intensity: 0.8, clearcoat: 0.8, seed: 32), light(32, 0, 0.6)),
    ]

    static let gold: [CatalogDesign] = [
        .init("bullion", "Bullion", .gold, "Mirror-polished 24K with a soft pour line.",
              .init(.polished, 0xF0B63C, 0xFFD978, roughness: 0.14, relief: 0.55, scale: 0.66, intensity: 0.5, seed: 41), light(28, 0, 0.55, warmth: 0.6)),
        .init("rose-gold", "Rose Gold", .gold, "18K rose, vertically brushed.",
              .init(.brushed, 0xD89A83, 0xF3C3AF, roughness: 0.3, relief: 0.4, angle: 90, intensity: 0.5, seed: 42), light(22, 0, 0.5)),
        .init("champagne", "Champagne", .gold, "Pale gold, bead blasted.",
              .init(.sandblasted, 0xD6BE93, 0xEBD9B4, roughness: 0.4, relief: 0.6, intensity: 0.4, seed: 43), light(30, 0, 0.5)),
        .init("deco-gold", "Grand Salon", .gold, "Raised gold fans on ink-black lacquer.",
              .init(.satin, 0x0C0D10, 0x15171C, metallic: 0, roughness: 0.32, relief: 0.1, clearcoat: 1, seed: 44), light(30, 0.05, 0.55),
              [motif(.deco, 0xEBBB57, .foil(.embossed, depth: 0.6), density: 0.42)]),
        .init("hammered-gold", "Agamemnon", .gold, "Beaten gold leaf.",
              .init(.hammered, 0xE9AE3E, 0xA86B16, roughness: 0.24, relief: 0.75, scale: 0.42, intensity: 0.5, seed: 45), light(30, 0, 0.52)),
        .init("white-gold-ray", "White Gold", .gold, "Engraved rays from a single corner.",
              .init(.brushed, 0xD9D3C6, 0xF2EDE2, roughness: 0.28, relief: 0.3, intensity: 0.4, seed: 46), light(28, 0, 0.48),
              [motif(.rays, 0xFFFFFF, .blind(.engraved, depth: 0.45, bevel: 0.05), density: 0.6, x: -0.79, y: 0.5, scale: 2)]),
        .init("copper", "Copper Forge", .gold, "Raw copper, hammered and waxed.",
              .init(.hammered, 0xD07A4C, 0x7C3A1E, roughness: 0.28, relief: 0.7, scale: 0.62, intensity: 0.6, clearcoat: 0.2, seed: 47), light(30, 0, 0.52)),
    ]

    static let carbon: [CatalogDesign] = [
        .init("forged-carbon", "Forged Carbon", .carbon, "Chopped tow, compression moulded, clear coated.",
              .init(.forgedCarbon, 0x08090A, 0x63676D, 0x9BA1A8, metallic: 0.85, roughness: 0.36, relief: 0.5, scale: 0.45, intensity: 0.7, clearcoat: 1, seed: 51), light(30, 0.05, 0.6)),
        .init("twill-carbon", "2×2 Twill", .carbon, "Motorsport weave under wet lacquer.",
              .init(.twillCarbon, 0x060607, 0x55585D, metallic: 0.85, roughness: 0.36, relief: 0.5, scale: 0.5, intensity: 0.7, clearcoat: 1, seed: 52), light(30, 0.05, 0.6)),
        .init("forged-gold", "Forged Gold", .carbon, "Gold flake pressed into forged carbon.",
              .init(.forgedCarbon, 0x0A0806, 0x8A6320, 0xF7CB66, metallic: 0.95, roughness: 0.34, relief: 0.5, scale: 0.5, intensity: 0.9, clearcoat: 1, seed: 53), light(30, 0.05, 0.6)),
        .init("carbon-crimson", "Crimson Weave", .carbon, "Red aramid woven through carbon.",
              .init(.twillCarbon, 0x0A0304, 0xB01226, metallic: 0.8, roughness: 0.36, relief: 0.5, scale: 0.58, intensity: 0.75, clearcoat: 1, seed: 54), light(30, 0.05, 0.6)),
        .init("carbon-frame", "Monocoque", .carbon, "Fine weave with a machined titanium bezel.",
              .init(.twillCarbon, 0x070708, 0x44474C, metallic: 0.85, roughness: 0.4, relief: 0.45, scale: 0.3, intensity: 0.7, clearcoat: 0.7, seed: 55), light(26, 0, 0.6),
              [motif(.frame, 0xD5D7DB, .foil(.embossed, depth: 0.8), weight: 0.75)]),
        .init("forged-ice", "Forged Ice", .carbon, "Pale glass fibre in clear resin.",
              .init(.forgedCarbon, 0x7E8B96, 0xE6EDF2, 0xFFFFFF, metallic: 0.7, roughness: 0.34, relief: 0.5, scale: 0.5, intensity: 0.6, clearcoat: 1, seed: 56), light(30, 0.05, 0.48)),
    ]

    static let stone: [CatalogDesign] = [
        .init("nero-marble", "Nero Oro", .stone, "Black marble, the veins filled with gold.",
              .init(.marble, 0x09090B, 0x1C1D21, 0xEDB64B, metallic: 0, roughness: 0.3, relief: 0.6, intensity: 0.75, clearcoat: 0.9, seed: 61), light(30, 0.05, 0.55)),
        .init("calacatta", "Calacatta", .stone, "White marble with warm grey veining.",
              .init(.marble, 0xD5D2CC, 0xF3F1EC, 0x8D8377, metallic: 0, roughness: 0.32, relief: 0.2, intensity: 0.6, clearcoat: 0.7, seed: 62), light(30, 0.05, 0.42, ambient: 0.42)),
        .init("verde-marble", "Verde Alpi", .stone, "Deep green stone, pale gold veins.",
              .init(.marble, 0x04211A, 0x0E4A38, 0xE3C98A, metallic: 0, roughness: 0.3, relief: 0.4, intensity: 0.65, clearcoat: 0.9, seed: 66), light(30, 0.05, 0.55)),
        .init("lapis", "Lapis", .stone, "Ultramarine flecked with pyrite.",
              .init(.marble, 0x061450, 0x1C3FA8, 0xF0C468, metallic: 0.1, roughness: 0.3, relief: 0.5, scale: 0.36, intensity: 0.5, clearcoat: 0.9, seed: 71), light(30, 0.05, 0.55)),
        .init("rosso", "Rosso Levanto", .stone, "Oxblood marble with white silver veins.",
              .init(.marble, 0x2A060B, 0x5E121C, 0xE6DCD8, metallic: 0, roughness: 0.3, relief: 0.4, intensity: 0.6, clearcoat: 0.9, seed: 65), light(30, 0.05, 0.55)),
        .init("slate", "Slate", .stone, "Riven stone with contour lines cut in copper.",
              .init(.contour, 0x24272B, 0x74492F, 0xD98A55, metallic: 0.1, roughness: 0.6, relief: 0.6, scale: 0.55, intensity: 0.7, seed: 67), light(34, 0.05, 0.6)),
    ]

    static let glass: [CatalogDesign] = [
        .init("clear-glass", "Clear Glass", .light, "A lit slab of optical glass.",
              .init(.glass, 0x9FB4C6, 0xE3EEF6, 0xFFFFFF, metallic: 0.1, roughness: 0.12, relief: 0.8, intensity: 0.6, clearcoat: 1, iridescence: 0.12, seed: 81), light(28, 0, 0.42, ambient: 0.4)),
        .init("smoked-glass", "Smoked Glass", .light, "Dark glass, bright edge.",
              .init(.glass, 0x101216, 0x2B3038, 0xAEBBCB, metallic: 0.1, roughness: 0.1, relief: 0.8, intensity: 0.6, clearcoat: 1, iridescence: 0.1, seed: 82), light(28, 0, 0.55)),
        .init("holo-titanium", "Holographic Titanium", .light, "Diffraction-ruled titanium.",
              .init(.holographic, 0xC9CCD4, 0xFFFFFF, roughness: 0.24, relief: 0.5, scale: 0.6, intensity: 0.35, iridescence: 0.72, seed: 83), light(28, 0, 0.5)),
        .init("holo-noir", "Black Opal", .light, "Fire inside a black stone.",
              .init(.holographic, 0x2D2F38, 0x5A5E6E, roughness: 0.2, relief: 0.4, scale: 0.4, intensity: 1, clearcoat: 1, iridescence: 1, seed: 84), light(30, 0, 0.65)),
        .init("aurora", "Aurora", .light, "Green and violet light in frosted glass.",
              .init(.glass, 0x0A2B4A, 0x1FA57E, 0x7C4DFF, metallic: 0.1, roughness: 0.28, relief: 0.6, scale: 0.45, intensity: 0.9, clearcoat: 0.7, seed: 86), light(28, 0, 0.45)),
        .init("mother-of-pearl", "Mother of Pearl", .light, "Nacre in broad, quiet bands.",
              .init(.holographic, 0xE9E4E1, 0xFFFFFF, metallic: 0.6, roughness: 0.3, relief: 0.15, scale: 0.85, intensity: 0.1, clearcoat: 0.8, iridescence: 0.32, seed: 87), light(28, 0, 0.42, ambient: 0.42)),
        .init("oil-slick", "Oil on Water", .light, "Interference colour on liquid black.",
              .init(.polished, 0x4A4C55, 0x8A8E9C, roughness: 0.08, relief: 0.9, scale: 0.55, intensity: 0.5, iridescence: 0.9, seed: 88), light(28, 0, 0.62)),
    ]

    static let motorsport: [CatalogDesign] = [
        .init("pit-lane", "Pit Lane", .motorsport, "Silver bodywork, twin red stripes, tachometer at the ready.",
              .init(.satin, 0xB9BDC3, 0xD9DCE0, metallic: 0.9, roughness: 0.28, relief: 0.1, clearcoat: 1, seed: 91), light(22, 0, 0.48),
              [motif(.stripes, 0xC4161C, LayerFinish(metallic: 0.1, roughness: 0.3), weight: 0.55, density: 0.3, x: -0.42),
               motif(.gauge, 0x202226, LayerFinish(relief: .engraved, depth: 0.4, metallic: 0.4, roughness: 0.3), density: 0.5, x: 0.36, scale: 0.92)]),
        .init("endurance-blue", "Endurance", .motorsport, "Pale blue with an orange spine, for the twenty-fourth hour.",
              .init(.satin, 0x86BBD8, 0x9ECBE3, metallic: 0.05, roughness: 0.3, relief: 0, clearcoat: 1, seed: 92), light(26, 0, 0.42),
              [motif(.stripes, 0xF26B21, LayerFinish(metallic: 0, roughness: 0.3), weight: 0.72, density: 0.2, rotation: 90)]),
        .init("racing-green", "Racing Green", .motorsport, "Heritage green, cream roundel, brass gauge.",
              .init(.satin, 0x0B2E20, 0x124632, metallic: 0.35, roughness: 0.26, relief: 0, clearcoat: 1, seed: 93), light(26, 0.05, 0.55),
              [motif(.stripes, 0xEDE3C8, LayerFinish(metallic: 0, roughness: 0.35), weight: 0.3, density: 0.05, x: -0.45),
               motif(.gauge, 0xD8AE5E, .foil(.embossed), density: 0.4, x: 0.34, scale: 0.94)]),
        .init("dodici-carbon", "Dodici Carbon", .motorsport, "Forged carbon with an acid-green slash.",
              .init(.forgedCarbon, 0x08090A, 0x585C61, 0x8C9298, metallic: 0.85, roughness: 0.36, relief: 0.5, scale: 0.4, intensity: 0.7, clearcoat: 1, seed: 94), light(30, 0.05, 0.6),
              [motif(.stripes, 0xA6E22E, LayerFinish(metallic: 0.2, roughness: 0.3), weight: 0.42, density: 0.4, x: 0.40, scale: 1, rotation: 24)]),
        .init("arancio", "Arancio", .motorsport, "Pearl orange, knife-edge chevrons.",
              .init(.satin, 0xE2560A, 0xF9861F, metallic: 0.55, roughness: 0.26, relief: 0.2, clearcoat: 1, seed: 95), light(26, 0, 0.5),
              [motif(.chevrons, 0x120A05, LayerFinish(relief: .engraved, depth: 0.4, bevel: 0.05, metallic: 0.5, roughness: 0.3), weight: 0.55, density: 0.3)]),
        .init("silver-arrow", "Silver Bullet", .motorsport, "Bare aluminium, hand-finished.",
              .init(.brushed, 0xA8ABB0, 0xD2D5DA, roughness: 0.3, relief: 0.55, intensity: 0.5, seed: 96), light(20, 0, 0.5),
              [motif(.stripes, 0x1B1C1F, LayerFinish(metallic: 0.2, roughness: 0.4), weight: 0.25, density: 0.6, y: 0.18, rotation: 90)]),
    ]

    static let engraved: [CatalogDesign] = [
        .init("engine-turned", "Engine Turned", .engraved, "Rose-engine guilloché on silver.",
              .init(.guilloche, 0xD3D5D9, 0x4C4F55, roughness: 0.24, relief: 0.8, scale: 0.5, intensity: 0.55, seed: 101), light(26, 0, 0.48)),
        .init("guilloche-gold", "Maison d'Or", .engraved, "Guilloché on yellow gold.",
              .init(.guilloche, 0xE9B64C, 0x6B430D, roughness: 0.22, relief: 0.8, scale: 0.6, intensity: 0.55, seed: 102), light(26, 0, 0.52)),
        .init("rosette-navy", "Chronometer", .engraved, "Silver rosette on a blued dial.",
              .init(.sunburst, 0x081733, 0x23509E, metallic: 0.95, roughness: 0.26, relief: 0.3, angle: 20, intensity: 0.7, seed: 103), light(24, 0, 0.6),
              [motif(.rosette, 0xDDE2EA, density: 0.6, scale: 1.02)]),
        .init("laurel-bronze", "Laureate", .engraved, "Deep-struck laurel in patinated bronze.",
              .init(.sandblasted, 0x5E4226, 0x8A6438, roughness: 0.42, relief: 0.6, intensity: 0.6, seed: 104), light(30, 0, 0.55),
              [motif(.laurel, 0xD9A860, .foil(.embossed, depth: 1), scale: 0.95), motif(.frame, 0xD9A860)]),
        .init("wave-engraving", "Tidewater", .engraved, "Fine wave engraving across blue steel.",
              .init(.brushed, 0x3B5F78, 0x6C94AE, roughness: 0.3, relief: 0.2, intensity: 0.3, seed: 105), light(30, 0, 0.55),
              [motif(.waves, 0x0D1E2B, LayerFinish(relief: .engraved, depth: 0.5, bevel: 0.05, metallic: 1, roughness: 0.3), density: 0.55)]),
        .init("cartographer", "Cartographer", .engraved, "Contour lines cut into black steel, indexed in gold.",
              .init(.contour, 0x17181B, 0x7D828A, 0xEDBE60, metallic: 0.8, roughness: 0.42, relief: 0.6, scale: 0.5, intensity: 0.8, seed: 106), light(30, 0, 0.6)),
        .init("star-chart", "Star Chart", .engraved, "A made-up sky in silver on midnight.",
              .init(.satin, 0x070B1C, 0x111A3A, metallic: 0.4, roughness: 0.34, relief: 0.1, intensity: 0.8, clearcoat: 0.9, seed: 107), light(30, 0.05, 0.55),
              [motif(.constellation, 0xE6EBF5, density: 0.4, seed: 5)]),
    ]

    static let ceramic: [CatalogDesign] = [
        .init("white-ceramic", "White Ceramic", .ceramic, "Fired zirconia. Nothing else.",
              .init(.satin, 0xEDEDEB, 0xFAFAF8, metallic: 0, roughness: 0.28, relief: 0, intensity: 0.5, clearcoat: 0.8, seed: 111), light(28, 0.05, 0.36, ambient: 0.45)),
        .init("porcelain-rings", "Kiln", .ceramic, "Ripples pressed into white porcelain.",
              .init(.satin, 0xE9E7E2, 0xF6F4EF, metallic: 0, roughness: 0.34, relief: 0, clearcoat: 0.7, seed: 112), light(34, 0, 0.42, ambient: 0.4),
              [motif(.rings, 0xFFFFFF, .blind(.embossed, depth: 1, bevel: 0.35), weight: 1, density: 0.12, x: 0.42, y: 0.16, scale: 1.7)]),
        .init("urushi", "Urushi", .ceramic, "Vermilion lacquer with a gold crest ring.",
              .init(.satin, 0x8E0F12, 0xB5191A, metallic: 0, roughness: 0.2, relief: 0, clearcoat: 1, seed: 113), light(28, 0.05, 0.5),
              [motif(.rosette, 0xEDB94F, density: 0.15, x: 0.40, scale: 0.72)]),
        .init("sage", "Celadon", .ceramic, "Combed celadon glaze.",
              .init(.satin, 0x86AA98, 0xB4CFBF, metallic: 0, roughness: 0.26, relief: 0, intensity: 0.9, clearcoat: 1, seed: 114), light(28, 0.05, 0.42),
              [motif(.waves, 0xFFFFFF, .blind(.engraved, depth: 0.5, bevel: 0.25), weight: 0.8, density: 0.1)]),
        .init("bordeaux", "Bordeaux", .ceramic, "Wine-dark lacquer, gold pinstripe frame.",
              .init(.satin, 0x2C0711, 0x4B0D1D, metallic: 0.2, roughness: 0.24, relief: 0, clearcoat: 1, seed: 115), light(28, 0.05, 0.55),
              [motif(.frame, 0xE4B45A, weight: 0.4)]),
        .init("split-tone", "Halfmoon", .ceramic, "White ceramic meets black on one clean diagonal.",
              .init(.satin, 0xE9E8E5, 0xF5F4F1, metallic: 0, roughness: 0.3, relief: 0, clearcoat: 0.8, seed: 116), light(28, 0.05, 0.4, ambient: 0.45),
              [motif(.diagonal, 0x111114, LayerFinish(metallic: 0, roughness: 0.32))]),
    ]

    static let future: [CatalogDesign] = [
        .init("neon-district", "Neon District", .future, "Grid horizon, magenta sun.",
              .init(.neonGrid, 0x07040F, 0xFF2E97, 0x22D3FF, metallic: 0.2, roughness: 0.3, relief: 0, intensity: 0.55, clearcoat: 0.8, seed: 121), light(28, 0, 0.35)),
        .init("mainframe", "Mainframe", .future, "Gold traces on deep green substrate.",
              .init(.satin, 0x03201A, 0x07362B, metallic: 0.1, roughness: 0.34, relief: 0, clearcoat: 0.8, seed: 122), light(30, 0.05, 0.55),
              [motif(.circuit, 0xE8BE62, .foil(.embossed, depth: 0.4), density: 0.5, seed: 3)]),
        .init("violet-facet", "Amethyst", .future, "Cut facets in violet metal.",
              .init(.facets, 0x2A0F57, 0x8E5BE8, 0xC9B2FF, metallic: 0.95, roughness: 0.2, relief: 0.55, scale: 0.5, intensity: 0.6, clearcoat: 0.5, seed: 123), light(28, 0, 0.58)),
        .init("graphite-facet", "Low Observable", .future, "Radar-shedding planes in graphite.",
              .init(.facets, 0x1C1D20, 0x4A4C52, 0x6A6D74, metallic: 0.9, roughness: 0.38, relief: 0.6, scale: 0.66, intensity: 0.45, seed: 124), light(28, 0, 0.62)),
        .init("galaxy-resin", "Deep Field", .future, "Stars suspended in resin.",
              .init(.nebula, 0x05061A, 0x3A1B66, 0x1B6FB0, metallic: 0.1, roughness: 0.2, relief: 0.2, intensity: 0.9, clearcoat: 1, seed: 125), light(28, 0.05, 0.4)),
        .init("ion-mesh", "Ion Mesh", .future, "Perforated titanium over cold blue light.",
              .init(.microMesh, 0x9AA0A8, 0x0A3BFF, metallic: 1, roughness: 0.32, relief: 0.6, scale: 0.62, intensity: 0.5, seed: 126), light(28, 0, 0.52)),
        .init("hex-ember", "Ember", .future, "Copper hexagons dissolving into black.",
              .init(.sandblasted, 0x101012, 0x1B1B1E, metallic: 0.6, roughness: 0.5, relief: 0.5, seed: 127), light(30, 0, 0.6),
              [motif(.hexField, 0xE07A3E, .foil(.embossed, depth: 0.5), density: 0.55, seed: 9)]),
    ]
}
