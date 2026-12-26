import CardForgeCore
import SwiftUI

struct GalleryView: View {
    @Environment(AppModel.self) private var app
    @State private var collection: CardCollection?
    @State private var search = ""
    @State private var opened: CardItem?

    private var items: [CardItem] {
        zip(Catalog.designs, app.library).filter { d, _ in
            (collection == nil || d.collection == collection)
                && (search.isEmpty || [d.name, d.summary, d.collection.title].contains { $0.localizedCaseInsensitiveContains(search) })
        }.map(\.1)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ScreenTitle(title: "Design Gallery", subtitle: "\(Catalog.designs.count) original finishes. Every one is yours to change.")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        chip("All", nil)
                        ForEach(CardCollection.allCases) { chip($0.title, $0) }
                    }
                }
                .scrollIndicators(.never)
                if items.isEmpty {
                    ContentUnavailableView.search(text: search).frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    CardGrid(items: items) { opened = $0 }
                }
            }
            .padding(36)
        }
        .searchable(text: $search, prompt: "Search designs")
        .sheet(item: $opened) { DetailView(item: $0) }
    }

    private func chip(_ title: String, _ value: CardCollection?) -> some View {
        let isOn = collection == value
        return Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { collection = value } } label: {
            Text(title).font(.callout.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 7)
                .foregroundStyle(isOn ? Color.stage : .primary)
                .background(isOn ? Color.silver : Color.hairline.opacity(0.55), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One card, large and turnable, with what you can do next.
struct DetailView: View {
    var item: CardItem
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var showsBack = false

    var body: some View {
        VStack(spacing: 0) {
            CardStageView(items: [item], showsBack: showsBack, label: "3D preview of \(item.name)")
                .frame(height: 420)
            VStack(spacing: 6) {
                Text(item.name).font(.display)
                Text(item.detail).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 12) {
                Button("Customize", systemImage: "paintbrush.pointed") { dismiss(); app.edit(item) }
                    .glassButton(prominent: true).keyboardShortcut(.defaultAction)
                Button("Add to My Cards", systemImage: "plus") { app.addToMyCards(item); dismiss(); app.screen = .myCards }.glassButton()
                Button("3D Studio", systemImage: "rotate.3d") { dismiss(); app.showInStudio(item) }.glassButton()
                Button { app.toggleFavorite(item) } label: { Image(systemName: app.isFavorite(item) ? "heart.fill" : "heart") }
                    .glassButton().accessibilityLabel(app.isFavorite(item) ? "Remove from Favorites" : "Add to Favorites")
                Button { showsBack.toggle() } label: { Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90") }
                    .glassButton().accessibilityLabel("Flip card")
            }
            .controlSize(.large)
            .padding(.vertical, 28)
        }
        .frame(width: 820)
        .background { StageBackground() }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .glassButton().keyboardShortcut(.cancelAction).padding(16).accessibilityLabel("Close")
        }
    }
}

struct MyCardsView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if app.projects.isEmpty && app.unreadable.isEmpty {
            EmptyMessage(symbol: "creditcard", title: "No cards yet", message: "Start from a design in the gallery, or build one from bare metal.") {
                Button("Browse Designs") { app.screen = .gallery }.glassButton(prominent: true)
                Button("Create Your Own") { app.screen = .create }.glassButton()
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    ScreenTitle(title: "My Cards", subtitle: app.projects.count == 1 ? "1 card, stored on this Mac" : "\(app.projects.count) cards, stored on this Mac") {
                        Button("New Card", systemImage: "plus") { app.closeEditor(); app.screen = .create }.glassButton(prominent: true).controlSize(.large)
                    }
                    if !app.unreadable.isEmpty {
                        HStack {
                            Label("^[\(app.unreadable.count) card](inflect: true) couldn't be opened. The files are untouched.", systemImage: "exclamationmark.triangle")
                            Spacer()
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(app.unreadable.map(app.store.root.appendingPathComponent)) }
                        }
                        .padding(14).glassPanel(cornerRadius: 14)
                    }
                    CardGrid(items: app.myCards) { app.edit($0) }
                }
                .padding(36)
            }
        }
    }
}

struct FavoritesView: View {
    @Environment(AppModel.self) private var app
    @State private var opened: CardItem?

    var body: some View {
        if app.favoriteItems.isEmpty {
            EmptyMessage(symbol: "heart", title: "No favorites yet", message: "Control-click any card and choose Add to Favorites.") {
                Button("Browse Designs") { app.screen = .gallery }.glassButton(prominent: true)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    ScreenTitle(title: "Favorites")
                    CardGrid(items: app.favoriteItems) { opened = $0 }
                }
                .padding(36)
            }
            .sheet(item: $opened) { DetailView(item: $0) }
        }
    }
}
