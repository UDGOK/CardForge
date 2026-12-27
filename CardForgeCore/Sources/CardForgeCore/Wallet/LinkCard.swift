import Foundation

extension WalletPass {
    /// Reads a web address as people type it. Only http and https are accepted, since anyone may scan the card.
    public static func webAddress(_ text: String) -> URL? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, !typed.contains(where: \.isWhitespace) else { return nil }
        // "example.com:8080" has a colon but no scheme, so look for "://".
        let full = typed.contains("://") ? typed : "https://" + typed
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.user == nil, url.password == nil, let host = url.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".")
        else { return nil }
        // Barcodes are written in Latin-1, so anything else has to be percent-encoded already.
        return url.absoluteString.allSatisfy(\.isASCII) ? url : nil
    }

    /// A card whose code opens a link when scanned. The link is also on the back, where its owner can tap it.
    public static func linkCard(to address: String, title: String, name: String, serial: String = UUID().uuidString) throws -> WalletPass {
        guard let url = webAddress(address) else { throw Problem.badLink }
        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let site = url.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? ""
        let shown = clean(title).isEmpty ? site : clean(title)
        var pass = WalletPass(organization: clean(name).isEmpty ? site : clean(name), summary: "Link to \(shown)", serial: serial,
                              barcodeFormat: .qr, barcodeMessage: url.absoluteString)
        pass.logoText = pass.organization
        pass.link = url
        pass.linkTitle = shown
        return pass
    }

    func addLink(_ url: URL, to root: inout [String: Any]) {
        var safe = url.absoluteString
        for (raw, escaped) in [("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"), ("'", "&#39;")] {
            safe = safe.replacingOccurrences(of: raw, with: escaped)
        }
        let front: [String: Any] = ["key": "title", "label": "LINK", "value": linkTitle ?? url.absoluteString]
        let back: [String: Any] = ["key": "link", "label": "Open link", "value": url.absoluteString, "attributedValue": "<a href=\"\(safe)\">\(safe)</a>"]
        root["posterGeneric"] = ["primaryFields": [front], "backFields": [back]]
        root["storeCard"] = ["secondaryFields": [front], "backFields": [back]]
    }
}
