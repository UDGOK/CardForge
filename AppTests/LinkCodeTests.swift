import CardForgeCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import Vision
@testable import CardForge

/// Reads codes back with Vision, the way a phone or a door scanner would.
@Suite struct LinkCodeTests {
    static func read(_ image: CGImage) throws -> [String] {
        let request = VNDetectBarcodesRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap(\.payloadStringValue)
    }

    static func enlarged(_ code: CGImage) throws -> CGImage {
        let k = 8, w = code.width * k, h = code.height * k
        let ctx = try #require(CGContext(data: nil, width: w + 80, height: h + 80, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(.white)
        ctx.fill(CGRect(x: 0, y: 0, width: w + 80, height: h + 80))
        ctx.interpolationQuality = .none
        ctx.draw(code, in: CGRect(x: 40, y: 40, width: w, height: h))
        return try #require(ctx.makeImage())
    }

    @Test @MainActor func linkCodeScansToTheLink() throws {
        let pass = try WalletPass.linkCard(to: "example.com/tickets?a=1&b=2", title: "", name: "")
        #expect(try Self.read(Self.enlarged(#require(PassFace.code(pass)))) == ["https://example.com/tickets?a=1&b=2"])
    }

    @Test @MainActor func cardNumbersNeverBecomeCodes() {
        #expect(PassFace.code(WalletPass(organization: "A", summary: "B", barcodeFormat: .qr, barcodeMessage: "4242 4242 4242 4242")) == nil)
    }

    /// Without a certificate, tickets are pictures. Every one has to scan to its own code.
    @Test(arguments: WalletPass.BarcodeFormat.allCases.filter { $0 != .none })
    func ticketPicturesScan(_ format: WalletPass.BarcodeFormat) async throws {
        let s = try Scratch(), item = try #require(Catalog.designs.map(CardItem.init).first { $0.id == "library:neon-district" })
        let art = try PassArtwork.background(for: CardRenderer.render(item.design, width: 1536, rasterizer: PlatformRasterizer(assets: nil)).cgImage())
        let start = Date(timeIntervalSince1970: 1_805_504_400)
        let show = WalletPass(organization: "Night Owl", summary: "Ticket", barcodeFormat: format,
                              event: EventDetails(name: "The Long Way Home", venue: "Union Hall", start: start, end: start.addingTimeInterval(3600)))
        let tickets = Ticket.guests("Ana, C 12\nBen, C 13")
        // The same path as the Make Tickets button.
        let parent = s.url
        let folder = try await Task.detached {
            try TicketBatch.write(tickets, for: show, as: "jpg", named: "Show", in: parent) { try PassFace.jpeg(of: $0, on: art, item: item) }
        }.value
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        #expect(files.contains { $0.lastPathComponent == "Door List.csv" })
        var found: [String] = []
        for f in files where f.pathExtension == "jpg" {
            let source = try #require(CGImageSourceCreateWithURL(f as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == 1072 && (1341...1342).contains(image.height))
            found += try Self.read(image)
        }
        #expect(found.sorted() == tickets.map(\.code).sorted())
    }
}
