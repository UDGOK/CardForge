import Foundation
import Testing
@testable import CardForgeCore

@Suite struct TicketTests {
    // 2027-03-20 01:00 UTC is 8 PM the evening before in Chicago, during daylight saving time.
    let start = Date(timeIntervalSince1970: 1_805_504_400)

    func pass() -> WalletPass {
        WalletPass(organization: "Night Owl Presents", summary: "Concert ticket",
                   event: EventDetails(name: "The Long Way Home", performers: "Mara Vale, , Low Tide", venue: "Union Hall", start: start, end: start.addingTimeInterval(3 * 3600), timeZone: "America/Chicago"))
    }

    func json(_ p: WalletPass) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: p.json(passType: "pass.x", team: "T")) as? [String: Any])
    }

    @Test func ticketCarriesBothStylesAndItsCode() throws {
        let t = Ticket(number: 7, holder: "Ana Ruiz", seat: "Row C 12")
        let o = try json(pass().ticket(t))
        #expect(o["serialNumber"] as? String == t.code)
        let codes = try #require(o["barcodes"] as? [[String: String]])
        #expect(codes.first?["message"] == t.code && codes.first?["format"] == "PKBarcodeFormatQR")
        #expect(o["storeCard"] == nil)
        let poster = try #require(o["posterGeneric"] as? [String: Any]), classic = try #require(o["eventTicket"] as? [String: Any])
        #expect((poster["primaryFields"] as? [Any])?.count == 4)
        #expect((classic["primaryFields"] as? [[String: Any]])?.first?["value"] as? String == "The Long Way Home")
        #expect((classic["auxiliaryFields"] as? [[String: Any]])?.map { $0["value"] as? String } == ["Row C 12", "Ana Ruiz"])
        let tags = try #require(o["semantics"] as? [String: Any])
        #expect(tags["performerNames"] as? [String] == ["Mara Vale", "Low Tide"])
    }

    @Test func fieldKeysAreUniqueWithinEachStyle() throws {
        var p = pass(); p.fields = [.init(label: "Doors", value: "7 PM"), .init(label: "Age", value: "21+")]
        let o = try json(p.ticket(Ticket(number: 1, holder: "A", seat: "B")))
        for style in ["posterGeneric", "eventTicket"] {
            let groups = try #require(o[style] as? [String: [[String: Any]]])
            let keys = groups.values.flatMap { $0 }.compactMap { $0["key"] as? String }
            #expect(Set(keys).count == keys.count)
        }
    }

    @Test func datesUseTheVenuesTimeZone() throws {
        let o = try json(pass())
        #expect(o["relevantDate"] as? String == "2027-03-19T20:00:00-05:00")
        #expect(o["expirationDate"] as? String == "2027-03-20T05:00:00-05:00")
    }

    @Test func movingAShowKeepsItsLength() {
        let start = Date(timeIntervalSinceReferenceDate: 827_197_200)
        var e = EventDetails(start: start, end: start + 10_800)
        e.move(to: start + 86_400)
        #expect(e.start == start + 86_400)
        #expect(e.end == start + 97_200)
    }

    @Test func eventProblemsAreExplained() {
        var p = pass()
        p.event?.name = " "; p.event?.venue = ""; p.event?.end = start
        #expect(p.problems() == [.missingEventName, .missingVenue, .endsBeforeStart])
        #expect(pass().problems().isEmpty)
        #expect(pass().ticket(Ticket(number: 1, holder: "4111 1111 1111 1111")).problems() == [.looksLikePaymentCard])
    }

    @Test func codesAreUniqueAndReadable() {
        let all = Ticket.generalAdmission(20_000).map(\.code)
        #expect(Set(all).count == all.count)
        #expect(all.allSatisfy { $0.count == 19 && !$0.contains { "01IO".contains($0) } })
        #expect(Ticket.generalAdmission(0).isEmpty)
    }

    @Test func guestListsParse() {
        let g = Ticket.guests("Ana Ruiz, Row C, 12\r\n\n  Ben Okafor  \nCy\tBalcony 4\n")
        #expect(g.map(\.holder) == ["Ana Ruiz", "Ben Okafor", "Cy"])
        #expect(g.map(\.seat) == ["Row C, 12", "", "Balcony 4"])
        #expect(g.map(\.number) == [1, 2, 3])
    }

    @Test func fileNamesAndDoorListAreSafe() {
        #expect(Ticket(number: 3, holder: "../a/b").fileName == "Ticket 0003 ..-a-b.pkpass")
        let csv = Ticket.doorList([Ticket(number: 1, holder: "=SUM(1)", seat: "The \"Pit\"", code: "X")])
        #expect(csv == "\"Ticket\",\"Code\",\"Name\",\"Seat\"\r\n\"1\",\"X\",\"'=SUM(1)\",\"The \"\"Pit\"\"\"\r\n")
    }

    @Test func batchWritesEveryTicketAndNeverOverwrites() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let tickets = Ticket.generalAdmission(12), images = WalletTests.images(isEvent: true)
        var count = 0
        func write(cancel: @escaping () -> Bool = { false }) throws -> URL {
            try TicketBatch.write(tickets, for: pass(), images: images, signer: StubSigner(), named: "A/B Tickets", in: dir, progress: { count = $0 }, isCancelled: cancel)
        }
        let a = try write(), b = try write()
        #expect(count == 12)
        #expect(a.lastPathComponent == "A-B Tickets" && b.lastPathComponent == "A-B Tickets 2")
        let names = try FileManager.default.contentsOfDirectory(atPath: a.path)
        #expect(names.count { $0.hasSuffix(".pkpass") } == 12 && names.contains("Door List.csv"))
        let list = try String(contentsOf: a.appendingPathComponent("Door List.csv"), encoding: .utf8)
        #expect(tickets.allSatisfy { list.contains($0.code) })
        #expect(throws: CancellationError.self) { try write(cancel: { count >= 3 }) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).count == 2)
    }

    @Test func eventPackageNeedsEventImages() throws {
        let p = pass().ticket(Ticket(number: 1))
        #expect(throws: WalletPass.Problem.missingImage("background@2x.png")) { try PassPackager.package(p, images: WalletTests.images(isEvent: false), signer: StubSigner()) }
        _ = try PassPackager.package(p, images: WalletTests.images(isEvent: true), signer: StubSigner())
    }
}
