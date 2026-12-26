import AppKit
import CardForgeCore
import Observation

@MainActor @Observable
final class EditorModel {
    private(set) var history: History<CardDesign>
    var name: String { didSet { if name != oldValue { scheduleSave() } } }
    var selection: UUID?
    private(set) var preview: CGImage?
    private(set) var hasUnsavedChanges = false

    let projectID: UUID
    let original: CardDesign
    let assets: URL
    @ObservationIgnored var onSave: (CardProject) -> Void = { _ in }
    @ObservationIgnored var onError: (String) -> Void = { _ in }

    @ObservationIgnored private var project: CardProject
    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private let live = LiveRenderer()
    @ObservationIgnored private var saver: Task<Void, Never>?
    @ObservationIgnored private var renderer: Task<Void, Never>?
    @ObservationIgnored private var needsRender = false

    init(project: CardProject, store: ProjectStore) {
        self.project = project
        self.store = store
        projectID = project.id
        name = project.name
        original = project.design
        history = History(project.design)
        assets = store.folder(for: project.id).appendingPathComponent("Assets", isDirectory: true)
        render()
    }

    var design: CardDesign { history.current }
    var selected: CardLayer? { design.layers.first { $0.id == selection } }

    // MARK: Editing

    /// Applies a change. Pass a key while dragging so the whole gesture undoes at once.
    func edit(_ key: String? = nil, _ change: (inout CardDesign) -> Void) {
        var d = design
        change(&d)
        guard d != design else { return }
        history.commit(d, coalescing: key)
        changed()
    }

    func editSelected(_ key: String? = nil, _ change: (inout CardLayer) -> Void) {
        guard let id = selection else { return }
        edit(key.map { "\(id)-\($0)" }) { d in
            guard let i = d.layers.firstIndex(where: { $0.id == id }), !d.layers[i].isLocked else { return }
            change(&d.layers[i])
        }
    }

    func seal() { history.seal() }

    func undo() { history.undo(); afterJump() }
    func redo() { history.redo(); afterJump() }

    private func afterJump() {
        if let s = selection, !design.layers.contains(where: { $0.id == s }) { selection = nil }
        changed()
    }

    private func changed() {
        hasUnsavedChanges = true
        render()
        scheduleSave()
    }

    // MARK: Layers

    func add(_ layer: CardLayer) {
        edit { $0.layers.append(layer) }
        selection = layer.id
    }

    func addText(monogram: Bool) {
        let gold = ColorValue(0xE8B54A), silver = ColorValue(0xE6E8EC)
        add(monogram
            ? CardLayer("Monogram", .text(TextSpec("CF", fontName: "Didot", size: 0.30, tracking: 0.04, isMonogram: true)), color: gold, finish: .foil(.embossed))
            : CardLayer("Text", .text(TextSpec("Your Name", fontName: "HelveticaNeue-Light", size: 0.075, tracking: 0.12)), color: silver,
                        finish: .foil(), transform: LayerTransform(x: 0, y: 0.32)))
    }

    func addMotif(_ kind: MotifKind) {
        add(CardLayer(kind.title, .motif(MotifSpec(kind)), color: ColorValue(0xD9DCE1), finish: .foil(.embossed)))
    }

    func addGradient() {
        add(CardLayer("Gradient", .gradient(GradientSpec(stops: [
            .init(ColorValue(0x3A6DFF), alpha: 0.85, at: 0), .init(ColorValue(0xB04CFF), alpha: 0.6, at: 0.55), .init(ColorValue(0xFF7A59), alpha: 0.2, at: 1),
        ], angle: 25)), finish: LayerFinish(metallic: 0.6, roughness: 0.3)))
    }

    func importImage(_ url: URL, at point: SIMD2<Float> = .zero) {
        do {
            let picture = try ImageImporter.load(url)
            let file = "\(UUID().uuidString).\(picture.fileExtension)"
            try store.addAsset(picture.data, named: file, to: projectID)
            // Large pictures start out covering the card; anything squarer starts as an emblem.
            let covers = picture.aspect > 1.2 && picture.fileExtension != "png"
            let scale = covers ? max(1, CardGeometry.aspect / picture.aspect) : 0.5
            add(CardLayer(url.deletingPathExtension().lastPathComponent, .image(ImageSpec(asset: file, aspect: picture.aspect)),
                          finish: LayerFinish(metallic: 0, roughness: 0.35), transform: LayerTransform(x: covers ? 0 : point.x, y: covers ? 0 : point.y, scale: scale)))
        } catch { onError(error.localizedDescription) }
    }

    func removeSelected() {
        guard let s = selected, !s.isLocked else { return }
        edit { $0.layers.removeAll { $0.id == s.id } }
        selection = nil
    }

    func duplicateSelected() {
        guard var c = selected, let i = design.layers.firstIndex(where: { $0.id == c.id }) else { return }
        c.id = UUID()
        c.name += " copy"
        c.transform.x += 0.04
        c.transform.y += 0.04
        edit { $0.layers.insert(c, at: i + 1) }
        selection = c.id
    }

    func nudge(_ dx: Float, _ dy: Float) {
        editSelected("nudge") { $0.transform.x += dx; $0.transform.y += dy }
    }

    /// `offsets` count from the top of the visible list, which shows the front layer first.
    func move(from offsets: IndexSet, to destination: Int) {
        edit { d in
            var shown = Array(d.layers.reversed())
            shown.move(fromOffsets: offsets, toOffset: destination)
            d.layers = shown.reversed()
        }
    }

    // MARK: Rendering

    /// Draws a quick pass at once and a full pass when editing pauses.
    private func render() {
        needsRender = true
        guard renderer == nil else { return }
        renderer = Task { [weak self] in
            while let self, needsRender {
                needsRender = false
                let d = design
                if let i = await live.render(d, assets: assets, width: 768) { preview = i }
                if needsRender { continue }
                try? await Task.sleep(for: .milliseconds(220))
                if needsRender { continue }
                if let i = await RenderService.shared.artwork(ArtworkKey(design: d, assets: assets, width: CardGeometry.standardWidth)), !needsRender { preview = i }
            }
            self?.renderer = nil
        }
    }

    // MARK: Saving

    private func scheduleSave() {
        hasUnsavedChanges = true
        saver?.cancel()
        saver = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        guard hasUnsavedChanges else { return }
        saver?.cancel()
        project.name = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled" : name
        project.design = design
        project.modified = Date()
        do {
            try store.save(project)
            hasUnsavedChanges = false
            onSave(project)
        } catch { onError(error.localizedDescription) }
    }
}
