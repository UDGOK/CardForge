import AppKit
import CardForgeCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    var item: CardItem
    @Environment(\.dismiss) private var dismiss
    @AppStorage("exportSize") private var size = Exporter.Size.wallet
    @AppStorage("exportFormat") private var format = Exporter.Format.png
    @State private var isWorking = false
    @State private var saved: URL?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 24) {
            CardFace(item: item, width: 400).shadow(color: .black.opacity(0.4), radius: 18, y: 10)
            Form {
                Picker("Size", selection: $size) { ForEach(Exporter.Size.allCases) { Text("\($0.title), \($0.dimensions)").tag($0) } }
                Picker("Format", selection: $format) { ForEach(Exporter.Format.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            }
            if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            HStack {
                if let saved {
                    Label("Saved \(saved.lastPathComponent)", systemImage: "checkmark.circle").lineLimit(1).truncationMode(.middle)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                } else if isWorking { ProgressView().controlSize(.small); Text("Rendering").foregroundStyle(.secondary) }
                Spacer()
                Button(saved == nil ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Export…", action: export).keyboardShortcut(.defaultAction).disabled(isWorking)
            }
        }
        .padding(28).frame(width: 500)
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.type]
        panel.nameFieldStringValue = item.name
        guard panel.runModal() == .OK, let url = panel.url else { return }
        isWorking = true; error = nil; saved = nil
        let (design, assets, size, format) = (item.design, item.assets, size, format)
        Task {
            let result = await RenderService.shared.run {
                Result { try Exporter.artwork(design, assets: assets, size: size, format: format).write(to: url, options: .atomic) }
            }
            isWorking = false
            switch result {
            case .success: saved = url
            case .failure(let e): error = e.localizedDescription
            case nil: break
            }
        }
    }
}
