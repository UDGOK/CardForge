import AppKit
import CardForgeCore
import SwiftUI

struct DeviceView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let device = app.device
        if device.phones.isEmpty {
            VStack(spacing: 28) {
                Image(systemName: "cable.connector").font(.system(size: 52, weight: .thin)).foregroundStyle(Color.silver).accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("Connect your iPhone").font(.display)
                    Text("CardForge shows it here as soon as your Mac sees it.").font(.title3).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 14) {
                    step(1, "Plug your iPhone into this Mac with a USB cable that carries data.")
                    step(2, "Unlock your iPhone. If it asks, tap Trust and enter your passcode.")
                    step(3, "If your Mac asks to allow the accessory, choose Allow.")
                }
                .padding(24).glassPanel()
                Button { device.update() } label: { if device.isRefreshing { ProgressView().controlSize(.small) } else { Text("Check Again") } }
                    .glassButton().controlSize(.large).disabled(device.isRefreshing)
            }
            .padding(36)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    ScreenTitle(title: "Connected Device") {
                        Button { device.update() } label: { if device.isRefreshing { ProgressView().controlSize(.small) } else { Label("Refresh", systemImage: "arrow.clockwise") } }
                            .glassButton().controlSize(.large).disabled(device.isRefreshing)
                    }
                    ForEach(device.phones) { phone($0) }
                    if device.hasChecked, device.detailSource == .none {
                        Text("Model and iOS version come from Xcode's device tools or the free ideviceinfo tool. Neither is installed on this Mac, so only the connection is shown.")
                            .foregroundStyle(.secondary)
                    }
                    Text("CardForge only reads the name, model and iOS version. It never reads your cards, and it never writes to your iPhone.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .padding(36).frame(maxWidth: 820, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.sectionTitle).foregroundStyle(Color.silver).frame(width: 18)
            Text(text)
        }.accessibilityElement(children: .combine)
    }

    private func phone(_ p: ConnectedPhone) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 20) {
                Image(systemName: "iphone").font(.system(size: 54, weight: .ultraLight)).foregroundStyle(Color.silver).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.name ?? "iPhone").font(.title2.weight(.semibold))
                    Text(p.modelName ?? p.productType ?? "Model not read yet").foregroundStyle(.secondary)
                    Text(p.systemVersion.map { "iOS \($0)" } ?? "iOS version not read yet").foregroundStyle(.secondary)
                }
                Spacer()
                Label(p.link == .usb ? "USB" : "Wi-Fi", systemImage: p.link == .usb ? "cable.connector" : "wifi")
            }
            Divider()
            ForEach(Compatibility.assess(p), id: \.capability) { s in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: s.level == .available ? "checkmark.circle.fill" : s.level == .needsAction ? "exclamationmark.circle" : "minus.circle")
                        .foregroundStyle(s.level == .available ? .green : s.level == .needsAction ? .orange : .secondary)
                        .accessibilityLabel(s.level == .available ? "Available" : s.level == .needsAction ? "Needs attention" : "Not available")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.capability.title).font(.headline)
                        Text(s.explanation).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(26).glassPanel(cornerRadius: 24)
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @AppStorage("appearance") private var appearance = Appearance.dark
    @AppStorage("exportSize") private var size = Exporter.Size.wallet
    @AppStorage("exportFormat") private var format = Exporter.Format.png
    @State private var exportProgress: Double?
    @State private var exported: URL?

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) { ForEach(Appearance.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            }
            Section("Export") {
                Picker("Size", selection: $size) { ForEach(Exporter.Size.allCases) { Text("\($0.title), \($0.dimensions)").tag($0) } }
                Picker("Format", selection: $format) { ForEach(Exporter.Format.allCases) { Text($0.title).tag($0) } }
                LabeledContent("Design library") {
                    if let p = exportProgress { ProgressView(value: p).frame(width: 160) } else {
                        Button("Export All \(Catalog.designs.count) Designs…", action: exportLibrary)
                    }
                }
                if let exported { LabeledContent("Saved") { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([exported]) } } }
            }
            Section {
                LabeledContent("Your cards") { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.store.root]) } }
            } header: { Text("Storage and privacy") } footer: {
                Text("CardForge has no accounts, ads or tracking, and makes no network connections of its own. Everything stays on this Mac.")
            }
            Section("Payment cards") {
                Text("The picture on a credit or debit card in Wallet is supplied by the bank. Apple offers no public way for an app to change it. CardForge doesn't use exploits to get around that, because they rely on security holes that Apple closes and they alter protected files on your iPhone. Some banks offer a choice of card designs in their own app.")
                    .foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")
                Text("Free and open source. CardForge isn't affiliated with Apple or any card issuer. The designs are original and carry no issuer's marks.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).frame(maxWidth: 680)
    }

    private func exportLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        guard panel.runModal() == .OK, let folder = panel.url?.appendingPathComponent("CardForge Designs", isDirectory: true) else { return }
        let (size, format) = (size, format)
        exportProgress = 0
        exported = nil
        Task {
            defer { exportProgress = nil }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for (i, item) in app.library.enumerated() {
                    let url = folder.appendingPathComponent(item.name.replacingOccurrences(of: "/", with: "-")).appendingPathExtension(for: format.type)
                    let r = await RenderService.shared.run { Result { try Exporter.artwork(item.design, assets: nil, size: size, format: format).write(to: url, options: .atomic) } }
                    try r?.get()
                    exportProgress = Double(i + 1) / Double(app.library.count)
                }
                exported = folder
            } catch { app.presentError(error) }
        }
    }
}
