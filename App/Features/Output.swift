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

/// Builds and signs a pass the user owns.
struct PassView: View {
    var item: CardItem
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @State private var pass = WalletPass(organization: "", summary: "", fields: [.init(label: "Member", value: "")])
    @State private var signers: [KeychainPassSigner] = []
    @State private var signer = 0
    @State private var file: URL?
    @State private var error: String?
    @State private var isWorking = false

    static let accountURL = URL(string: "https://developer.apple.com/account/resources/identifiers/list/passTypeId")!
    static let authorityURL = URL(string: "https://www.apple.com/certificateauthority/")!

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 12) {
                    PassFace(item: item, pass: pass)
                    Text("Approximate appearance on iOS 27.\nEarlier versions show a store card.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                Form {
                    Section {
                        TextField("Organization", text: $pass.organization, prompt: Text("Riverside Tennis Club"))
                        TextField("Description", text: $pass.summary, prompt: Text("Club membership"))
                        TextField("Title", text: $pass.logoText, prompt: Text("Optional"))
                    } header: { Text("Pass") } footer: { Text("For cards you issue yourself, such as club or studio memberships. A pass can't pay, and it doesn't replace a bank card.") }
                    Section("Details") {
                        ForEach($pass.fields) { $f in
                            HStack {
                                TextField("Label", text: $f.label, prompt: Text("Label")).labelsHidden()
                                TextField("Value", text: $f.value, prompt: Text("Value")).labelsHidden()
                                Button { pass.fields.removeAll { $0.id == f.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).accessibilityLabel("Remove detail")
                            }
                        }
                        Button("Add Detail") { pass.fields.append(.init(label: "", value: "")) }.disabled(pass.fields.count >= 10)
                    }
                    Section("Barcode") {
                        Picker("Type", selection: $pass.barcodeFormat) { ForEach(WalletPass.BarcodeFormat.allCases, id: \.self) { Text($0.title).tag($0) } }
                        if pass.barcodeFormat != .none { TextField("Contents", text: $pass.barcodeMessage) }
                    }
                    Section("Signing") { signing }
                }
                .formStyle(.grouped).scrollContentBackground(.hidden)
            }
            .padding([.top, .horizontal], 24)
            Divider()
            footer.padding(18)
        }
        .frame(width: 860, height: 620)
        .onAppear { signers = KeychainPassSigner.available() }
        .onChange(of: pass) { file = nil }
    }

    @ViewBuilder private var signing: some View {
        if signers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("No Pass Type ID certificate found").font(.headline)
                Text("Wallet only opens passes signed with a certificate from Apple, which comes with a paid Apple Developer account. If you have one, create a Pass Type ID certificate, open it so it's added to your keychain, then check again. Designing and exporting never need this.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Link("Open Apple Developer", destination: Self.accountURL)
                    Button("Check Again") { signers = KeychainPassSigner.available() }
                }
            }
        } else {
            Picker("Certificate", selection: $signer) { ForEach(signers.indices, id: \.self) { Text(signers[$0].identity.passType).tag($0) } }
            LabeledContent("Team", value: signers[signer].identity.team)
            if let d = signers[signer].identity.expires { LabeledContent("Expires", value: d.formatted(date: .abbreviated, time: .omitted)) }
        }
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 12) {
            if let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.callout).lineLimit(3)
                if error.contains("WWDR") { Link("Get Certificate", destination: Self.authorityURL) }
            } else if file != nil {
                Label("Pass signed. Send it to your iPhone, then tap Add there.", systemImage: "checkmark.seal").font(.callout)
            }
            Spacer()
            Button(file == nil ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
            if let file {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                Button("AirDrop…") { airDrop(file) }.keyboardShortcut(.defaultAction)
            } else {
                Button("Sign Pass…", action: sign).keyboardShortcut(.defaultAction).disabled(signers.isEmpty || isWorking)
            }
        }
    }

    private func sign() {
        var pass = pass
        pass.fields.removeAll { $0.label.isEmpty && $0.value.isEmpty }
        if let p = pass.problems().first { error = p.localizedDescription; return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType("com.apple.pkpass") ?? .data]
        panel.nameFieldStringValue = "\(item.name).pkpass"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        error = nil
        isWorking = true
        let chosen = signers[signer], key = item.key(width: CardGeometry.standardWidth)
        Task { [pass] in
            defer { isWorking = false }
            guard let art = await RenderService.shared.artwork(key) else { return }
            let result = await RenderService.shared.run {
                Result { try PassPackager.package(pass, images: PassArtwork.images(for: art), signer: chosen).write(to: url, options: .atomic) }
            }
            switch result {
            case .success: file = url
            case .failure(let e): error = e.localizedDescription
            case nil: break
            }
        }
    }

    private func airDrop(_ url: URL) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [url]) else {
            error = "AirDrop isn't available on this Mac right now. Email the pass to yourself instead."
            return
        }
        service.perform(withItems: [url])
    }
}

struct PassFace: View {
    var item: CardItem
    var pass: WalletPass

    var body: some View {
        // 358 × 448 points, the artwork size in Apple's guidelines.
        let w: CGFloat = 268, h = w * 448 / 358
        ZStack(alignment: .topLeading) {
            CardFace(item: item, width: h * CGFloat(CardGeometry.aspect)).rotationEffect(.degrees(90)).frame(width: w, height: h)
            LinearGradient(colors: [.black.opacity(0.45), .clear, .clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading) {
                HStack(alignment: .top) {
                    Text(pass.logoText).font(.headline)
                    Spacer()
                    if let f = pass.fields.first { field(f, .trailing) }
                }
                Spacer()
                HStack(alignment: .top, spacing: 14) { ForEach(pass.fields.dropFirst().prefix(4)) { field($0, .leading) } }
            }
            .foregroundStyle(.white).padding(16)
        }
        .frame(width: w, height: h)
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 10)
        .accessibilityElement(children: .combine)
    }

    private func field(_ f: WalletPass.Field, _ a: HorizontalAlignment) -> some View {
        VStack(alignment: a, spacing: 1) {
            Text(f.label.uppercased()).font(.system(size: 9, weight: .semibold)).opacity(0.8)
            Text(f.value).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
    }
}
