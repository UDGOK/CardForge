import CardForgeCore
import SwiftUI
import UniformTypeIdentifiers

/// Choosing the stock a new card is made from.
struct CreateView: View {
    @Environment(AppModel.self) private var app
    @State private var isImporting = false
    @State private var available: CGFloat = 0

    /// A representative finish for each kind of surface.
    static let stocks: [CardItem] = SurfaceKind.allCases.compactMap { kind in
        Catalog.designs.first { $0.design.material.kind == kind }.map { d in
            var item = CardItem(d)
            item.name = kind.title
            item.design.layers = []
            return item
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                ScreenTitle(title: "Choose your stock", subtitle: "Pick a surface to start from. You can change everything later.") {
                    Button("Start from a Picture…", systemImage: "photo") { isImporting = true }.glassButton().controlSize(.large)
                }
                let (columns, width) = CardGrid.fit(available, minimum: 176)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: CardGrid.gap), count: columns), alignment: .leading, spacing: 28) {
                    ForEach(Self.stocks) { s in
                        Button { app.create(name: "\(s.name) Card", design: s.design) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                TiltingCard(item: s, width: width)
                                Text(s.name).font(.callout.weight(.medium))
                            }.contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            }
            .padding(36)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: ImageImporter.types) { result in
            if case .success(let url) = result { start(url) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            start(url)
            return true
        }
    }

    private func start(_ url: URL) {
        app.create(name: url.deletingPathExtension().lastPathComponent, design: CardDesign(material: MaterialSpec(.satin, 0x1A1B1E, metallic: 0, roughness: 0.35, relief: 0, clearcoat: 0.6)))
        app.editor?.importImage(url)
    }
}

struct EditorView: View {
    @Bindable var editor: EditorModel
    @Environment(AppModel.self) private var app
    @State private var isImporting = false
    @State private var is3D = false
    @State private var showsOriginal = false
    @State private var originalImage: CGImage?

    private var item: CardItem {
        var i = CardItem(CardProject(name: editor.name, design: editor.design, id: editor.projectID), store: app.store)
        i.name = editor.name
        return i
    }

    var body: some View {
        HStack(spacing: 0) {
            LayerPanel(editor: editor) { isImporting = true }
                .frame(width: 212).padding([.leading, .vertical], 16)
            VStack(spacing: 14) {
                if is3D {
                    CardStageView(items: [item], label: "3D preview of \(editor.name)")
                } else {
                    CanvasView(editor: editor, override: showsOriginal ? originalImage : nil).padding(28)
                }
                footer
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            InspectorPanel(editor: editor)
                .frame(width: 276).padding([.trailing, .vertical], 16)
        }
        .toolbar { toolbar }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: ImageImporter.types, allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { urls.forEach { editor.importImage($0) } }
        }
        .task {
            originalImage = await RenderService.shared.artwork(ArtworkKey(design: editor.original, assets: editor.assets, width: CardGeometry.standardWidth))
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Picker("Preview", selection: $is3D.animation(.easeInOut(duration: 0.2))) {
                Text("Flat").tag(false)
                Text("3D").tag(true)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 130)
            Toggle("Before", isOn: $showsOriginal).toggleStyle(.button).fixedSize().disabled(is3D || originalImage == nil).help("Show the card as it was when you opened it")
            Text(editor.hasUnsavedChanges ? "Saving…" : "Saved on this Mac").font(.caption).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
        }
        .padding(.bottom, 18)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button("Back", systemImage: "chevron.left") { app.closeEditor(); app.screen = .myCards }.help("Back to My Cards")
        }
        ToolbarItemGroup {
            Button("Undo", systemImage: "arrow.uturn.backward") { editor.undo() }.disabled(!editor.history.canUndo).help("Undo")
            Button("Redo", systemImage: "arrow.uturn.forward") { editor.redo() }.disabled(!editor.history.canRedo).help("Redo")
        }
        ToolbarItemGroup {
            Button("Wallet Pass", systemImage: "wallet.pass") { editor.saveNow(); app.makingPass = item }.help("Make a Wallet pass")
            Button("Export", systemImage: "square.and.arrow.up") { editor.saveNow(); app.exporting = item }.help("Export artwork")
        }
    }
}

