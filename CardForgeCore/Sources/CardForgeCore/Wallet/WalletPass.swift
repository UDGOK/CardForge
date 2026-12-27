import Foundation

/// The user's own, non-payment Wallet pass.
///
/// iOS 27 and later show the full artwork through the `posterGeneric` style.
/// Earlier systems fall back to a store card with the artwork as its strip.
public struct WalletPass: Codable, Hashable, Sendable {
    public struct Field: Codable, Hashable, Sendable, Identifiable {
        public var id = UUID()
        public var label: String
        public var value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }

        private enum CodingKeys: String, CodingKey { case label, value }
    }

    public enum BarcodeFormat: String, Codable, CaseIterable, Sendable {
        case none
        case qr = "PKBarcodeFormatQR"
        case pdf417 = "PKBarcodeFormatPDF417"
        case aztec = "PKBarcodeFormatAztec"
        case code128 = "PKBarcodeFormatCode128"

        public var title: String {
            switch self {
            case .none: "None"
            case .qr: "QR"
            case .pdf417: "PDF417"
            case .aztec: "Aztec"
            case .code128: "Code 128"
            }
        }
    }

    public var organization: String
    public var summary: String
    public var logoText: String
    public var serial: String
    public var fields: [Field]
    public var barcodeFormat: BarcodeFormat
    public var barcodeMessage: String
    public var foreground: ColorValue
    public var background: ColorValue
    /// Set for event tickets.
    public var event: EventDetails?
    public internal(set) var ticket: Ticket?
    /// Set for link cards.
    public internal(set) var link: URL?
    public internal(set) var linkTitle: String?

    public init(
        organization: String, summary: String, logoText: String = "", serial: String = UUID().uuidString, fields: [Field] = [],
        barcodeFormat: BarcodeFormat = .none, barcodeMessage: String = "",
        foreground: ColorValue = ColorValue(0xFFFFFF), background: ColorValue = ColorValue(0x111113),
        event: EventDetails? = nil
    ) {
        self.event = event
        self.organization = organization
        self.summary = summary
        self.logoText = logoText
        self.serial = serial
        self.fields = fields
        self.barcodeFormat = barcodeFormat
        self.barcodeMessage = barcodeMessage
        self.foreground = foreground
        self.background = background
    }

    public enum Problem: Error, Equatable, Sendable, LocalizedError {
        case missingOrganization, missingDescription, missingSerial, missingBarcodeMessage
        case looksLikePaymentCard
        case missingEventName, missingVenue, endsBeforeStart
        case badLink
        case badIdentifier(String)
        case missingImage(String)

        public var errorDescription: String? {
            switch self {
            case .missingOrganization: "Enter an organization name. Wallet requires one."
            case .missingDescription: "Enter a description. VoiceOver reads it aloud."
            case .missingSerial: "The pass needs a serial number."
            case .missingBarcodeMessage: "Enter the text the barcode should contain, or turn the barcode off."
            case .looksLikePaymentCard: "One of the fields looks like a payment card number. CardForge doesn't put payment details in passes. Remove it to continue."
            case .missingEventName: "Enter the name of the event."
            case .missingVenue: "Enter the venue."
            case .endsBeforeStart: "The event ends before it starts."
            case .badLink: "Enter a web address, such as example.com/tickets."
            case .badIdentifier(let id): "“\(id)” isn't a pass type identifier. It should begin with “pass.”"
            case .missingImage(let name): "The pass is missing \(name)."
            }
        }
    }

    public func problems() -> [Problem] {
        var out: [Problem] = []
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if blank(organization) { out.append(.missingOrganization) }
        if blank(summary) { out.append(.missingDescription) }
        if blank(serial) { out.append(.missingSerial) }
        if barcodeFormat != .none, blank(barcodeMessage) { out.append(.missingBarcodeMessage) }
        if let e = event {
            if blank(e.name) { out.append(.missingEventName) }
            if blank(e.venue) { out.append(.missingVenue) }
            if e.end <= e.start { out.append(.endsBeforeStart) }
        }
        let texts = fields.flatMap { [$0.label, $0.value] } + [barcodeMessage, logoText, summary, organization]
            + [event?.name, event?.venue, event?.performers, ticket?.holder, ticket?.seat, linkTitle].compactMap { $0 }
        if texts.contains(where: PaymentGuard.containsCardNumber) { out.append(.looksLikePaymentCard) }
        return out
    }

    /// The pass.json file.
    public func json(passType: String, team: String) throws -> Data {
        func rgb(_ c: ColorValue) -> String {
            "rgb(\(Int((c.r * 255).rounded())), \(Int((c.g * 255).rounded())), \(Int((c.b * 255).rounded())))"
        }
        let dicts = fields.enumerated().map { i, f in ["key": "field\(i)", "label": f.label, "value": f.value] }
        var poster: [String: Any] = [:], store: [String: Any] = [:]
        if let first = dicts.first {
            poster["headerFields"] = [first]
            store["headerFields"] = [first]
        }
        let rest = Array(dicts.dropFirst())
        if !rest.isEmpty {
            poster["primaryFields"] = Array(rest.prefix(4))
            store["secondaryFields"] = Array(rest.prefix(4))
        }
        if rest.count > 4 {
            poster["backFields"] = Array(rest.dropFirst(4))
            store["backFields"] = Array(rest.dropFirst(4))
        }
        var root: [String: Any] = [
            "formatVersion": 1, "passTypeIdentifier": passType, "teamIdentifier": team, "serialNumber": serial,
            "organizationName": organization, "description": summary,
            "foregroundColor": rgb(foreground), "labelColor": rgb(foreground), "backgroundColor": rgb(background),
        ]
        if let event {
            addEvent(event, to: &root)
        } else if let link {
            addLink(link, to: &root)
        } else {
            root["posterGeneric"] = poster
            root["storeCard"] = store
        }
        if !logoText.isEmpty { root["logoText"] = logoText }
        if barcodeFormat != .none {
            root["barcodes"] = [["format": barcodeFormat.rawValue, "message": barcodeMessage, "messageEncoding": "iso-8859-1"]]
        }
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes])
    }
}

