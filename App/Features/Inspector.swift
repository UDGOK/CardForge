import AppKit
import CardForgeCore
import SwiftUI

struct InspectorPanel: View {
    var editor: EditorModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let layer = editor.selected { LayerInspector(editor: editor, layer: layer) } else { StockInspector(editor: editor) }
            }
            .padding(18)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity)
        .glassPanel()
    }
}

private struct InspectorGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.sectionTitle).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// A slider that undoes as one step per drag.
private struct Dial: View {
    var title: String
    var value: Float
    var range: ClosedRange<Float> = 0...1
    var format: (Float) -> String = { "\(Int(($0 * 100).rounded()))" }
    var seal: () -> Void
    var set: (Float) -> Void

    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value)).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            Slider(value: Binding { value } set: { set($0) }, in: range) { if !$0 { seal() } }
                .controlSize(.small).labelsHidden().accessibilityLabel(title).accessibilityValue(format(value))
        }
    }
}

private struct Swatch: View {
    var title: String
    var color: ColorValue
    var set: (ColorValue) -> Void

    var body: some View {
        ColorPicker(selection: Binding { color.cgColor } set: { c in if let n = NSColor(cgColor: c) { set(ColorValue(n)) } }, supportsOpacity: false) { Text(title).font(.callout) }
    }
}

private func degrees(_ v: Float) -> String { "\(Int(v.rounded()))°" }

private struct StockInspector: View {
    var editor: EditorModel

    private func dial(_ title: String, _ path: WritableKeyPath<MaterialSpec, Float>, _ range: ClosedRange<Float> = 0...1, format: ((Float) -> String)? = nil) -> some View {
        Dial(title: title, value: editor.design.material[keyPath: path], range: range, format: format ?? { "\(Int(($0 * 100).rounded()))" }, seal: editor.seal) { v in
            editor.edit("material-\(title)") { $0.material[keyPath: path] = v }
        }
    }

    private func light(_ title: String, _ path: WritableKeyPath<LightingSpec, Float>, _ range: ClosedRange<Float> = 0...1, format: ((Float) -> String)? = nil) -> some View {
        Dial(title: title, value: editor.design.lighting[keyPath: path], range: range, format: format ?? { "\(Int(($0 * 100).rounded()))" }, seal: editor.seal) { v in
            editor.edit("light-\(title)") { $0.lighting[keyPath: path] = v }
        }
    }

    private func swatch(_ title: String, _ path: WritableKeyPath<MaterialSpec, ColorValue>) -> some View {
        Swatch(title: title, color: editor.design.material[keyPath: path]) { c in editor.edit("material-\(title)") { $0.material[keyPath: path] = c } }
    }

