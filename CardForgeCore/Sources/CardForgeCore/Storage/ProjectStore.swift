import Foundation

/// Keeps each card as a folder: `project.json` plus an `Assets` folder of imported images.
public struct ProjectStore: Sendable {
    public enum Failure: Error, Equatable, LocalizedError, Sendable {
        case newerFormat(name: String)
        case unsafeAssetName(String)
        case missingAsset(String)

        public var errorDescription: String? {
            switch self {
            case .newerFormat(let n): "“\(n)” was saved by a newer version of CardForge."
            case .unsafeAssetName(let n): "“\(n)” isn't a valid image name."
            case .missingAsset(let n): "The image “\(n)” is missing from this card."
            }
        }
    }

    public struct Listing: Sendable {
        public var projects: [CardProject]
        /// Folders that couldn't be read. They are left untouched on disk.
        public var unreadable: [String]
    }

    public static let folderExtension = "cardforge"
    public let root: URL

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    public func folder(for id: UUID) -> URL { root.appendingPathComponent("\(id.uuidString).\(Self.folderExtension)", isDirectory: true) }

    private func assets(_ id: UUID) -> URL { folder(for: id).appendingPathComponent("Assets", isDirectory: true) }

    public func save(_ project: CardProject) throws {
        try FileManager.default.createDirectory(at: assets(project.id), withIntermediateDirectories: true)
        try Self.encoder.encode(project).write(to: folder(for: project.id).appendingPathComponent("project.json"), options: .atomic)
    }

    public func load(folder url: URL) throws -> CardProject {
        let data = try Data(contentsOf: url.appendingPathComponent("project.json"))
        struct Header: Decodable { let format: Int; let name: String }
        let header = try Self.decoder.decode(Header.self, from: data)
        guard header.format <= CardProject.currentFormat else { throw Failure.newerFormat(name: header.name) }
        return try Self.decoder.decode(CardProject.self, from: data)
    }

    public func list() throws -> Listing {
        var out = Listing(projects: [], unreadable: [])
        for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) where url.pathExtension == Self.folderExtension {
            do { out.projects.append(try load(folder: url)) } catch { out.unreadable.append(url.lastPathComponent) }
        }
        out.projects.sort { $0.modified > $1.modified }
        return out
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: folder(for: id))
    }

    public func duplicate(_ project: CardProject, name: String, now: Date = Date()) throws -> CardProject {
        let copy = CardProject(name: name, design: project.design, origin: project.origin, now: now)
        try save(copy)
        for asset in Self.assetNames(in: project.design) {
            try addAsset(try assetData(asset, in: project.id), named: asset, to: copy.id)
        }
        return copy
    }

    // MARK: Assets

    private static func check(_ name: String) throws {
        guard !name.isEmpty, name == (name as NSString).lastPathComponent, !name.hasPrefix(".") else { throw Failure.unsafeAssetName(name) }
    }

    public func assetURL(_ name: String, in id: UUID) throws -> URL {
        try Self.check(name)
        return assets(id).appendingPathComponent(name)
    }

    public func addAsset(_ data: Data, named name: String, to id: UUID) throws {
        let url = try assetURL(name, in: id)
        try FileManager.default.createDirectory(at: assets(id), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    public func assetData(_ name: String, in id: UUID) throws -> Data {
        let url = try assetURL(name, in: id)
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.missingAsset(name) }
        return try Data(contentsOf: url)
    }

    public static func assetNames(in design: CardDesign) -> Set<String> {
        Set(design.layers.compactMap { if case .image(let i) = $0.content { i.asset } else { nil } })
    }
}
