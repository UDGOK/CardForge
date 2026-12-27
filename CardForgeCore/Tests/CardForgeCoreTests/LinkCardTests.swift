import Foundation
import Testing
@testable import CardForgeCore

@Suite struct LinkCardTests {
    @Test(arguments: [("example.com", "https://example.com"), (" https://example.com/a?b=1&c=2 ", "https://example.com/a?b=1&c=2"),
                      ("http://shop.example.com", "http://shop.example.com"), ("example.com:8080/x", "https://example.com:8080/x")])
    func readsAddressesAsTyped(_ typed: String, _ url: String) {
        #expect(WalletPass.webAddress(typed)?.absoluteString == url)
    }

    @Test(arguments: ["", "hello", "two words.com", "javascript://example.com/%0aalert(1)", "file:///etc/passwd", "ftp://example.com", "https://me:secret@example.com", "https://"])
    func refusesAnythingElse(_ typed: String) {
        #expect(WalletPass.webAddress(typed) == nil)
        #expect(throws: WalletPass.Problem.badLink) { try WalletPass.linkCard(to: typed, title: "", name: "") }
    }

    @Test func linkIsInTheCodeAndOnTheBack() throws {
        let pass = try WalletPass.linkCard(to: "example.com/show?a=1&b='2'", title: "Get tickets", name: "Night Owl")
        #expect(pass.problems().isEmpty)
        let root = try #require(try JSONSerialization.jsonObject(with: pass.json(passType: "pass.test", team: "TEAM")) as? [String: Any])
        let url = try #require(pass.link).absoluteString
        #expect((root["barcodes"] as? [[String: Any]])?.first?["message"] as? String == url)
        for style in ["posterGeneric", "storeCard"] {
            let back = try #require(((root[style] as? [String: Any])?["backFields"] as? [[String: Any]])?.first)
            #expect(back["value"] as? String == url)
            let html = try #require(back["attributedValue"] as? String)
            #expect(html.hasPrefix("<a href=\"https://example.com/show?a=1&amp;b="))
            #expect(!html.contains("'"))
        }
        #expect(root["organizationName"] as? String == "Night Owl")
    }

    @Test func blankDetailsUseTheSiteName() throws {
        let pass = try WalletPass.linkCard(to: "www.example.com/x", title: " ", name: "")
        #expect(pass.organization == "example.com")
        #expect(pass.linkTitle == "example.com")
    }

    /// Shows saved by version 1.0 have no link keys.
    @Test func olderSavedPassesStillOpen() throws {
        let old = #"{"organization":"Night Owl","summary":"","logoText":"","serial":"1","fields":[],"barcodeFormat":"none","barcodeMessage":"","foreground":{"r":1,"g":1,"b":1},"background":{"r":0,"g":0,"b":0}}"#
        #expect(try JSONDecoder().decode(WalletPass.self, from: Data(old.utf8)).organization == "Night Owl")
    }
}
