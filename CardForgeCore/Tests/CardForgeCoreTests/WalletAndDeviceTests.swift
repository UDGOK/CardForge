import Foundation
import Testing
@testable import CardForgeCore

struct StubSigner: PassSigning {
    var identity = SigningIdentityInfo(passType: "pass.com.example.card", team: "ABCDE12345", name: "Test")
    func sign(manifest: Data) throws -> Data { Data("signed:".utf8) + Data(SHA1.hash(Array(manifest))) }
}

@Suite struct WalletTests {
    let images = WalletTests.images(isEvent: false)

    static func images(isEvent: Bool) -> [String: Data] {
        Dictionary(uniqueKeysWithValues: PassPackager.ImageRole.needed(isEvent: isEvent).enumerated().map { ($1.fileName(scale: 2), Data([UInt8($0)])) })
    }

    func pass() -> WalletPass {
        WalletPass(organization: "Example Club", summary: "Club card", serial: "1",
                   fields: (1...7).map { .init(label: "L\($0)", value: "V\($0)") }, barcodeFormat: .qr, barcodeMessage: "hello")
    }

    @Test func sha1Vectors() {
        #expect(SHA1.hexDigest([]) == "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        #expect(SHA1.hexDigest(Array("abc".utf8)) == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(SHA1.hexDigest(Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)) == "84983e441c3bd26ebaae4aa1f95129e5e54670f1")
        #expect(SHA1.hexDigest([UInt8](repeating: 0x61, count: 1_000)) == "291e9a6c66994949b57ba5e650361e98fc36b1ba")
    }

    @Test func crcVector() { #expect(CRC32.checksum(Array("123456789".utf8)) == 0xCBF4_3926) }

    @Test func jsonHasRequiredKeysAndBothStyles() throws {
        let o = try #require(JSONSerialization.jsonObject(with: pass().json(passType: "pass.x", team: "T")) as? [String: Any])
        for k in ["formatVersion", "passTypeIdentifier", "teamIdentifier", "serialNumber", "organizationName", "description"] { #expect(o[k] != nil) }
        let poster = try #require(o["posterGeneric"] as? [String: Any])
        #expect((poster["headerFields"] as? [Any])?.count == 1)
        #expect((poster["primaryFields"] as? [Any])?.count == 4)
        #expect((poster["backFields"] as? [Any])?.count == 2)
        #expect(o["storeCard"] != nil)
    }

    /// Checked with an independent unzip, then hash by hash against the manifest.
    @Test func packageOpensAndManifestMatches() throws {
        let data = try PassPackager.package(pass(), images: images, signer: StubSigner())
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appendingPathComponent("p.zip"))
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = ["-q", "p.zip", "-d", "out"]
        p.currentDirectoryURL = dir
        try p.run(); p.waitUntilExit()
        #expect(p.terminationStatus == 0)
        let out = dir.appendingPathComponent("out")
        let manifestData = try Data(contentsOf: out.appendingPathComponent("manifest.json"))
        let manifest = try #require(JSONSerialization.jsonObject(with: manifestData) as? [String: String])
        #expect(Set(manifest.keys) == Set(images.keys).union(["pass.json"]))
        for (name, hash) in manifest { #expect(SHA1.hexDigest(Array(try Data(contentsOf: out.appendingPathComponent(name)))) == hash) }
        #expect(try Data(contentsOf: out.appendingPathComponent("signature")) == StubSigner().sign(manifest: manifestData))
    }

    @Test func refusesIncompletePasses() {
        var p = pass(); p.organization = " "
        #expect(throws: WalletPass.Problem.missingOrganization) { try PassPackager.package(p, images: images, signer: StubSigner()) }
        #expect(throws: WalletPass.Problem.missingImage("icon@2x.png")) { try PassPackager.package(pass(), images: [:], signer: StubSigner()) }
        var s = StubSigner(); s.identity.passType = "com.example"
        #expect(throws: WalletPass.Problem.badIdentifier("com.example")) { try PassPackager.package(pass(), images: images, signer: s) }
    }

    @Test func refusesPaymentNumbers() {
        // Published test numbers.
        for n in ["4111 1111 1111 1111", "No. 5555-5555-5555-4444", "378282246310005"] { #expect(PaymentGuard.containsCardNumber(n)) }
        for n in ["Member 102035", "2026-12-26 18:00", "+1 (555) 010-9999", "0000000000000000", "4111111111111112"] { #expect(!PaymentGuard.containsCardNumber(n)) }
        var p = pass(); p.fields[0].value = "4111111111111111"
        #expect(p.problems() == [.looksLikePaymentCard])
    }
}

@Suite struct DeviceTests {
    // Shape follows devicectl's JSON output; identifiers are invented.
    let json = """
    {"info":{},"result":{"devices":[
     {"connectionProperties":{"transportType":"wired","pairingState":"paired","tunnelState":"disconnected"},"deviceProperties":{"name":"Desk iPhone","osVersionNumber":"27.1"},"hardwareProperties":{"deviceType":"iPhone","marketingName":"iPhone 17 Pro","productType":"iPhone18,1","udid":"00001111-000A1B2C3D4E5F60"}},
     {"connectionProperties":{"pairingState":"paired","tunnelState":"unavailable"},"deviceProperties":{"name":"Old"},"hardwareProperties":{"deviceType":"iPhone","productType":"iPhone12,1","udid":"X"}},
     {"connectionProperties":{"transportType":"wired"},"deviceProperties":{"name":"Watch"},"hardwareProperties":{"deviceType":"appleWatch","productType":"Watch7,1","udid":"W"}}]}}
    """

    @Test func parsesDeviceCtl() throws {
        let p = try DeviceCtlParser.phones(from: Data(json.utf8))
        #expect(p.count == 1)
        #expect(p[0].modelName == "iPhone 17 Pro" && p[0].majorVersion == 27 && p[0].trust == .paired && p[0].link == .usb)
        #expect(throws: (any Error).self) { try DeviceCtlParser.phones(from: Data("{}".utf8)) }
    }

    @Test func parsesIDeviceInfo() throws {
        let p = try #require(IDeviceInfoParser.phone(from: "DeviceName: A: B\nProductType: iPhone16,1\nProductVersion: 18.6.2\nUniqueDeviceID: 00001111-000A1B2C3D4E5F60\n"))
        #expect(p.name == "A: B" && p.systemVersion == "18.6.2")
        #expect(IDeviceInfoParser.phone(from: "ERROR: No device found!") == nil)
    }

    @Test func mergesSourcesByHardwareID() throws {
        let usb = ConnectedPhone(id: "00001111000A1B2C3D4E5F60")
        let ctl = try DeviceCtlParser.phones(from: Data(json.utf8))[0]
        #expect(usb.id == ctl.id)
        #expect(usb.merging(ctl).systemVersion == "27.1")
    }

    @Test func compatibilityNeverClaimsWhatIsUnknown() {
        func level(_ c: Capability, _ v: String?) -> CapabilityStatus.Level {
            Compatibility.assess(ConnectedPhone(id: "1", systemVersion: v)).first { $0.capability == c }!.level
        }
        #expect(level(.posterPass, "27.0") == .available)
        #expect(level(.posterPass, "26.4") == .unavailable)
        #expect(level(.posterPass, nil) == .needsAction)
        #expect(level(.classicPass, nil) == .needsAction)
        #expect(level(.detect, nil) == .needsAction)
        for v in [nil, "18.0", "26.0", "27.2", "30.0"] { #expect(level(.paymentArtwork, v) == .unavailable) }
    }
}