/// The card, with direct manipulation of the selected layer.
struct CanvasView: View {
    var editor: EditorModel
    var override: CGImage?
    @State private var start: LayerTransform?
    @State private var isTargeted = false

    var body: some View {
        GeometryReader { g in
            let w = min(g.size.width, g.size.height * CGFloat(CardGeometry.aspect)), h = w / CGFloat(CardGeometry.aspect)
            ZStack {
                if let image = override ?? editor.preview {
                    Image(decorative: image, scale: 2).resizable()
                } else { Color(light: 0xD6D8DC, dark: 0x1D1E21) }
            }
            .frame(width: w, height: h)
            .cardShape(width: w)
            .shadow(color: .black.opacity(0.5), radius: 34, y: 20)
            .overlay { if override == nil, let l = editor.selected { SelectionOutline(layer: l, height: h) } }
            .overlay { if isTargeted { RoundedRectangle(cornerRadius: w * 0.037, style: .continuous).strokeBorder(Color.silver, lineWidth: 3) } }
            .contentShape(.rect)
            .gesture(drag(h).simultaneously(with: pinch.simultaneously(with: turn)))
            .onTapGesture { editor.selection = nil }
            .dropDestination(for: URL.self) { urls, p in
                let at = SIMD2(Float((p.x - w / 2) / h), Float(p.y / h - 0.5))
                urls.forEach { editor.importImage($0, at: at) }
                return !urls.isEmpty
            } isTargeted: { isTargeted = $0 }
            .focusable()
            .focusEffectDisabled()
            .onMoveCommand { d in
                let s: Float = 0.005
                switch d {
                case .left: editor.nudge(-s, 0)
                case .right: editor.nudge(s, 0)
                case .up: editor.nudge(0, -s)
                case .down: editor.nudge(0, s)
                @unknown default: break
                }
            }
            .onDeleteCommand { editor.removeSelected() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(editor.name), card canvas")
            .accessibilityValue(editor.selected.map { "\($0.name) selected" } ?? "Nothing selected")
        }
    }

    private func change(_ key: String, _ f: (inout LayerTransform, LayerTransform) -> Void) {
        guard let s = start ?? editor.selected?.transform else { return }
        start = s
        editor.editSelected(key) { f(&$0.transform, s) }
    }

    private func end() { start = nil; editor.seal() }

    private func drag(_ h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2).onChanged { v in
            change("canvas") { t, s in
                t.x = s.x + Float(v.translation.width / h)
                t.y = s.y + Float(v.translation.height / h)
                // Snap to the centre lines.
                if abs(t.x) < 0.012 { t.x = 0 }
                if abs(t.y) < 0.012 { t.y = 0 }
            }
        }.onEnded { _ in end() }
    }

    private var pinch: some Gesture {
        MagnifyGesture().onChanged { v in change("canvas") { t, s in t.scale = min(max(s.scale * Float(v.magnification), 0.05), 6) } }.onEnded { _ in end() }
    }

    private var turn: some Gesture {
        RotateGesture().onChanged { v in change("canvas") { t, s in t.rotation = s.rotation + Float(v.rotation.degrees) } }.onEnded { _ in end() }
    }
}

private struct SelectionOutline: View {
    var layer: CardLayer
    var height: CGFloat

    /// Unscaled size in card heights.
    private var size: CGSize {
        switch layer.content {
        case .image(let i): return CGSize(width: CGFloat(i.aspect), height: 1)
        case .text(let t):
            let b = CTLineGetBoundsWithOptions(PlatformRasterizer.line(t, size: 200), .useGlyphPathBounds)
            guard !b.isNull else { return CGSize(width: 0.1, height: 0.1) }
            let k = CGFloat(t.size) / 200
            return CGSize(width: b.width * k + 0.03, height: b.height * k + 0.03)
        case .motif(let m):
            switch m.kind {
            case .rosette, .gauge: return CGSize(width: 0.84, height: 0.84)
            case .laurel: return CGSize(width: 0.76, height: 0.76)
            case .monogramRing: return CGSize(width: 0.60, height: 0.60)
            default: return CGSize(width: CGFloat(CardGeometry.aspect), height: 1)
            }
        case .gradient: return CGSize(width: CGFloat(CardGeometry.aspect), height: 1)
        }
    }

