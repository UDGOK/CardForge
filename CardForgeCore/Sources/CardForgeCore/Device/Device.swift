import Foundation

/// An iPhone as far as the Mac can truthfully describe it. Unknown stays nil.
public struct ConnectedPhone: Hashable, Sendable, Identifiable {
    public enum Link: String, Sendable { case usb, wireless }
    public enum Trust: Sendable { case paired, unpaired, unknown }

    /// Hardware identifier with separators removed, for matching between sources. Never displayed or stored.
    public var id: String
    public var name: String?
    public var modelName: String?
    public var productType: String?
    public var systemVersion: String?
    public var link: Link
    public var trust: Trust

    public init(id: String, name: String? = nil, modelName: String? = nil, productType: String? = nil, systemVersion: String? = nil, link: Link = .usb, trust: Trust = .unknown) {
        self.id = Self.normalize(id)
        self.name = name
        self.modelName = modelName
        self.productType = productType
        self.systemVersion = systemVersion
        self.link = link
        self.trust = trust
    }

    public static func normalize(_ udid: String) -> String {
        udid.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    public var majorVersion: Int? { systemVersion.flatMap { Int($0.prefix { $0.isNumber }) } }

    /// Adds details from another source describing the same phone.
    public func merging(_ other: ConnectedPhone) -> ConnectedPhone {
        var out = self
        out.name = other.name ?? name
        out.modelName = other.modelName ?? modelName
        out.productType = other.productType ?? productType
        out.systemVersion = other.systemVersion ?? systemVersion
        if other.trust != .unknown { out.trust = other.trust }
        return out
    }
}

public enum Capability: String, CaseIterable, Sendable, Identifiable {
    case detect, posterPass, classicPass, paymentArtwork

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .detect: "Connection and details"
        case .posterPass: "Full-artwork Wallet pass"
        case .classicPass: "Store card Wallet pass"
        case .paymentArtwork: "Payment card artwork"
        }
    }
}

public struct CapabilityStatus: Hashable, Sendable {
    public enum Level: Sendable { case available, needsAction, unavailable }
    public var capability: Capability
    public var level: Level
    public var explanation: String
}

public enum Compatibility {
    /// Judged only from what was actually read from the phone.
    public static func assess(_ phone: ConnectedPhone) -> [CapabilityStatus] {
        let major = phone.majorVersion
        let version = phone.systemVersion ?? ""
        let detect: CapabilityStatus = if phone.trust == .unpaired {
            .init(capability: .detect, level: .needsAction, explanation: "Unlock your iPhone and tap Trust when it asks about this Mac.")
        } else if major == nil {
            .init(capability: .detect, level: .needsAction, explanation: "Your iPhone is connected, but its iOS version couldn't be read. Unlock it, then refresh.")
        } else {
            .init(capability: .detect, level: .available, explanation: "Connected and readable.")
        }
        let poster: CapabilityStatus = switch major {
        case .some(let m) where m >= 27:
            .init(capability: .posterPass, level: .available, explanation: "iOS \(version) can show your design across the whole pass.")
        case .some:
            .init(capability: .posterPass, level: .unavailable, explanation: "Needs iOS 27 or later. This iPhone has iOS \(version), so the pass appears as a store card.")
        case nil:
            .init(capability: .posterPass, level: .needsAction, explanation: "Needs iOS 27 or later. The version on this iPhone isn't known yet.")
        }
        return [
            detect, poster,
            .init(capability: .classicPass, level: major == nil ? .needsAction : .available, explanation: major == nil ? "The version on this iPhone isn't known yet." : "Your design appears as a banner on a store card."),
            .init(capability: .paymentArtwork, level: .unavailable, explanation: "Apple provides no public way for an app to change the artwork of a credit, debit or transit card. It comes from your card issuer."),
        ]
    }
}

/// Parses `xcrun devicectl list devices --json-output`.
public enum DeviceCtlParser {
    private struct Root: Decodable { let result: Result }
    private struct Result: Decodable { let devices: [Device] }
    private struct Device: Decodable {
        let connectionProperties: Connection?
        let deviceProperties: Properties?
        let hardwareProperties: Hardware?
        struct Connection: Decodable { let transportType: String?; let pairingState: String? }
        struct Properties: Decodable { let name: String?; let osVersionNumber: String? }
        struct Hardware: Decodable { let deviceType: String?; let marketingName: String?; let productType: String?; let udid: String? }
    }

    /// Only phones reachable now; devicectl also lists ones it remembers.
    public static func phones(from data: Data) throws -> [ConnectedPhone] {
        try JSONDecoder().decode(Root.self, from: data).result.devices.compactMap { d in
            guard let udid = d.hardwareProperties?.udid else { return nil }
            let type = d.hardwareProperties?.productType
            guard d.hardwareProperties?.deviceType == "iPhone" || type?.hasPrefix("iPhone") == true else { return nil }
            let link: ConnectedPhone.Link
            switch d.connectionProperties?.transportType?.lowercased() {
            case "wired": link = .usb
            case "localnetwork": link = .wireless
            default: return nil
            }
            let trust: ConnectedPhone.Trust = switch d.connectionProperties?.pairingState?.lowercased() {
            case "paired": .paired
            case "unpaired": .unpaired
            default: .unknown
            }
            return ConnectedPhone(id: udid, name: d.deviceProperties?.name, modelName: d.hardwareProperties?.marketingName, productType: type,
                                  systemVersion: d.deviceProperties?.osVersionNumber, link: link, trust: trust)
        }
    }
}

/// Parses the `Key: value` output of libimobiledevice's `ideviceinfo`.
public enum IDeviceInfoParser {
    public static func phone(from text: String) -> ConnectedPhone? {
        var values: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let colon = line.range(of: ": ") else { continue }
            values[String(line[..<colon.lowerBound])] = String(line[colon.upperBound...])
        }
        guard let udid = values["UniqueDeviceID"], values["ProductType"]?.hasPrefix("iPhone") == true else { return nil }
        return ConnectedPhone(id: udid, name: values["DeviceName"], productType: values["ProductType"], systemVersion: values["ProductVersion"], trust: .paired)
    }
}
