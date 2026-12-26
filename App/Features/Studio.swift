import AppKit
import CardForgeCore
import SwiftUI
import UniformTypeIdentifiers

enum StudioMode: String, CaseIterable, Identifiable {
    case single, stack, wallet, compare
    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: "Card"
        case .stack: "Stack"
        case .wallet: "Wallet"
        case .compare: "Compare"
        }
    }
    var symbol: String {
        switch self {
        case .single: "creditcard"
        case .stack: "square.stack.3d.up"
        case .wallet: "iphone"
        case .compare: "rectangle.split.2x1"
        }
    }
}

struct StudioView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @AppStorage("studioMode") private var mode = StudioMode.single
    @State private var lighting = StageLighting()
    @State private var showsBack = false
    @State private var beforeID: String?
    @State private var stage: CardStage?

    private var before: CardItem {
        if let b = app.everything.first(where: { $0.id == beforeID }) { return b }
        // A customised card compares with the design it began from.
        if case .project(let id) = app.studioItem.source, let origin = app.projects.first(where: { $0.id == id })?.origin,
           let d = Catalog.design(id: origin) { return CardItem(d) }
        return app.library.first { $0.id == "library:white-ceramic" } ?? app.library[0]
    }

    /// The chosen card in front, then its neighbours.
    static func stack(_ front: CardItem, in all: [CardItem], count: Int = 4) -> [CardItem] {
        let i = all.firstIndex(of: front) ?? 0
        return [front] + (1..<count).map { all[(i + $0 * 5) % all.count] }.filter { $0.id != front.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch mode {
                case .wallet: WalletPreview(items: Self.stack(app.studioItem, in: app.everything))
                case .single: stageView([app.studioItem], .single)
                case .stack: stageView(Self.stack(app.studioItem, in: app.everything), .stack)
                case .compare:
                    stageView([before, app.studioItem], .compare)
                        .overlay(alignment: .top) {
                            HStack(spacing: 0) {
                                VStack(spacing: 2) {
                                    Text("Before").font(.caption).foregroundStyle(.secondary)
                                    Picker("Before", selection: Binding { before.id } set: { beforeID = $0 }) {
                                        ForEach(app.everything) { Text($0.name).tag($0.id) }
                                    }.labelsHidden().fixedSize()
                                }.frame(maxWidth: .infinity)
                                caption("After", app.studioItem.name).frame(maxWidth: .infinity)
                            }.padding(.top, 28)
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls.padding(.horizontal, 24)
            strip
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode.animation(.spring)) {
                    ForEach(StudioMode.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }.pickerStyle(.segmented).labelStyle(.titleOnly)
            }
            ToolbarItemGroup {
                Button("Save Picture…", systemImage: "camera") { savePicture() }.disabled(mode == .wallet || stage == nil).help("Save this view as a picture")
                Button("Present", systemImage: "arrow.up.left.and.arrow.down.right") { openWindow(id: "presentation") }.help("Present full screen")
            }
        }
    }

    private func stageView(_ items: [CardItem], _ layout: StageLayout) -> some View {
        CardStageView(items: items, layout: layout, lighting: lighting, textureWidth: layout == .single ? 2304 : 1280, showsBack: showsBack,
                      label: "3D view of \(items.map(\.name).formatted(.list(type: .and)))") { s in Task { stage = s } }
            .id(layout)
    }

    private func caption(_ title: String, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(name).font(.headline)
        }
    }

    private var controls: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 1) {
                Text(app.studioItem.name).font(.sectionTitle).lineLimit(1)
                Text("Preview only. Nothing on your iPhone changes.").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .fixedSize()
            Spacer()
            if mode != .wallet {
                Slider(value: $lighting.intensity, in: 0...1) { Image(systemName: "sun.max") }.frame(minWidth: 90, maxWidth: 140).accessibilityLabel("Brightness")
                Slider(value: $lighting.yaw, in: -Double.pi...Double.pi) { Image(systemName: "light.panel") }.frame(minWidth: 90, maxWidth: 140).accessibilityLabel("Studio rotation")
                Button { showsBack.toggle() } label: { Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90") }.glassButton().accessibilityLabel("Flip card").help("Flip card")
            }
            Button("Customize") { app.edit(app.studioItem) }.glassButton(prominent: true)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .glassPanel()
    }

    private var strip: some View {
        ScrollViewReader { proxy in
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(app.everything) { item in
                    Button { app.studioItemID = item.id } label: {
                        CardFace(item: item, width: 96)
                            .padding(4)
                            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.silver, lineWidth: item.id == app.studioItem.id ? 2 : 0) }
                    }
                    .buttonStyle(.plain).help(item.name)
                    .accessibilityAddTraits(item.id == app.studioItem.id ? .isSelected : [])
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.never)
        .frame(height: 100)
        .onAppear { proxy.scrollTo(app.studioItem.id, anchor: .center) }
        }
    }

    private func savePicture() {
        guard let stage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "\(app.studioItem.name) 3D"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        app.perform {
            guard let cg = stage.snapshot(size: CGSize(width: 3840, height: 2160)).cgImage(forProposedRect: nil, context: nil, hints: nil) else { throw Exporter.Failure() }
            try Exporter.encode(cg, as: .png).write(to: url, options: .atomic)
        }
    }
}