    var body: some View {
        let t = layer.transform, s = CGFloat(t.scale)
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: layer.isLocked ? [4, 4] : []))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.7), radius: 1)
            .frame(width: size.width * s * height, height: size.height * s * height)
            .rotationEffect(.degrees(Double(t.rotation)))
            .offset(x: CGFloat(t.x) * height, y: CGFloat(t.y) * height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct LayerPanel: View {
    @Bindable var editor: EditorModel
    var importImage: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Layers").font(.sectionTitle)
                Spacer()
                Menu { addMenu } label: { Image(systemName: "plus") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Add layer").help("Add a layer")
            }
            .padding(16)
            List(selection: $editor.selection) {
                ForEach(editor.design.layers.reversed()) { row($0).tag($0.id) }
                    .onMove { editor.move(from: $0, to: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .overlay {
                if editor.design.layers.isEmpty {
                    VStack(spacing: 12) {
                        Text("Bare \(editor.design.material.kind.title.lowercased()).\nAdd a mark, your initials or a picture.")
                            .multilineTextAlignment(.center).font(.callout).foregroundStyle(.secondary)
                        Menu("Add Layer") { addMenu }.fixedSize()
                    }.padding()
                }
            }
            Button { editor.selection = nil } label: {
                HStack {
                    Image(systemName: "rectangle.inset.filled")
                    Text(editor.design.material.kind.title)
                    Spacer()
                    Text("Stock").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(editor.selection == nil ? Color.silver.opacity(0.18) : .clear, in: .rect(cornerRadius: 9))
                .contentShape(.rect)
            }
            .buttonStyle(.plain).padding(10)
        }
        .frame(maxHeight: .infinity)
        .glassPanel()
    }

    @ViewBuilder private var addMenu: some View {
        Button("Picture…", systemImage: "photo", action: importImage)
        Button("Text", systemImage: "textformat") { editor.addText(monogram: false) }
        Button("Monogram", systemImage: "signature") { editor.addText(monogram: true) }
        Button("Gradient", systemImage: "circle.lefthalf.filled") { editor.addGradient() }
        Menu("Motif", systemImage: "seal") {
            ForEach(MotifKind.allCases, id: \.self) { k in Button(k.title) { editor.addMotif(k) } }
        }
    }

    private func row(_ l: CardLayer) -> some View {
        HStack(spacing: 8) {
            Image(systemName: l.content.symbolName).frame(width: 18)
            Text(l.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            toggle(l, \.isLocked, on: "lock.fill", off: "lock.open", label: l.isLocked ? "Unlock \(l.name)" : "Lock \(l.name)", quiet: !l.isLocked)
            toggle(l, \.isVisible, on: "eye", off: "eye.slash", label: l.isVisible ? "Hide \(l.name)" : "Show \(l.name)", quiet: l.isVisible)
        }
        .opacity(l.isVisible ? 1 : 0.5)
        .contextMenu {
            Button("Duplicate") { editor.selection = l.id; editor.duplicateSelected() }
            Button("Delete", role: .destructive) { editor.selection = l.id; editor.removeSelected() }.disabled(l.isLocked)
        }
    }

    private func toggle(_ l: CardLayer, _ path: WritableKeyPath<CardLayer, Bool>, on: String, off: String, label: String, quiet: Bool) -> some View {
        Button {
            editor.edit { d in if let i = d.layers.firstIndex(where: { $0.id == l.id }) { d.layers[i][keyPath: path].toggle() } }
        } label: {
            Image(systemName: l[keyPath: path] ? on : off).font(.caption).frame(width: 16)
        }
        .buttonStyle(.plain).foregroundStyle(quiet ? .tertiary : .primary).accessibilityLabel(label).help(label)
    }
}