/// Refuses anything resembling a payment card number.
public enum PaymentGuard {
    public static func containsCardNumber(_ text: String) -> Bool {
        var run: [Int] = []
        func isCard(_ d: [Int]) -> Bool {
            guard d.count >= 13, Set(d).count > 1 else { return false }
            for n in 13...19 where n <= d.count {
                for s in 0...(d.count - n) where luhn(d[s..<s + n]) && plausible(d[s..<s + n]) { return true }
            }
            return false
        }
        for ch in text {
            if let v = ch.wholeNumberValue { run.append(v) } else if ch == " " || ch == "-" { continue } else {
                if isCard(run) { return true }
                run = []
            }
        }
        return isCard(run)
    }

    /// Issuer prefixes and their real lengths, to keep membership numbers from matching.
    private static func plausible(_ d: ArraySlice<Int>) -> Bool {
        let a = Array(d)
        let two = a[0] * 10 + a[1]
        switch a.count {
        case 15: return two == 34 || two == 37
        case 16: return a[0] == 4 || (51...55).contains(two) || (22...27).contains(two) || two == 60 || two == 65 || two == 35 || two == 62
        case 13, 19: return a[0] == 4 || (a.count == 19 && two == 62)
        case 14: return two == 30 || two == 36 || two == 38
        default: return false
        }
    }

    private static func luhn(_ d: ArraySlice<Int>) -> Bool {
        var sum = 0
        for (i, v) in d.reversed().enumerated() {
            let x = i % 2 == 1 ? v * 2 : v
            sum += x > 9 ? x - 9 : x
        }
        return sum % 10 == 0
    }
}

public struct SigningIdentityInfo: Hashable, Sendable {
    public var passType: String
    public var team: String
    public var name: String
    public var expires: Date?

    public init(passType: String, team: String, name: String, expires: Date? = nil) {
        self.passType = passType
        self.team = team
        self.name = name
        self.expires = expires
    }
}

/// Produces a detached CMS signature over the manifest.
public protocol PassSigning: Sendable {
    var identity: SigningIdentityInfo { get }
    func sign(manifest: Data) throws -> Data
}

public enum PassPackager {
    /// Point sizes from the Human Interface Guidelines. Images ship at 2x and 3x.
    public enum ImageRole: String, CaseIterable, Sendable {
        case icon, logo, primaryLogo, strip, artwork, background, thumbnail

        public var points: (width: Int, height: Int) {
            switch self {
            case .icon: (38, 38)
            case .logo: (50, 50)
            case .primaryLogo: (30, 30)
            case .strip: (375, 144)
            case .artwork: (358, 448)
            case .background: (343, 503)
            case .thumbnail: (90, 90)
            }
        }

        /// Store cards show a strip. Classic event tickets show a blurred background and a thumbnail.
        public static func needed(isEvent: Bool) -> [ImageRole] {
            [.icon, .logo, .primaryLogo, .artwork] + (isEvent ? [.background, .thumbnail] : [.strip])
        }

        public func fileName(scale: Int) -> String { scale == 1 ? "\(rawValue).png" : "\(rawValue)@\(scale)x.png" }
    }

    /// `images` maps file names to PNG data.
    public static func package(_ pass: WalletPass, images: [String: Data], signer: any PassSigning) throws -> Data {
        if let problem = pass.problems().first { throw problem }
        let id = signer.identity
        guard id.passType.hasPrefix("pass."), id.passType.count > 5 else { throw WalletPass.Problem.badIdentifier(id.passType) }
        for role in ImageRole.needed(isEvent: pass.event != nil) where images[role.fileName(scale: 2)] == nil {
            throw WalletPass.Problem.missingImage(role.fileName(scale: 2))
        }
        var files = images
        files["pass.json"] = try pass.json(passType: id.passType, team: id.team)
        let manifest = try manifest(for: files)
        files["manifest.json"] = manifest
        files["signature"] = try signer.sign(manifest: manifest)
        var zip = ZipArchive()
        for name in files.keys.sorted() { zip.add(name, Array(files[name]!)) }
        return zip.finalized()
    }

    static func manifest(for files: [String: Data]) throws -> Data {
        try JSONSerialization.data(withJSONObject: files.mapValues { SHA1.hexDigest(Array($0)) }, options: [.sortedKeys, .prettyPrinted])
    }
}
