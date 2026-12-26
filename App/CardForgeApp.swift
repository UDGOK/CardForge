import CardForgeCore
import SwiftUI

@main
struct CardForgeApp: App {
    @State private var app: AppModel?
    @State private var startupError: String?
    @AppStorage("appearance") private var appearance = Appearance.dark

    init() {
        // Before the first window: menus that already exist keep the label color they were created with.
        NSApplication.shared.appearance = (UserDefaults.standard.string(forKey: "appearance").flatMap(Appearance.init) ?? .dark).native
        do { _app = State(initialValue: try AppModel()) } catch { _startupError = State(initialValue: error.localizedDescription) }
    }

    var body: some Scene {
        Window("CardForge", id: "main") {
            Group {
                if let app { RootView().environment(app) } else {
                    ContentUnavailableView("CardForge can't open its library", systemImage: "externaldrive.badge.exclamationmark", description: Text(startupError ?? ""))
                }
            }
            .frame(minWidth: 1040, minHeight: 680)
            .preferredColorScheme(appearance.scheme)
            // Covers menus, pop-up buttons and save panels, which follow the app rather than the view.
            .onChange(of: appearance, initial: true) { _, a in NSApplication.shared.appearance = a.native }
        }
        .defaultSize(width: 1320, height: 840)
        .commands { AppCommands(app: app) }

        Window("Presentation", id: "presentation") {
            if let app { PresentationView().environment(app).preferredColorScheme(.dark) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commandsRemoved()
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var native: NSAppearance? {
        switch self {
        case .system: nil
        case .dark: NSAppearance(named: .darkAqua)
        case .light: NSAppearance(named: .aqua)
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}

struct AppCommands: Commands {
    var app: AppModel?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Card") {
                app?.closeEditor()
                app?.screen = .create
            }.keyboardShortcut("n")
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { app?.screen = .settings }.keyboardShortcut(",")
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") {
                // Text fields keep their own undo.
                if let t = NSApp.keyWindow?.firstResponder as? NSTextView { t.undoManager?.undo() } else { app?.editor?.undo() }
            }.keyboardShortcut("z")
            Button("Redo") {
                if let t = NSApp.keyWindow?.firstResponder as? NSTextView { t.undoManager?.redo() } else { app?.editor?.redo() }
            }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .sidebar) {
            ForEach(Array(Screen.allCases.enumerated()), id: \.element) { i, s in
                Button(s.title) { app?.screen = s }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
            Divider()
        }
        CommandMenu("Card") {
            let editor = app?.screen == .create ? app?.editor : nil
            Button("Export Artwork…") { if let app, let c = current(app) { app.exporting = c } }.keyboardShortcut("e")
            Button("Make Pass or Tickets…") { if let app, let c = current(app) { app.makingPass = c } }.keyboardShortcut("p", modifiers: [.command, .shift])
            Divider()
            Button("Duplicate Layer") { editor?.duplicateSelected() }.keyboardShortcut("d").disabled(editor?.selected == nil)
            Button("Delete Layer") { editor?.removeSelected() }.keyboardShortcut(.delete).disabled(editor?.selected == nil)
        }
    }

    private func current(_ app: AppModel) -> CardItem? {
        if app.screen == .create, let e = app.editor {
            e.saveNow()
            return app.myCards.first { $0.id == "project:\(e.projectID.uuidString)" }
        }
        return app.screen == .studio ? app.studioItem : app.myCards.first
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @State private var columns = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var app = app
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: Binding { Optional(app.screen) } set: { if let s = $0 { app.screen = s } }) {
                ForEach([Screen.myCards, .gallery, .create, .studio, .favorites]) { row($0) }
                Section { ForEach([Screen.device, .settings]) { row($0) } }
            }
            .tint(Color(light: 0x5F646C, dark: 0x4B4F56))
            .navigationSplitViewColumnWidth(min: 200, ideal: 216, max: 260)
        } detail: {
            ZStack {
                StageBackground()
                switch app.screen {
                case .myCards: MyCardsView()
                case .gallery: GalleryView()
                case .create: if let e = app.editor { EditorView(editor: e).id(e.projectID) } else { CreateView() }
                case .studio: StudioView()
                case .favorites: FavoritesView()
                case .device: DeviceView()
                case .settings: SettingsView()
                }
            }
            .navigationTitle(app.screen == .create ? app.editor?.name ?? app.screen.title : app.screen.title)
            .hidesToolbarTitle(app.screen != .studio && app.screen != .settings && !isEditing)
            .toolbarBackground(.hidden, for: .windowToolbar)
        }
        .tint(.silver)
        .task { app.device.start() }
        // The canvas gets the room while a card is open.
        .onAppear { if isEditing { columns = .detailOnly } }
        .onChange(of: isEditing) { _, on in withAnimation { columns = on ? .detailOnly : .all } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in app.editor?.saveNow() }
        .sheet(item: $app.exporting) { ExportView(item: $0) }
        .sheet(item: $app.makingPass) { PassView(item: $0) }
        .alert("Something went wrong", isPresented: Binding { app.error != nil } set: { if !$0 { app.error = nil } }) {
            Button("OK") {}
        } message: { Text(app.error ?? "") }
    }

    private var isEditing: Bool { app.screen == .create && app.editor != nil }

    private func row(_ s: Screen) -> some View {
        Label(s.title, systemImage: s.symbol)
            .badge(s == .device && !app.device.phones.isEmpty ? Text(Image(systemName: "circle.fill")).font(.system(size: 6)).foregroundStyle(.green) : nil)
            .tag(s)
    }
}
