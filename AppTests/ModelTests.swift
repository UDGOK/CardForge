import CardForgeCore
import Foundation
import Testing
@testable import CardForge

@MainActor @Suite struct ModelTests {
    let scratch: Scratch
    let defaults: UserDefaults
    let app: AppModel

    init() throws {
        scratch = try Scratch()
        defaults = UserDefaults(suiteName: "CardForgeTests-\(UUID().uuidString)")!
        app = try AppModel(root: scratch.url, defaults: defaults)
    }

    @Test func editingALibraryDesignCopiesItFirst() throws {
        let original = app.library[0]
        app.edit(original)
        let e = try #require(app.editor)
        e.addText(monogram: true)
        e.saveNow()
        #expect(app.screen == .create)
        #expect(app.projects.count == 1)
        #expect(app.library[0].design == original.design)
        #expect(app.projects[0].design.layers.count == original.design.layers.count + 1)
    }

    @Test func cardsSurviveARestart() throws {
        app.create(name: "Mine", design: Catalog.designs[3].design)
        let e = try #require(app.editor)
        e.name = "Renamed"
        e.addGradient()
        app.closeEditor()
        let again = try AppModel(root: scratch.url, defaults: defaults)
        #expect(again.projects.map(\.name) == ["Renamed"])
        #expect(again.projects[0].design == e.design)
    }

    @Test func undoAndRedo() throws {
        app.create(name: "Undo", design: Catalog.designs[0].design)
        let e = try #require(app.editor), before = e.design
        e.addMotif(.rings)
        let id = try #require(e.selection)
        for i in 1...20 { e.editSelected("move") { $0.transform.x = Float(i) / 100 } }
        e.seal()
        e.undo() // the whole drag at once
        #expect(e.selected?.transform.x == 0)
        e.undo()
        #expect(e.design == before && e.selection == nil)
        e.redo(); e.redo()
        #expect(e.design.layers.first { $0.id == id }?.transform.x == 0.2)
    }

    @Test func layersReorderFromTheFront() throws {
        app.create(name: "Order", design: CardDesign(material: Catalog.designs[0].design.material))
        let e = try #require(app.editor)
        e.addMotif(.rings); e.addGradient()
        let ids = e.design.layers.map(\.id)
        e.move(from: IndexSet(integer: 0), to: 2) // front layer goes to the bottom of the list
        #expect(e.design.layers.map(\.id) == ids.reversed())
    }

    @Test func lockedLayersStayPut() throws {
        app.create(name: "Lock", design: CardDesign(material: Catalog.designs[0].design.material))
        let e = try #require(app.editor)
        e.addMotif(.rings)
        e.editSelected { $0.isLocked = true }
        e.nudge(0.1, 0)
        e.removeSelected()
        #expect(e.design.layers.count == 1 && e.design.layers[0].transform.x == 0)
    }

    @Test func importedPicturesAreStoredWithTheCard() throws {
        app.create(name: "Photo", design: Catalog.designs[0].design)
        let e = try #require(app.editor)
        let f = try scratch.file("pic.jpg", Exporter.encode(solid(600, 300, 0.2, 0.4, 0.9), as: .jpeg))
        e.importImage(f)
        guard case .image(let spec)? = e.selected?.content else { Issue.record("no picture layer"); return }
        #expect(FileManager.default.fileExists(atPath: e.assets.appendingPathComponent(spec.asset).path))
        var message: String?
        e.onError = { message = $0 }
        e.importImage(scratch.url.appendingPathComponent("missing.png"))
        #expect(message != nil)
    }

    @Test func previewArrives() async throws {
        app.create(name: "Preview", design: Catalog.designs[0].design)
        let e = try #require(app.editor)
        for _ in 0..<200 where e.preview == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(e.preview != nil)
    }

    @Test func favoritesPersist() throws {
        app.toggleFavorite(app.library[2])
        let again = try AppModel(root: scratch.url, defaults: defaults)
        #expect(again.favoriteItems.map(\.id) == [app.library[2].id])
        again.toggleFavorite(again.library[2])
        #expect(again.favoriteItems.isEmpty)
    }

    @Test func usbScanReportsOnlyRealPhones() {
        // No phone is attached to a build machine, so the honest answer is an empty list.
        if ProcessInfo.processInfo.environment["CI"] != nil { #expect(DeviceService.usbPhones().isEmpty) } else { _ = DeviceService.usbPhones() }
    }

    @Test func toolsThatHangAreStopped() async {
        do {
            _ = try await Shell.run(URL(fileURLWithPath: "/bin/sleep"), ["30"], timeout: 0.5)
            Issue.record("sleep ran to its end")
        } catch { #expect((error as? Shell.Failure)?.status == SIGTERM) }
    }
}
