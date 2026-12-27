import AppKit
import CoreImage.CIFilterBuiltins
import CardForgeCore
import SwiftUI
import UniformTypeIdentifiers

/// Builds and signs passes the user issues: a card with a link, a membership card, or tickets for a show.
struct PassView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case link, card, event
        var id: String { rawValue }
        var title: String {
            switch self {
            case .link: "Link Card"
            case .card: "Membership"
            case .event: "Event Tickets"
            }
        }
    }

    struct Poster { var name: String; var image: CGImage }

    var item: CardItem
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @AppStorage("passKind") private var kind = Kind.link
    @AppStorage("linkAddress") private var address = ""
    @AppStorage("linkTitle") private var linkTitle = ""
    @AppStorage("linkName") private var linkName = ""
    @State private var linkSerial = UUID().uuidString
    @AppStorage("lastEventPass") private var remembered = Data()
    @State private var card = WalletPass(organization: "", summary: "", fields: [.init(label: "Member", value: "")])
    @State private var show = PassView.newShow()
    @State private var hasGuestList = false
    @State private var count = 50
    @State private var guests = ""
    @State private var poster: Poster?
    @State private var choosingPoster = false
    @State private var done = 0
    @State private var batch: CancelFlag?
    @State private var signers: [KeychainPassSigner] = []
    @State private var signer = 0
    @AppStorage("signsPasses") private var prefersSigning = true
    @State private var file: URL?
    @State private var error: String?
    @State private var isWorking = false
    @State private var madePictures = false

    static let authorityURL = URL(string: "https://www.apple.com/certificateauthority/")!

    private var signs: Bool { prefersSigning && !signers.isEmpty }
    private var linkCard: WalletPass? { try? .linkCard(to: address, title: linkTitle, name: linkName, serial: linkSerial) }
    private var pass: WalletPass {
        switch kind {
        case .link: linkCard ?? WalletPass(organization: linkName, summary: "", logoText: linkName, serial: linkSerial)
        case .card: card
        case .event: show
        }
    }

    /// Next Saturday, 8 to 11 PM.
    private static func newShow() -> WalletPass {
        let start = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 20, weekday: 7), matchingPolicy: .nextTime) ?? Date()
        return WalletPass(organization: "", summary: "", event: EventDetails(start: start, end: start.addingTimeInterval(3 * 3600)))
    }

    private var tickets: [Ticket] { hasGuestList ? Ticket.guests(guests) : Ticket.generalAdmission(count) }
    private var ticketCount: Int { hasGuestList ? tickets.count : count }

    /// The first ticket, as a sample for the preview.
    private var sample: WalletPass {
        guard kind == .event else { return pass }
        return show.ticket((hasGuestList ? tickets.first : nil) ?? Ticket(number: 1, code: "SAMPLE"))
    }

    private var caption: String {
        if signs { return "Approximate appearance on iOS 27.\n\(kind == .event ? "Earlier versions show a classic event ticket." : "Earlier versions show a store card.")" }
        return kind == .event ? "Each guest gets a picture like this,\nwith their own code." : "Preview only."
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Kind of pass", selection: $kind) { ForEach(Kind.allCases) { Text($0.title).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.top, 20)
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 12) {
                    PassFace(item: item, pass: sample, poster: kind == .event ? poster?.image : nil)
                    Text(caption).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                Form {
                    switch kind {
                    case .link: linkSections
                    case .card: cardSections
                    case .event: eventSections
                    }
                    if kind != .event && !signs { walletSteps }
                    if !signers.isEmpty { signing }
                }
                .formStyle(.grouped).scrollContentBackground(.hidden)
            }
            .padding([.top, .horizontal], 24)
            Divider()
            footer.padding(18)
        }
        .frame(width: 860, height: 680)
        .onAppear {
            signers = KeychainPassSigner.available()
            if let last = try? JSONDecoder().decode(WalletPass.self, from: remembered), last.event != nil { show = last }
            if show.barcodeFormat == .none { show.barcodeFormat = .qr }
        }
        .onChange(of: pass) { file = nil }
        .onChange(of: kind) { file = nil; error = nil }
        .onChange(of: guests) { file = nil }
        .onChange(of: count) { file = nil }
        .onDisappear { batch?.cancel() }
        .fileImporter(isPresented: $choosingPoster, allowedContentTypes: ImageImporter.types) { result in
            do {
                let url = try result.get(), picture = try ImageImporter.load(url)
                guard let image = ImageImporter.decode(picture.data, maxPixels: 2400) else { throw ImageImporter.Failure.unreadable(url.lastPathComponent) }
                poster = Poster(name: url.lastPathComponent, image: image)
                file = nil; error = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder private var linkSections: some View {
        Section {
            TextField("Link", text: $address, prompt: Text("example.com/tickets"))
            TextField("Title", text: $linkTitle, prompt: Text("Get tickets"))
            TextField("From", text: $linkName, prompt: Text("Your name or company"))
        } header: { Text("Link") } footer: {
            Text(!address.isEmpty && linkCard == nil ? "That isn't a web address yet. Try something like example.com/tickets."
                 : "People scan the code on your card to open the link." + (signs ? " You can also tap it on the back of the card." : ""))
        }
        Section("Card") { LabeledContent("Design", value: item.name) }
    }

    @ViewBuilder private var cardSections: some View {
        Section {
            TextField("Organization", text: $card.organization, prompt: Text("Riverside Tennis Club"))
            TextField("Description", text: $card.summary, prompt: Text("Club membership"))
            TextField("Title", text: $card.logoText, prompt: Text("Optional"))
        } header: { Text("Pass") } footer: { Text("For cards you issue yourself, such as club or studio memberships. A pass can't pay, and it doesn't replace a bank card.") }
        Section("Details") {
            ForEach($card.fields) { $f in
                HStack {
                    TextField("Label", text: $f.label, prompt: Text("Label")).labelsHidden()
                    TextField("Value", text: $f.value, prompt: Text("Value")).labelsHidden()
                    Button { card.fields.removeAll { $0.id == f.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain).accessibilityLabel("Remove detail")
                }
            }
            Button("Add Detail") { card.fields.append(.init(label: "", value: "")) }.disabled(card.fields.count >= 10)
        }
        Section("Barcode") {
            Picker("Type", selection: $card.barcodeFormat) { ForEach(WalletPass.BarcodeFormat.allCases, id: \.self) { Text($0.title).tag($0) } }
            if card.barcodeFormat != .none { TextField("Contents", text: $card.barcodeMessage) }
        }
    }

    private var event: Binding<EventDetails> { Binding { show.event! } set: { show.event = $0 } }

    @ViewBuilder private var eventSections: some View {
        Section("Event") {
            TextField("Name", text: event.name, prompt: Text("The Long Way Home"))
            TextField("Performers", text: event.performers, prompt: Text("Headliner first, separated by commas"))
            TextField("Venue", text: event.venue, prompt: Text("Union Hall"))
            TextField("Presented by", text: $show.organization, prompt: Text("Your name or company"))
            Picker("Type", selection: event.kind) { ForEach(EventDetails.Kind.allCases, id: \.self) { Text($0.title).tag($0) } }
        }
        Section {
            DatePicker("Starts", selection: Binding { show.event!.start } set: { show.event!.move(to: $0) })
            DatePicker("Ends", selection: event.end, in: show.event!.start...)
            Picker("Time zone", selection: event.timeZone) { ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) } }
        } header: { Text("When") } footer: { if signs { Text("On the day, iPhone can suggest the ticket on the Lock Screen.") } }
        .environment(\.timeZone, TimeZone(identifier: show.event!.timeZone) ?? .current)
        Section("Artwork") {
            LabeledContent(poster?.name ?? item.name) {
                HStack {
                    if poster != nil { Button("Use Card Design") { poster = nil } }
                    Button("Choose Poster…") { choosingPoster = true }
                }
            }
        }
        Section {
            Picker("Admission", selection: $hasGuestList) {
                Text("General").tag(false)
                Text("Guest list").tag(true)
            }.pickerStyle(.segmented)
            if hasGuestList {
                TextEditor(text: $guests).font(.body.monospaced()).frame(height: 96).accessibilityLabel("Guest list")
            } else {
                TextField("Number of tickets", value: $count, format: .number)
            }
        } header: { Text("Tickets") } footer: {
            Text(hasGuestList ? "One guest per line. Add a seat after a comma: Ana Ruiz, Row C 12." : "Every ticket gets its own code.")
        }
        Section {
            Picker("Code", selection: $show.barcodeFormat) { ForEach(WalletPass.BarcodeFormat.allCases.filter { $0 != .none }, id: \.self) { Text($0.title).tag($0) } }
        } footer: { Text((signs ? "" : "Tickets are saved as pictures. Guests can show theirs at the door, or make a Wallet pass from it with iOS 27. ") + "You also get a door list of every code. CardForge doesn't scan tickets, so check them against that list with a scanner app, and mark each one off. A copied ticket has the same code.") }
    }

    /// Only for people who already have a certificate. Everyone else gets the steps for making the card in Wallet.
    @ViewBuilder private var signing: some View {
        Section("Signing") {
            Toggle("Sign with my Apple certificate", isOn: $prefersSigning)
            if signs {
                Picker("Certificate", selection: $signer) { ForEach(signers.indices, id: \.self) { Text(signers[$0].identity.passType).tag($0) } }
                LabeledContent("Team", value: signers[signer].identity.team)
                if let d = signers[signer].identity.expires { LabeledContent("Expires", value: d.formatted(date: .abbreviated, time: .omitted)) }
            }
        }
    }

    @ViewBuilder private var walletSteps: some View {
        Section {
            step(1, "Click Send to iPhone and accept the picture there. It's saved in Photos.")
            if let code = PassFace.code(pass) {
                step(2, "In Wallet, tap the Add button, then Create a Pass. Point the camera at this code.")
                Image(decorative: code, scale: 1).interpolation(.none).resizable().scaledToFit().frame(width: 150, height: 150).padding(12)
                    .background(.white, in: .rect(cornerRadius: 10)).frame(maxWidth: .infinity).accessibilityLabel("Code to scan")
                Text("If your iPhone doesn't offer the camera, choose Create Pass Manually.").font(.callout).foregroundStyle(.secondary)
            } else {
                step(2, "In Wallet, tap the Add button, then Create a Pass, then Create Pass Manually. Pick a template and fill in the details.")
            }
            step(3, "Tap Edit Pass, then the paint palette, and choose your picture as the background.")
        } header: { Text("Add it on your iPhone") } footer: {
            Text("Free, with iOS 27 or later. Wallet arranges the text its own way, so the card won't look exactly like this preview.")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").fontWeight(.semibold).monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 12) {
            if let error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.callout).lineLimit(3)
                if error.contains("WWDR") { Link("Get Certificate", destination: Self.authorityURL) }
            } else if file != nil {
                Label(kind != .event ? "Card signed. Add it from this Mac, or send it to your iPhone and tap Add there." : madePictures ? "\(done) tickets made. Send each guest their picture." : "\(done) tickets signed. Email each guest their file. They tap it on iPhone to add it.", systemImage: "checkmark.seal").font(.callout)
            } else if batch != nil {
                ProgressView(value: Double(done), total: Double(max(ticketCount, 1))).frame(width: 160)
                Text("\(done) of \(ticketCount)").monospacedDigit().foregroundStyle(.secondary)
                Button("Stop") { batch?.cancel() }
            }
            Spacer()
            Button(file == nil && (signs || kind == .event) ? "Cancel" : "Done") { dismiss() }.keyboardShortcut(.cancelAction)
            if let file {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                if kind != .event {
                    Button("AirDrop…") { airDrop(file) }
                    Button("Add to Wallet…") { addToWallet(file) }.keyboardShortcut(.defaultAction)
                }
            } else if kind == .event {
                Button("Make \(ticketCount) Tickets…", action: makeTickets).keyboardShortcut(.defaultAction).disabled(batch != nil || ticketCount < 1)
            } else if !signs {
                Button("Save Picture…", action: savePicture).disabled(isWorking)
                Button("Send to iPhone…", action: sendPicture).keyboardShortcut(.defaultAction).disabled(isWorking)
            } else {
                Button("Make Card…", action: sign).keyboardShortcut(.defaultAction).disabled(isWorking || (kind == .link && linkCard == nil))
            }
        }
    }

    private func makeTickets() {
        var pass = show
        pass.organization = pass.organization.trimmingCharacters(in: .whitespaces)
        pass.summary = "Ticket for \(show.event!.name)"
        pass.logoText = pass.organization
        if let p = pass.problems().first { error = p.localizedDescription; return }
        remembered = (try? JSONEncoder().encode(pass)) ?? Data()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "CardForge makes a new folder here for the tickets and the door list."
        panel.prompt = "Make Tickets"
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        let flag = CancelFlag()
        batch = flag; done = 0; error = nil
        madePictures = !signs
        let (tickets, chosen, key, picture) = (tickets, signs ? signers[signer] : nil, item.key(width: CardGeometry.standardWidth), poster?.image)
        Task { [pass] in
            defer { batch = nil }
            let source: CGImage? = if let picture { picture } else { await RenderService.shared.artwork(key) }
            guard let source else { return }
            let result = await Task.detached {
                Result {
                    guard let chosen else {
                        let art = try PassArtwork.background(for: source, isPoster: picture != nil)
                        return try TicketBatch.write(tickets, for: pass, as: "jpg", named: "\(pass.event!.name) Tickets", in: parent) { n in
                            Task { @MainActor in done = max(done, n) }
                        } isCancelled: { flag.isCancelled } make: { ticket in
                            try PassFace.jpeg(of: ticket, on: art, item: item)
                        }
                    }
                    let images = try PassArtwork.images(for: source, isPoster: picture != nil, isEvent: true)
                    return try TicketBatch.write(tickets, for: pass, images: images, signer: chosen, named: "\(pass.event!.name) Tickets", in: parent) { n in
                        Task { @MainActor in done = max(done, n) }
                    } isCancelled: { flag.isCancelled }
                }
            }.value
            switch result {
            case .success(let folder): done = tickets.count; file = folder
            case .failure(let e): if !(e is CancellationError) { error = e.localizedDescription }
            }
        }
    }

    /// The design, upright and in the shape of a Wallet pass.
    private func background() async -> Data? {
        isWorking = true; error = nil
        defer { isWorking = false }
        guard let art = await RenderService.shared.artwork(item.key(width: CardGeometry.standardWidth)) else { return nil }
        let result = await RenderService.shared.run { Result { try Exporter.encode(PassArtwork.background(for: art), as: .png) } }
        if case .failure(let e) = result { error = e.localizedDescription }
        return try? result?.get()
    }

    private var pictureName: String { "\(item.name.replacingOccurrences(of: "/", with: "-")) Wallet Background.png" }

    private func sendPicture() {
        Task {
            guard let data = await background() else { return }
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appendingPathComponent(pictureName)
                try data.write(to: url)
                airDrop(url)
            } catch { self.error = error.localizedDescription }
        }
    }

    private func savePicture() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = pictureName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            guard let data = await background() else { return }
            do { try data.write(to: url, options: .atomic) } catch { self.error = error.localizedDescription }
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

    /// Opens the pass in macOS's own viewer. Its Add button saves the pass to Wallet through iCloud.
    private func addToWallet(_ url: URL) {
        guard NSWorkspace.shared.urlForApplication(toOpen: url) != nil, NSWorkspace.shared.open(url) else {
            error = "This Mac can't open Wallet passes. Email the card to yourself and open it on your iPhone."
            return
        }
    }

    private func airDrop(_ url: URL) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [url]) else {
            error = "AirDrop isn't available on this Mac right now. \(signs ? "Email the pass to yourself instead." : "Use Save Picture and email it to yourself instead.")"
            return
        }
        service.perform(withItems: [url])
    }
}