    var body: some View {
        let m = editor.design.material
        InspectorGroup(title: "Stock") {
            Picker("Surface", selection: Binding { m.kind } set: { k in editor.edit { $0.material.kind = k } }) {
                ForEach(SurfaceKind.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Text("Metal").font(.callout)
                Spacer()
                ForEach(Self.metals, id: \.name) { p in
                    Button { editor.edit { $0.material.primary = p.a; $0.material.secondary = p.b; $0.material.metallic = 1 } } label: {
                        Circle().fill(LinearGradient(colors: [Color(cgColor: p.b.cgColor), Color(cgColor: p.a.cgColor)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain).help(p.name).accessibilityLabel(p.name)
                }
            }
            swatch("Base", \.primary)
            swatch("Highlight", \.secondary)
            if Self.usesAccent.contains(m.kind) { swatch("Accent", \.accent) }
        }
        InspectorGroup(title: "Finish") {
            dial("Metal", \.metallic)
            dial("Roughness", \.roughness)
            dial("Texture depth", \.relief)
            dial("Texture size", \.scale)
            dial("Pattern", \.intensity)
            dial("Direction", \.angle, 0...180, format: degrees)
            dial("Lacquer", \.clearcoat)
            dial("Iridescence", \.iridescence)
            Button("New Variation", systemImage: "dice") { editor.edit { $0.material.seed = .random(in: 1...99_999) } }.help("Same material, different piece")
        }
        InspectorGroup(title: "Light") {
            light("Reflection", \.reflection)
            light("Intensity", \.intensity)
            light("Position", \.position, -1...1)
            light("Angle", \.angle, -90...90, format: degrees)
            light("Warmth", \.warmth)
            light("Room", \.ambient)
        }
    }

    static let usesAccent: Set<SurfaceKind> = [.marble, .forgedCarbon, .contour, .facets, .nebula, .neonGrid, .glass, .heatTint]
    static let metals: [(name: String, a: ColorValue, b: ColorValue)] = [
        ("Titanium", .init(0x9A9896), .init(0xC9C7C3)), ("Platinum", .init(0xB4B5B8), .init(0xE4E5E8)), ("Gold", .init(0xE3A935), .init(0xFFDC86)),
        ("Rose gold", .init(0xD89A83), .init(0xF3C3AF)), ("Copper", .init(0xC9713F), .init(0xF0A77C)), ("Black", .init(0x1B1C1F), .init(0x3A3C42)),
    ]
}

private struct LayerInspector: View {
    var editor: EditorModel
    var layer: CardLayer

    private func dial(_ title: String, _ path: WritableKeyPath<CardLayer, Float>, _ range: ClosedRange<Float> = 0...1, format: ((Float) -> String)? = nil) -> some View {
        Dial(title: title, value: layer[keyPath: path], range: range, format: format ?? { "\(Int(($0 * 100).rounded()))" }, seal: editor.seal) { v in
            editor.editSelected(title) { $0[keyPath: path] = v }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            InspectorGroup(title: layer.name) {
                switch layer.content {
                case .text(let t): textControls(t)
                case .motif(let m): motifControls(m)
                case .gradient(let g): gradientControls(g)
                case .image: EmptyView()
                }
                if !layer.finish.blind, usesColor { Swatch(title: "Color", color: layer.color) { c in editor.editSelected("color") { $0.color = c } } }
                dial("Opacity", \.opacity)
                Picker("Blend", selection: Binding { layer.blend } set: { b in editor.editSelected { $0.blend = b } }) {
                    ForEach(BlendMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            InspectorGroup(title: "Relief") {
                Picker("Relief", selection: Binding { layer.finish.relief } set: { r in editor.editSelected { $0.finish.relief = r } }) {
                    ForEach(ReliefStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                if layer.finish.relief != .flat {
                    dial("Depth", \.finish.depth)
                    dial("Edge softness", \.finish.bevel)
                    Toggle("Keep the stock's color", isOn: Binding { layer.finish.blind } set: { b in editor.editSelected { $0.finish.blind = b } }).font(.callout)
                }
                if !layer.finish.blind {
                    dial("Metal", \.finish.metallic)
                    dial("Roughness", \.finish.roughness)
                }
            }
            InspectorGroup(title: "Placement") {
                dial("Size", \.transform.scale, 0.05...4, format: { "\(Int(($0 * 100).rounded()))%" })
                dial("Rotation", \.transform.rotation, -180...180, format: degrees)
                dial("Horizontal", \.transform.x, -0.9...0.9)
                dial("Vertical", \.transform.y, -0.6...0.6)
                HStack {
                    Button("Center") { editor.editSelected { $0.transform.x = 0; $0.transform.y = 0 } }
                    if case .image(let i) = layer.content {
                        Button("Fill Card") { editor.editSelected { $0.transform = LayerTransform(scale: max(1, CardGeometry.aspect / i.aspect)) } }
                    }
                }
            }
        }
        .disabled(layer.isLocked)
        if layer.isLocked { Text("This layer is locked.").font(.callout).foregroundStyle(.secondary) }
    }

    private var usesColor: Bool {
        switch layer.content {
        case .text, .motif: true
        case .image, .gradient: false
        }
    }

    // MARK: Content

    private func text(_ key: String? = nil, _ f: @escaping (inout TextSpec) -> Void) {
        editor.editSelected(key) { l in if case .text(var t) = l.content { f(&t); l.content = .text(t) } }
    }

    private static let families = NSFontManager.shared.availableFontFamilies

    @ViewBuilder private func textControls(_ t: TextSpec) -> some View {
        TextField("Text", text: Binding { t.string } set: { s in text("string") { $0.string = t.isMonogram ? String(s.prefix(4)) : s } }).textFieldStyle(.roundedBorder).onSubmit(editor.seal)
        if PaymentGuard.containsCardNumber(t.string) {
            Label("This looks like a card number. Leave real payment details off your artwork.", systemImage: "exclamationmark.shield").font(.caption)
        }
        let family = NSFont(name: t.fontName, size: 12)?.familyName ?? t.fontName
        Picker("Font", selection: Binding { family } set: { f in text { $0.fontName = NSFontManager.shared.font(withFamily: f, traits: [], weight: 5, size: 12)?.fontName ?? f } }) {
            ForEach(Self.families, id: \.self) { Text($0).tag($0) }
        }
        let faces = NSFontManager.shared.availableMembers(ofFontFamily: family) ?? []
        if faces.count > 1 {
            Picker("Style", selection: Binding { t.fontName } set: { n in text { $0.fontName = n } }) {
                ForEach(faces.compactMap { m in (m[0] as? String).map { ($0, m[1] as? String ?? $0) } }, id: \.0) { Text($0.1).tag($0.0) }
            }
        }
        Dial(title: "Type size", value: t.size, range: 0.02...0.8, seal: editor.seal) { v in text("size") { $0.size = v } }
        Dial(title: "Spacing", value: t.tracking, range: -0.1...0.8, seal: editor.seal) { v in text("tracking") { $0.tracking = v } }
    }

    private func motif(_ key: String? = nil, _ f: @escaping (inout MotifSpec) -> Void) {
        editor.editSelected(key) { l in if case .motif(var m) = l.content { f(&m); l.content = .motif(m) } }
    }

    @ViewBuilder private func motifControls(_ m: MotifSpec) -> some View {
        Picker("Motif", selection: Binding { m.kind } set: { k in motif { $0.kind = k } }) { ForEach(MotifKind.allCases, id: \.self) { Text($0.title).tag($0) } }
        Dial(title: "Line weight", value: m.weight, seal: editor.seal) { v in motif("weight") { $0.weight = v } }
        Dial(title: "Density", value: m.density, seal: editor.seal) { v in motif("density") { $0.density = v } }
        if [.circuit, .constellation, .hexField].contains(m.kind) {
            Button("New Variation", systemImage: "dice") { motif { $0.seed = .random(in: 1...99_999) } }
        }
    }

    private func gradient(_ key: String? = nil, _ f: @escaping (inout GradientSpec) -> Void) {
        editor.editSelected(key) { l in if case .gradient(var g) = l.content { f(&g); l.content = .gradient(g) } }
    }

    @ViewBuilder private func gradientControls(_ g: GradientSpec) -> some View {
        Picker("Shape", selection: Binding { g.isRadial } set: { r in gradient { $0.isRadial = r } }) {
            Text("Linear").tag(false)
            Text("Radial").tag(true)
        }.pickerStyle(.segmented)
        if !g.isRadial { Dial(title: "Angle", value: g.angle, range: -180...180, format: degrees, seal: editor.seal) { v in gradient("angle") { $0.angle = v } } }
        ForEach(g.stops.indices, id: \.self) { i in
            HStack(spacing: 8) {
                ColorPicker("Stop \(i + 1)", selection: Binding { g.stops[i].color.cgColor } set: { c in
                    if let n = NSColor(cgColor: c) { gradient("stop\(i)") { $0.stops[i].color = ColorValue(n) } }
                }, supportsOpacity: false).labelsHidden()
                Slider(value: Binding { g.stops[i].location } set: { v in gradient("place\(i)") { $0.stops[i].location = v } }, in: 0...1) { if !$0 { editor.seal() } }
                    .accessibilityLabel("Stop \(i + 1) position")
                Slider(value: Binding { g.stops[i].alpha } set: { v in gradient("alpha\(i)") { $0.stops[i].alpha = v } }, in: 0...1) { if !$0 { editor.seal() } }
                    .accessibilityLabel("Stop \(i + 1) opacity")
                Button { gradient { $0.stops.remove(at: i) } } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).disabled(g.stops.count <= 2).accessibilityLabel("Remove stop \(i + 1)")
            }.controlSize(.small)
        }
        HStack {
            Text("Position, then opacity").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Add Color") { gradient { $0.stops.append(.init($0.stops.last?.color ?? ColorValue(0xFFFFFF), at: 1)) } }.disabled(g.stops.count >= 8).controlSize(.small)
        }
    }
}
