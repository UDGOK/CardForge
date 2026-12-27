import CardForgeCore
import CoreGraphics
import Foundation
import Security

/// Signs passes with a Pass Type ID certificate from the user's keychain.
/// The private key stays in the keychain; macOS asks before it is used.
struct KeychainPassSigner: PassSigning, @unchecked Sendable {
    let identity: SigningIdentityInfo
    private let reference: SecIdentity
    private let intermediate: SecCertificate?

    enum Failure: LocalizedError {
        case notAPassCertificate, missingIntermediate, expired(Date)
        case security(String, OSStatus)

        var errorDescription: String? {
            switch self {
            case .notAPassCertificate: "This certificate isn't a Pass Type ID certificate."
            case .missingIntermediate: "Apple's intermediate certificate (WWDR) isn't in your keychain. Download it from Apple's certificate authority page, open it, then try again."
            case .expired(let d): "This certificate expired on \(d.formatted(date: .long, time: .omitted)). Create a new one in your Apple Developer account."
            case .security(let step, let status): "\(step) failed: \(SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)")"
            }
        }
    }

    /// `intermediate` defaults to the issuer found in the keychain.
    init(_ reference: SecIdentity, intermediate: SecCertificate? = nil) throws {
        let cert = try Self.certificate(of: reference)
        guard let info = Self.info(cert) else { throw Failure.notAPassCertificate }
        self.reference = reference
        self.identity = info
        self.intermediate = intermediate ?? Self.issuer(of: cert)
    }

    static func available() -> [KeychainPassSigner] {
        var out: CFTypeRef?
        let query = [kSecClass: kSecClassIdentity, kSecMatchLimit: kSecMatchLimitAll, kSecReturnRef: true] as CFDictionary
        guard SecItemCopyMatching(query, &out) == errSecSuccess, let found = out as? [SecIdentity] else { return [] }
        return found.compactMap { try? KeychainPassSigner($0) }.sorted { $0.identity.passType < $1.identity.passType }
    }

    func sign(manifest: Data) throws -> Data {
        if let e = identity.expires, e < Date() { throw Failure.expired(e) }
        guard let intermediate else { throw Failure.missingIntermediate }
        func check(_ step: String, _ s: OSStatus) throws { if s != errSecSuccess { throw Failure.security(step, s) } }
        var made: CMSEncoder?
        try check("Preparing the signature", CMSEncoderCreate(&made))
        let encoder = made!
        try check("Adding the signer", CMSEncoderAddSigners(encoder, reference))
        try check("Adding Apple's certificate", CMSEncoderAddSupportingCerts(encoder, intermediate))
        try check("Detaching the signature", CMSEncoderSetHasDetachedContent(encoder, true))
        try check("Adding the signing time", CMSEncoderAddSignedAttributes(encoder, .attrSigningTime))
        try check("Choosing SHA-256", CMSEncoderSetSignerAlgorithm(encoder, kCMSEncoderDigestAlgorithmSHA256))
        try check("Reading the manifest", manifest.withUnsafeBytes { CMSEncoderUpdateContent(encoder, $0.baseAddress!, $0.count) })
        var signature: CFData?
        try check("Signing", CMSEncoderCopyEncodedContent(encoder, &signature))
        return signature! as Data
    }

    // MARK: Certificate details

    private static func certificate(of identity: SecIdentity) throws -> SecCertificate {
        var c: SecCertificate?
        let s = SecIdentityCopyCertificate(identity, &c)
        guard s == errSecSuccess, let c else { throw Failure.security("Reading the certificate", s) }
        return c
    }

    static func info(_ cert: SecCertificate) -> SigningIdentityInfo? {
        let keys = [kSecOIDX509V1SubjectName, kSecOIDX509V1ValidityNotAfter] as CFArray
        guard let values = SecCertificateCopyValues(cert, keys, nil) as? [CFString: [CFString: Any]] else { return nil }
        let subject = values[kSecOIDX509V1SubjectName]?[kSecPropertyKeyValue] as? [[CFString: Any]] ?? []
        func attribute(_ oid: String) -> String? {
            subject.first { $0[kSecPropertyKeyLabel] as? String == oid }?[kSecPropertyKeyValue] as? String
        }
        guard let type = attribute("0.9.2342.19200300.100.1.1"), type.hasPrefix("pass."), let team = attribute("2.5.4.11") else { return nil }
        let expiry = (values[kSecOIDX509V1ValidityNotAfter]?[kSecPropertyKeyValue] as? NSNumber).map { Date(timeIntervalSinceReferenceDate: $0.doubleValue) }
        return SigningIdentityInfo(passType: type, team: team, name: SecCertificateCopySubjectSummary(cert) as String? ?? type, expires: expiry)
    }

    /// Finds the certificate that issued `cert`, by exact issuer name.
    private static func issuer(of cert: SecCertificate) -> SecCertificate? {
        guard let name = SecCertificateCopyNormalizedIssuerSequence(cert) as Data? else { return nil }
        var out: CFTypeRef?
        let query = [kSecClass: kSecClassCertificate, kSecMatchLimit: kSecMatchLimitAll, kSecReturnRef: true] as CFDictionary
        guard SecItemCopyMatching(query, &out) == errSecSuccess, let all = out as? [SecCertificate] else { return nil }
        return all.first { SecCertificateCopyNormalizedSubjectSequence($0) as Data? == name }
    }
}

enum PassArtwork {
    /// Every image the pass needs, cut from the card's artwork or from an upright poster.
    static func images(for artwork: CGImage, isPoster: Bool = false, isEvent: Bool = false) throws -> [String: Data] {
        var out: [String: Data] = [:]
        let tall = isPoster ? artwork : try upright(artwork)
        for role in PassPackager.ImageRole.needed(isEvent: isEvent) {
            for scale in 2...3 {
                let size = CGSize(width: role.points.width * scale, height: role.points.height * scale)
                // Upright passes turn the card on its side, which keeps far more of the design.
                let source = role == .artwork || role == .background ? tall : artwork
                out[role.fileName(scale: scale)] = try Exporter.encode(Exporter.cropped(source, to: size), as: .png)
            }
        }
        return out
    }

    /// The picture behind an upright pass, at 3x.
    static func background(for artwork: CGImage, isPoster: Bool = false) throws -> CGImage {
        let size = PassPackager.ImageRole.artwork.points
        return try Exporter.cropped(isPoster ? artwork : upright(artwork), to: CGSize(width: size.width * 3, height: size.height * 3))
    }

    static func upright(_ image: CGImage) throws -> CGImage {
        guard let ctx = CGContext(data: nil, width: image.height, height: image.width, bitsPerComponent: 8, bytesPerRow: 0, space: .srgb,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Exporter.Failure() }
        ctx.translateBy(x: 0, y: CGFloat(image.width))
        ctx.rotate(by: -.pi / 2)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let out = ctx.makeImage() else { throw Exporter.Failure() }
        return out
    }
}