struct PassFace: View {
    var item: CardItem
    var pass: WalletPass
    var poster: CGImage?
    /// Square corners and a real code, for saving as a picture.
    var isPicture = false

    /// Header first, then the details along the bottom.
    private var shown: [WalletPass.Field] {
        if pass.link != nil { return [.init(label: "", value: ""), .init(label: "Link", value: pass.linkTitle ?? "")] }
        guard let e = pass.event else { return Array(pass.fields.prefix(5)) }
        var day = Date.FormatStyle.dateTime.month(.abbreviated).day().year(), time = Date.FormatStyle.dateTime.hour().minute()
        let zone = TimeZone(identifier: e.timeZone) ?? .current
        day.timeZone = zone; time.timeZone = zone
        let personal = [("Seat", pass.ticket?.seat ?? ""), ("Name", pass.ticket?.holder ?? "")].filter { !$0.1.isEmpty }
        let rows = [("Date", e.start.formatted(day)), ("Event", e.name), ("Venue", e.venue)] + (personal.count < 2 ? [("Starts", e.start.formatted(time))] : []) + personal
        return rows.map { .init(label: $0.0, value: $0.1) }
    }

    var body: some View {
        // 358 × 448 points, the artwork size in Apple's guidelines.
        let w: CGFloat = 268, h = w * 448 / 358
        ZStack(alignment: .topLeading) {
            if let poster {
                Image(decorative: poster, scale: 1).resizable().scaledToFill().frame(width: w, height: h).clipped()
            } else {
                CardFace(item: item, width: h * CGFloat(CardGeometry.aspect)).rotationEffect(.degrees(90)).frame(width: w, height: h)
            }
            LinearGradient(colors: [.black.opacity(0.45), .clear, .clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading) {
                HStack(alignment: .top) {
                    Text(pass.event == nil ? pass.logoText : pass.organization).font(.headline)
                    Spacer()
                    if let f = shown.first { field(f, .trailing) }
                }
                Spacer()
                if pass.event != nil, !isPicture {
                    // A placeholder pattern: real codes are made with the tickets.
                    Image(systemName: "qrcode").resizable().frame(width: 64, height: 64).foregroundStyle(.black).padding(8)
                        .background(.white, in: .rect(cornerRadius: 8)).frame(maxWidth: .infinity).padding(.bottom, 10)
                        .accessibilityHidden(true)
                }
                if pass.event == nil || isPicture, let code = Self.code(pass) {
                    let k = min(160 / CGFloat(code.width), 80 / CGFloat(code.height)), size = CGSize(width: CGFloat(code.width) * k, height: CGFloat(code.height) * k)
                    Image(decorative: code, scale: 1).interpolation(.none).resizable().frame(width: size.width, height: size.height).padding(8)
                        .background(.white, in: .rect(cornerRadius: 8)).frame(maxWidth: .infinity).padding(.bottom, 10)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: pass.link != nil ? 1 : pass.event == nil ? 4 : 2), alignment: .leading, spacing: 8) {
                    ForEach(shown.dropFirst()) { field($0, .leading) }
                }
            }
            .foregroundStyle(.white).padding(16)
        }
        .frame(width: w, height: h)
        .clipShape(.rect(cornerRadius: isPicture ? 0 : 14, style: .continuous))
        .shadow(color: .black.opacity(isPicture ? 0 : 0.4), radius: 16, y: 10)
        .accessibilityElement(children: .combine)
    }

