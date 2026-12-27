import Foundation

/// A concert, show or other event the user is issuing tickets for.
public struct EventDetails: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case live = "PKEventTypeLivePerformance"
        case movie = "PKEventTypeMovie"
        case sports = "PKEventTypeSports"
        case conference = "PKEventTypeConference"
        case workshop = "PKEventTypeWorkshop"
        case social = "PKEventTypeSocialGathering"
        case other = "PKEventTypeGeneric"

        public var title: String {
            switch self {
            case .live: "Concert or show"
            case .movie: "Movie"
            case .sports: "Sports"
            case .conference: "Conference"
            case .workshop: "Workshop"
            case .social: "Party"
            case .other: "Other"
            }
        }
    }

    public var id: UUID
    public var name: String
    public var kind: Kind
    /// Separated by commas, headliner first.
    public var performers: String
    public var venue: String
    public var start: Date
    public var end: Date
    public var timeZone: String

    public init(id: UUID = UUID(), name: String = "", kind: Kind = .live, performers: String = "", venue: String = "", start: Date, end: Date,
                timeZone: String = TimeZone.current.identifier) {
        self.id = id
        self.name = name
        self.kind = kind
        self.performers = performers
        self.venue = venue
        self.start = start
        self.end = end
        self.timeZone = timeZone
    }

    public var performerNames: [String] {
        performers.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Moves the show, keeping its length.
    public mutating func move(to newStart: Date) {
        end += newStart.timeIntervalSince(start)
        start = newStart
    }

    /// Late shows run over, so tickets stay current for a while after the end.
    public var expires: Date { end.addingTimeInterval(6 * 3600) }

    func timestamp(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(identifier: timeZone) ?? .current
        return f.string(from: d)
    }
}

/// One admission. The code is what the door scans.
public struct Ticket: Codable, Hashable, Sendable {
    public var number: Int
    public var holder: String
    public var seat: String
    public var code: String

    public init(number: Int, holder: String = "", seat: String = "", code: String = Ticket.newCode()) {
        self.number = number
        self.holder = holder
        self.seat = seat
        self.code = code
    }

    /// 80 random bits, so a valid code can't be guessed from another ticket.
    /// The alphabet leaves out characters that are easily misread.
    public static func newCode() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var random = SystemRandomNumberGenerator()
        let c = (0..<16).map { _ in alphabet.randomElement(using: &random)! }
        return stride(from: 0, to: 16, by: 4).map { String(c[$0..<$0 + 4]) }.joined(separator: "-")
    }

    public static func generalAdmission(_ count: Int) -> [Ticket] { count < 1 ? [] : (1...count).map { Ticket(number: $0) } }

    /// One guest per line: `Name` or `Name, Seat`. Tabs work too, so rows can be pasted from a spreadsheet.
    public static func guests(_ text: String) -> [Ticket] {
        var out: [Ticket] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(maxSplits: 1, omittingEmptySubsequences: false) { $0 == "," || $0 == "\t" }
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.contains(where: { !$0.isEmpty }) else { continue }
            out.append(Ticket(number: out.count + 1, holder: parts[0], seat: parts.count > 1 ? parts[1] : ""))
        }
        return out
    }

    public var fileName: String {
        let safe = String(holder.map { "/:\\".contains($0) || $0.isNewline ? "-" : $0 }.prefix(60))
        let n = String(number), padded = String(repeating: "0", count: max(0, 4 - n.count)) + n
        return "Ticket \(padded)\(safe.isEmpty ? "" : " \(safe)").pkpass"
    }

    /// A spreadsheet of every code, for checking people in.
    public static func doorList(_ tickets: [Ticket]) -> String {
        func cell(_ s: String) -> String {
            // A leading apostrophe stops spreadsheets from running a name as a formula.
            let t = s.first.map { "=+-@".contains($0) } == true ? "'" + s : s
            return "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let rows = tickets.map { [String($0.number), $0.code, $0.holder, $0.seat].map(cell).joined(separator: ",") }
        return (["\"Ticket\",\"Code\",\"Name\",\"Seat\""] + rows).joined(separator: "\r\n") + "\r\n"
    }
}

extension WalletPass {
    /// The pass for one ticket. Its serial number is its code, so each is unique.
    public func ticket(_ t: Ticket) -> WalletPass {
        var p = self
        p.ticket = t
        p.serial = t.code
        if p.barcodeFormat == .none { p.barcodeFormat = .qr }
        p.barcodeMessage = t.code
        return p
    }