struct PresentationView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var window: NSWindow?

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            RadialGradient(colors: [Color(white: 0.13), .black], center: .center, startRadius: 0, endRadius: 900).ignoresSafeArea()
            CardStageView(items: [app.studioItem], textureWidth: 3072, label: "Presenting \(app.studioItem.name)")
            Text(app.studioItem.name).font(.display).foregroundStyle(.white.opacity(0.85)).padding(.bottom, 56)
        }
        .background(WindowReader { w in
            window = w
            w.collectionBehavior.insert(.fullScreenPrimary)
            if !w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
        })
        .onExitCommand { close() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { n in
            if n.object as? NSWindow === window { dismissWindow(id: "presentation") }
        }
    }

    private func close() {
        if let window, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) } else { dismissWindow(id: "presentation") }
    }
}

struct WindowReader: NSViewRepresentable {
    var found: @MainActor (NSWindow) -> Void

    final class Probe: NSView {
        var found: (@MainActor (NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, let found else { return }
            self.found = nil
            Task { found(window) }
        }
    }

    func makeNSView(context: Context) -> Probe { let v = Probe(); v.found = found; return v }
    func updateNSView(_ v: Probe, context: Context) {}
}

/// How the cards could look stacked on a phone. Drawn by CardForge, not read from Wallet.
struct WalletPreview: View {
    var items: [CardItem]
    @State private var raised: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            let h = min(g.size.height - 40, 720), w = h * 0.485, card = w * 0.86
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: w * 0.17, style: .continuous).fill(.black)
                VStack(alignment: .leading, spacing: h * 0.022) {
                    HStack {
                        Text("9:41").font(.system(size: h * 0.02, weight: .semibold))
                        Spacer()
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100percent")
                    }
                    .font(.system(size: h * 0.018)).padding(.horizontal, w * 0.05).padding(.top, h * 0.022)
                    Text("Wallet").font(.system(size: h * 0.042, weight: .bold))
                    stack(card)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, w * 0.07)
                Capsule().fill(Color(white: 0.09)).frame(width: w * 0.30, height: h * 0.04).padding(.top, h * 0.018)
            }
            .frame(width: w, height: h)
            .clipShape(.rect(cornerRadius: w * 0.17, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: w * 0.17, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.32), Color(white: 0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: w * 0.018)
            }
            .shadow(color: .black.opacity(0.5), radius: 40, y: 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func stack(_ width: CGFloat) -> some View {
        let height = width / CGFloat(CardGeometry.aspect), front = raised ?? items.first?.id
        let rest = items.filter { $0.id != front }
        return ZStack(alignment: .top) {
            ForEach(items) { item in
                let isFront = item.id == front
                let slot = CGFloat(rest.firstIndex(of: item) ?? 0)
                CardFace(item: item, width: width)
                    .shadow(color: .black.opacity(0.55), radius: 6, y: -2)
                    .offset(y: isFront ? 0 : height + width * 0.12 + slot * width * 0.17)
                    .zIndex(isFront ? 0 : Double(slot) + 1)
                    .onTapGesture { withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8)) { raised = item.id } }
                    .accessibilityAddTraits(.isButton)
            }
        }
    }
}