    /// The pass's real code, or nil when it has none or holds something that mustn't be in one.
    static func code(_ pass: WalletPass) -> CGImage? {
        guard !pass.barcodeMessage.isEmpty, !PaymentGuard.containsCardNumber(pass.barcodeMessage) else { return nil }
        let data = Data(pass.barcodeMessage.utf8)
        let image: CIImage?
        switch pass.barcodeFormat {
        case .none: return nil
        case .qr:
            let f = CIFilter.qrCodeGenerator()
            f.message = data; f.correctionLevel = "M"
            image = f.outputImage
        case .aztec:
            let f = CIFilter.aztecCodeGenerator()
            f.message = data
            image = f.outputImage
        case .pdf417:
            let f = CIFilter.pdf417BarcodeGenerator()
            f.message = data
            image = f.outputImage
        case .code128:
            guard pass.barcodeMessage.allSatisfy(\.isASCII) else { return nil }
            let f = CIFilter.code128BarcodeGenerator()
            f.message = data
            image = f.outputImage
        }
        return image.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }

    /// Draws the ticket about 1072 × 1342 pixels.
    @MainActor static func picture(of ticket: WalletPass, on art: CGImage, item: CardItem) throws -> CGImage {
        let r = ImageRenderer(content: PassFace(item: item, pass: ticket, poster: art, isPicture: true))
        r.scale = 4
        r.isOpaque = true
        guard let image = r.cgImage else { throw Exporter.Failure() }
        return image
    }

    /// Call this off the main thread. SwiftUI only draws on the main one, so the window stays usable between tickets.
    nonisolated static func jpeg(of ticket: WalletPass, on art: CGImage, item: CardItem) throws -> Data {
        let image = try DispatchQueue.main.sync { try MainActor.assumeIsolated { try picture(of: ticket, on: art, item: item) } }
        return try Exporter.encode(image, as: .jpeg)
    }

    private func field(_ f: WalletPass.Field, _ a: HorizontalAlignment) -> some View {
        VStack(alignment: a, spacing: 1) {
            Text(f.label.uppercased()).font(.system(size: 9, weight: .semibold)).opacity(0.8)
            Text(f.value).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
}
