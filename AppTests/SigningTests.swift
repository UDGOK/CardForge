import CardForgeCore
import Foundation
import Security
import Testing
@testable import CardForge

/// Signs with a throwaway certificate shaped like Apple's, then has `openssl`
/// and `unzip`, which share no code with CardForge, check the result.
/// This proves the file is well formed. Only a real Pass Type ID certificate
/// makes a pass that Wallet accepts.
@Suite(.serialized) struct SigningTests {
    @discardableResult
    static func openssl(_ s: Scratch, _ arguments: String...) throws -> (status: Int32, text: String) {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        p.arguments = arguments
        p.currentDirectoryURL = s.url
        p.standardOutput = pipe
        p.standardError = pipe
        try p.run()
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }

    static func identity(_ s: Scratch, uid: String) throws -> (SecIdentity, SecCertificate) {
        _ = try s.file("ext.cnf", Data("basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,digitalSignature\n".utf8))
        _ = try s.file("leaf.cnf", Data("basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature\n".utf8))
        try openssl(s, "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.csr", "-subj", "/CN=CardForge Test CA")
        try openssl(s, "x509", "-req", "-in", "ca.csr", "-signkey", "ca.key", "-days", "30", "-sha256", "-extfile", "ext.cnf", "-out", "ca.pem")
        try openssl(s, "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", "leaf.key", "-out", "leaf.csr", "-subj", "/UID=\(uid)/CN=Pass Type ID: \(uid)/OU=TESTTEAM01/O=CardForge Tests/C=US")
        try openssl(s, "x509", "-req", "-in", "leaf.csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial", "-days", "30", "-sha256", "-extfile", "leaf.cnf", "-out", "leaf.pem")
        try openssl(s, "x509", "-in", "ca.pem", "-outform", "DER", "-out", "ca.der")
        let made = try openssl(s, "pkcs12", "-export", "-inkey", "leaf.key", "-in", "leaf.pem", "-out", "id.p12", "-passout", "pass:test")
        #expect(made.status == 0, "\(made.text)")
        // A private keychain, so the test never touches the user's own.
        var keychain: SecKeychain?
        #expect(SecKeychainCreate(s.url.appendingPathComponent("test.keychain").path, 4, "test", false, nil, &keychain) == errSecSuccess)
        var items: CFArray?
        let options: [CFString: Any] = [kSecImportExportPassphrase: "test", kSecImportExportKeychain: keychain!]
        let status = SecPKCS12Import(try Data(contentsOf: s.url.appendingPathComponent("id.p12")) as CFData, options as CFDictionary, &items)
        #expect(status == errSecSuccess, "import \(status)")
        let first = try #require((items as? [[CFString: Any]])?.first)
        let identity = first[kSecImportItemIdentity] as! SecIdentity
        let ca = try #require(SecCertificateCreateWithData(nil, try Data(contentsOf: s.url.appendingPathComponent("ca.der")) as CFData))
        return (identity, ca)
    }

    @Test func signedPassPassesIndependentChecks() throws {
        let s = try Scratch()
        let (identity, ca) = try Self.identity(s, uid: "pass.app.cardforge.test")
        let signer = try KeychainPassSigner(identity, intermediate: ca)
        #expect(signer.identity.passType == "pass.app.cardforge.test")
        #expect(signer.identity.team == "TESTTEAM01")
        #expect(try #require(signer.identity.expires) > Date())

        let art = CardRenderer.render(Catalog.designs[0].design, width: 1536, rasterizer: PlatformRasterizer(assets: nil)).cgImage()
        let pass = WalletPass(organization: "CardForge", summary: "Test card")
        let data = try PassPackager.package(pass, images: PassArtwork.images(for: art), signer: signer)
        _ = try s.file("card.pkpass", data)

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-q", "card.pkpass", "-d", "out"]
        unzip.currentDirectoryURL = s.url
        try unzip.run(); unzip.waitUntilExit()
        #expect(unzip.terminationStatus == 0)

        let good = try Self.openssl(s, "smime", "-verify", "-inform", "DER", "-in", "out/signature", "-content", "out/manifest.json", "-CAfile", "ca.pem", "-purpose", "any", "-out", "checked.json")
        #expect(good.status == 0, "\(good.text)")

        let manifest = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: s.url.appendingPathComponent("out/manifest.json"))) as? [String: String])
        #expect(manifest["pass.json"] != nil && manifest["icon@2x.png"] != nil && manifest["artwork@3x.png"] != nil)
        for (name, hash) in manifest {
            #expect(try Self.openssl(s, "sha1", "out/\(name)").text.contains(hash), "\(name)")
        }

        // Any later change must break the signature.
        try Data("{}".utf8).write(to: s.url.appendingPathComponent("out/manifest.json"))
        let bad = try Self.openssl(s, "smime", "-verify", "-inform", "DER", "-in", "out/signature", "-content", "out/manifest.json", "-CAfile", "ca.pem", "-purpose", "any", "-out", "checked.json")
        #expect(bad.status != 0)
    }

    @Test func eventTicketsAreSignedOneByOne() throws {
        let s = try Scratch()
        let (identity, ca) = try Self.identity(s, uid: "pass.app.cardforge.test")
        let start = Date().addingTimeInterval(86_400)
        let pass = WalletPass(organization: "Night Owl Presents", summary: "Concert ticket",
                              event: EventDetails(name: "The Long Way Home", venue: "Union Hall", start: start, end: start.addingTimeInterval(7200)))
        let images = try PassArtwork.images(for: solid(800, 1200, 0.5, 0.1, 0.6), isPoster: true, isEvent: true)
        #expect(images["artwork@3x.png"] != nil && images["background@2x.png"] != nil && images["strip@2x.png"] == nil)
        let folder = try TicketBatch.write(Ticket.guests("Ana, C 12\nBen, C 13"), for: pass, images: images, signer: KeychainPassSigner(identity, intermediate: ca), named: "Tickets", in: s.url)
        for (i, name) in ["Ticket 0001 Ana.pkpass", "Ticket 0002 Ben.pkpass"].enumerated() {
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            unzip.arguments = ["-q", folder.appendingPathComponent(name).path, "-d", "t\(i)"]
            unzip.currentDirectoryURL = s.url
            try unzip.run(); unzip.waitUntilExit()
            let r = try Self.openssl(s, "smime", "-verify", "-inform", "DER", "-in", "t\(i)/signature", "-content", "t\(i)/manifest.json", "-CAfile", "ca.pem", "-purpose", "any", "-out", "ok.json")
            #expect(r.status == 0, "\(r.text)")
        }
    }

    @Test func otherCertificatesAreRefused() throws {
        let s = try Scratch()
        let (identity, ca) = try Self.identity(s, uid: "someone")
        #expect(throws: KeychainPassSigner.Failure.self) { try KeychainPassSigner(identity, intermediate: ca) }
    }
}
