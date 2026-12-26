import AppKit
import CardForgeCore
import Observation
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case myCards, gallery, create, studio, favorites, device, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .myCards: "My Cards"
        case .gallery: "Design Gallery"
        case .create: "Create Your Own"
        case .studio: "3D Studio"
        case .favorites: "Favorites"
        case .device: "Connected Device"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .myCards: "creditcard"
        case .gallery: "square.grid.2x2"
        case .create: "paintbrush.pointed"
        case .studio: "rotate.3d"
        case .favorites: "heart"
        case .device: "iphone"
        case .settings: "gearshape"
        }
    }
}

/// A library design or one of the user's cards.
struct CardItem: Identifiable, Hashable, Sendable {
    enum Source: Hashable, Sendable { case library(String), project(UUID) }

    var source: Source
    var name: String
    var detail: String
    var design: CardDesign
    var assets: URL?

    var id: String {
        switch source {
        case .library(let id): "library:\(id)"
        case .project(let id): "project:\(id.uuidString)"
        }
    }

    init(_ d: CatalogDesign) {
        source = .library(d.id); name = d.name; detail = d.summary; design = d.design
    }

    init(_ p: CardProject, store: ProjectStore) {
        source = .project(p.id); name = p.name
        detail = "Edited \(p.modified.formatted(.relative(presentation: .named)))"
        design = p.design
        assets = store.folder(for: p.id).appendingPathComponent("Assets", isDirectory: true)
    }

    func key(width: Int) -> ArtworkKey { ArtworkKey(design: design, assets: assets, width: width) }
}

@MainActor @Observable
final class AppModel {
    var screen: Screen = .gallery
    private(set) var projects: [CardProject] = []
    private(set) var unreadable: [String] = []
    private(set) var favorites: Set<String>
    var editor: EditorModel?
    var studioItemID: String?
    var error: String?
    var exporting: CardItem?
    var makingPass: CardItem?

    let store: ProjectStore
    let device = DeviceService()
    private let defaults: UserDefaults
    let library = Catalog.designs.map(CardItem.init)

    init(root: URL? = nil, defaults: UserDefaults = .standard) throws {
        self.defaults = defaults
        let base = try root ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("CardForge/Cards", isDirectory: true)
        store = try ProjectStore(root: base)
        favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
        reload()
        // Lets scripts open a given screen and design: -screen studio -design forged-carbon
        if let s = defaults.string(forKey: "screen").flatMap(Screen.init) { screen = s }
        if let d = defaults.string(forKey: "design"), let item = library.first(where: { $0.id == "library:\(d)" }) {
            if screen == .create { edit(item) } else { studioItemID = item.id }
            switch defaults.string(forKey: "sheet") {
            case "pass": makingPass = item
            case "export": exporting = item
            default: break
            }
        }
    }

    var myCards: [CardItem] { projects.map { CardItem($0, store: store) } }
    var everything: [CardItem] { myCards + library }
    var favoriteItems: [CardItem] { everything.filter { favorites.contains($0.id) } }
    var studioItem: CardItem { everything.first { $0.id == studioItemID } ?? library[0] }

    func item(for project: CardProject) -> CardItem { CardItem(project, store: store) }

    func reload() {
        perform {
            let l = try store.list()
            projects = l.projects
            unreadable = l.unreadable
        }
    }

    func perform(_ work: () throws -> Void) {
        do { try work() } catch { self.error = error.localizedDescription }
    }

    // MARK: Favorites

    func isFavorite(_ item: CardItem) -> Bool { favorites.contains(item.id) }

    func toggleFavorite(_ item: CardItem) {
        if favorites.remove(item.id) == nil { favorites.insert(item.id) }
        defaults.set(favorites.sorted(), forKey: "favorites")
    }

    // MARK: Cards

    @discardableResult
    func addToMyCards(_ item: CardItem) -> CardProject? {
        var made: CardProject?
        perform {
            switch item.source {
            case .library(let id):
                let p = CardProject(name: item.name, design: item.design, origin: id)
                try store.save(p)
                made = p
            case .project(let id):
                guard let p = projects.first(where: { $0.id == id }) else { return }
                made = try store.duplicate(p, name: "\(p.name) copy")
            }
        }
        reload()
        return made
    }

    /// Opens a card for editing. Library designs are copied first, so the originals never change.
    func edit(_ item: CardItem) {
        let project: CardProject? = switch item.source {
        case .library: addToMyCards(item)
        case .project(let id): projects.first { $0.id == id }
        }
        if let project { open(project) }
    }

    func create(name: String, design: CardDesign) {
        perform {
            let p = CardProject(name: name, design: design)
            try store.save(p)
            reload()
            open(p)
        }
    }

    private func open(_ project: CardProject) {
        editor?.saveNow()
        let e = EditorModel(project: project, store: store)
        e.onSave = { [weak self] saved in
            guard let self, let i = projects.firstIndex(where: { $0.id == saved.id }) else { return }
            projects[i] = saved
        }
        e.onError = { [weak self] in self?.error = $0 }
        editor = e
        screen = .create
    }

    func closeEditor() {
        editor?.saveNow()
        editor = nil
        reload()
    }

    func delete(_ item: CardItem) {
        guard case .project(let id) = item.source else { return }
        if editor?.projectID == id { editor = nil }
        // The Trash keeps deletion recoverable.
        perform { try FileManager.default.trashItem(at: store.folder(for: id), resultingItemURL: nil) }
        if favorites.contains(item.id) { toggleFavorite(item) }
        reload()
    }

    func showInStudio(_ item: CardItem) {
        studioItemID = item.id
        screen = .studio
    }

    func presentError(_ e: any Error) { error = e.localizedDescription }
}
