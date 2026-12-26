import CardForgeCore
import SwiftUI

/// A card drawn from live artwork at the size it is shown.
struct CardFace: View {
    var item: CardItem
    var width: CGFloat

    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    private var key: ArtworkKey {
        // Steps of 128 pixels keep one render serving nearby sizes.
        item.key(width: min(1536, max(128, Int((width * scale / 128).rounded(.up)) * 128)))
    }

    var body: some View {
        ZStack {
            if let image = image ?? RenderService.shared.cached(key) {
                Image(decorative: image, scale: scale).resizable().transition(.opacity)
            } else {
                Color(light: 0xD6D8DC, dark: 0x1D1E21)
            }
        }
        .frame(width: width, height: width / CGFloat(CardGeometry.aspect))
        .cardShape(width: width)
        .task(id: key) {
            let new = await RenderService.shared.artwork(key)
            if let new, !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { image = new } }
        }
        .accessibilityElement()
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(.isImage)
    }
}

/// Leans toward the pointer and carries a moving highlight.
struct TiltingCard: View {
    var item: CardItem
    var width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pointer: UnitPoint?

    var body: some View {
        let x = pointer.map { $0.x - 0.5 } ?? 0, y = pointer.map { $0.y - 0.5 } ?? 0
        CardFace(item: item, width: width)
            .overlay {
                RadialGradient(colors: [.white.opacity(0.34), .white.opacity(0)], center: pointer ?? .center, startRadius: 0, endRadius: width * 0.6)
                    .blendMode(.softLight)
                    .opacity(pointer == nil ? 0 : 1)
                    .cardShape(width: width)
                    .allowsHitTesting(false)
            }
            .rotation3DEffect(.degrees(reduceMotion ? 0 : -y * 12), axis: (1, 0, 0), perspective: 0.5)
            .rotation3DEffect(.degrees(reduceMotion ? 0 : x * 14), axis: (0, 1, 0), perspective: 0.5)
            .scaleEffect(pointer == nil || reduceMotion ? 1 : 1.03)
            .shadow(color: .black.opacity(pointer == nil ? 0.28 : 0.45), radius: pointer == nil ? 8 : 20, y: pointer == nil ? 5 : 14)
            .onContinuousHover { phase in
                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                    if case .active(let p) = phase {
                        pointer = UnitPoint(x: p.x / width, y: p.y / (width / CGFloat(CardGeometry.aspect)))
                    } else { pointer = nil }
                }
            }
    }
}

struct CardGrid: View {
    var items: [CardItem]
    var open: (CardItem) -> Void

    @Environment(AppModel.self) private var app
    @State private var deleting: CardItem?
    @State private var available: CGFloat = 0

    var body: some View {
        // Cards share the width evenly, so the grid always meets both margins.
        let (columns, width) = CardGrid.fit(available)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: Self.gap), count: columns), alignment: .leading, spacing: 36) {
            ForEach(items) { item in
                Button { open(item) } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        TiltingCard(item: item, width: width)
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.name).font(.headline)
                            Spacer()
                            if app.isFavorite(item) {
                                Image(systemName: "heart.fill").font(.caption).foregroundStyle(Color.silver).accessibilityLabel("Favorite")
                            }
                        }
                        .frame(width: width)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu { CardActions(item: item) { deleting = $0 } }
                .help(item.detail)
            }
        }
        // A zero minimum lets the page shrink again after the grid was wide.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
        .confirmDelete($deleting)
    }

    static let gap: CGFloat = 32

    static func fit(_ available: CGFloat, minimum: CGFloat = 230) -> (columns: Int, width: CGFloat) {
        guard available > minimum else { return (1, minimum) }
        let n = Int((available + gap) / (minimum + gap))
        return (n, ((available - gap * CGFloat(n - 1)) / CGFloat(n)).rounded(.down))
    }
}

/// The same commands wherever a card appears.
struct CardActions: View {
    var item: CardItem
    var delete: (CardItem) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let isMine = if case .project = item.source { true } else { false }
        Button(isMine ? "Edit" : "Customize", systemImage: "paintbrush.pointed") { app.edit(item) }
        Button("View in 3D Studio", systemImage: "rotate.3d") { app.showInStudio(item) }
        Button(app.isFavorite(item) ? "Remove from Favorites" : "Add to Favorites", systemImage: "heart") { app.toggleFavorite(item) }
        Button(isMine ? "Duplicate" : "Add to My Cards", systemImage: "plus.square.on.square") { app.addToMyCards(item) }
        Divider()
        Button("Export Artwork…", systemImage: "square.and.arrow.up") { app.exporting = item }
        Button("Make Pass or Tickets…", systemImage: "wallet.pass") { app.makingPass = item }
        if isMine {
            Divider()
            Button("Move to Trash…", systemImage: "trash", role: .destructive) { delete(item) }
        }
    }
}

extension View {
    func confirmDelete(_ item: Binding<CardItem?>) -> some View { modifier(DeleteConfirmation(item: item)) }
}

private struct DeleteConfirmation: ViewModifier {
    @Binding var item: CardItem?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.confirmationDialog("Move “\(item?.name ?? "")” to the Trash?", isPresented: Binding { item != nil } set: { if !$0 { item = nil } }, presenting: item) { i in
            Button("Move to Trash", role: .destructive) { app.delete(i) }
        } message: { _ in Text("You can restore it from the Trash in Finder.") }
    }
}