    /// Adds the event to pass.json: full artwork on iOS 27, a classic event ticket before that.
    func addEvent(_ e: EventDetails, to root: inout [String: Any]) {
        let start = e.timestamp(e.start)
        let day: [String: Any] = ["key": "day", "label": "DATE", "value": start, "dateStyle": "PKDateStyleMedium", "timeStyle": "PKDateStyleNone"]
        let time: [String: Any] = ["key": "time", "label": "STARTS", "value": start, "dateStyle": "PKDateStyleNone", "timeStyle": "PKDateStyleShort"]
        let name = ["key": "event", "label": "EVENT", "value": e.name]
        let venue = ["key": "venue", "label": "VENUE", "value": e.venue]
        var personal: [[String: Any]] = []
        if let t = ticket {
            if !t.seat.isEmpty { personal.append(["key": "seat", "label": "SEAT", "value": t.seat]) }
            if !t.holder.isEmpty { personal.append(["key": "holder", "label": "NAME", "value": t.holder]) }
        }
        var back: [[String: Any]] = fields.enumerated().map { i, f in ["key": "field\(i)", "label": f.label, "value": f.value] }
        if !e.performerNames.isEmpty { back.insert(["key": "performers", "label": "Performers", "value": e.performerNames.joined(separator: ", ")], at: 0) }
        if let t = ticket { back.append(["key": "code", "label": "Ticket code", "value": t.code]) }

        // Poster passes show at most four primary fields.
        let first: [[String: Any]] = [name, venue]
        let last = personal.count < 2 ? [time] + personal : personal
        root["posterGeneric"] = ["headerFields": [day], "primaryFields": first + last, "backFields": back]
        root["eventTicket"] = ["headerFields": [day], "primaryFields": [name], "secondaryFields": [venue, time], "auxiliaryFields": personal, "backFields": back]
        root["relevantDate"] = start
        root["relevantDates"] = [["startDate": start, "endDate": e.timestamp(e.end)]]
        root["expirationDate"] = e.timestamp(e.expires)
        root["groupingIdentifier"] = e.id.uuidString
        var tags: [String: Any] = ["eventName": e.name, "venueName": e.venue, "eventType": e.kind.rawValue, "eventStartDate": start, "eventEndDate": e.timestamp(e.end)]
        if !e.performerNames.isEmpty { tags["performerNames"] = e.performerNames }
        if let t = ticket, !t.seat.isEmpty { tags["seats"] = [["seatIdentifier": t.seat]] }
        root["semantics"] = tags
    }
}

/// Writes one file per ticket, with the door list, to a new folder.
public enum TicketBatch {
    public static func write(
        _ tickets: [Ticket], for pass: WalletPass, images: [String: Data], signer: any PassSigning, named name: String, in parent: URL,
        progress: (Int) -> Void = { _ in }, isCancelled: () -> Bool = { false }
    ) throws -> URL {
        try write(tickets, for: pass, as: "pkpass", named: name, in: parent, progress: progress, isCancelled: isCancelled) {
            try PassPackager.package($0, images: images, signer: signer)
        }
    }

    /// Writes whatever `make` returns for each ticket, such as a picture.
    public static func write(
        _ tickets: [Ticket], for pass: WalletPass, as type: String, named name: String, in parent: URL,
        progress: (Int) -> Void = { _ in }, isCancelled: () -> Bool = { false }, make: (WalletPass) throws -> Data
    ) throws -> URL {
        // Check every ticket before writing any.
        for t in tickets { if let p = pass.ticket(t).problems().first { throw p } }
        let files = FileManager.default
        let safe = String(name.map { "/:\\".contains($0) || $0.isNewline ? "-" : $0 }.prefix(80))
        var folder = parent.appendingPathComponent(safe, isDirectory: true), n = 2
        while files.fileExists(atPath: folder.path) {
            folder = parent.appendingPathComponent("\(safe) \(n)", isDirectory: true)
            n += 1
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            for (i, t) in tickets.enumerated() {
                if isCancelled() { throw CancellationError() }
                let file = folder.appendingPathComponent(t.fileName).deletingPathExtension().appendingPathExtension(type)
                try make(pass.ticket(t)).write(to: file, options: .atomic)
                progress(i + 1)
            }
            try Data(("\u{FEFF}" + Ticket.doorList(tickets)).utf8).write(to: folder.appendingPathComponent("Door List.csv"), options: .atomic)
        } catch {
            // Half a batch without its door list would only cause trouble. This folder is ours.
            try? files.removeItem(at: folder)
            throw error
        }
        return folder
    }
}
