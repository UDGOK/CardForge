import CoreImage
import Foundation
import Testing
@testable import CardForge

@Suite struct LinkCodeTests {
    @Test @MainActor func previewCodeScansToTheLink() throws {
        let link = try #require(URL(string: "https://example.com/tickets?a=1&b=2"))
        let code = try #require(PassFace.code(for: link))
        let big = CIImage(cgImage: code).samplingNearest().transformed(by: .init(scaleX: 10, y: 10))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: nil))
        let found = detector.features(in: big).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(found == [link.absoluteString])
    }
}
