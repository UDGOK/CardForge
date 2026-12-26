import Foundation

/// Minimal ZIP writer using stored entries. PNGs do not compress further, and
/// this keeps pass creation dependency-free and byte-for-byte repeatable.
public struct ZipArchive: Sendable {
    private var body: [UInt8] = []
    private var directory: [UInt8] = []
    private var count: UInt16 = 0

    public init() {}

    public mutating func add(_ name: String, _ data: [UInt8]) {
        let offset = UInt32(body.count), crc = CRC32.checksum(data), size = UInt32(data.count), path = Array(name.utf8)
        // Version 2.0, UTF-8 names, stored, timestamp 1980-01-01.
        var shared: [UInt8] = []
        shared.le16(20); shared.le16(0x0800); shared.le16(0); shared.le16(0); shared.le16(0x21)
        shared.le32(crc); shared.le32(size); shared.le32(size)
        shared.le16(UInt16(path.count)); shared.le16(0)
        body.le32(0x0403_4B50); body += shared; body += path; body += data
        directory.le32(0x0201_4B50); directory.le16(20); directory += shared
        directory.le16(0); directory.le16(0); directory.le16(0); directory.le32(0); directory.le32(offset)
        directory += path
        count += 1
    }

    public func finalized() -> Data {
        var out = body
        let start = UInt32(out.count)
        out += directory
        out.le32(0x0605_4B50); out.le16(0); out.le16(0); out.le16(count); out.le16(count)
        out.le32(UInt32(directory.count)); out.le32(start); out.le16(0)
        return Data(out)
    }
}

enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { i in
        (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    }

    static func checksum(_ data: [UInt8]) -> UInt32 {
        ~data.reduce(0xFFFF_FFFF) { table[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
    }
}

private extension Array where Element == UInt8 {
    mutating func le16(_ v: UInt16) { append(UInt8(v & 0xFF)); append(UInt8(v >> 8)) }
    mutating func le32(_ v: UInt32) { le16(UInt16(v & 0xFFFF)); le16(UInt16(v >> 16)) }
}
