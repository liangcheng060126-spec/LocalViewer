import XCTest
@testable import ReaderCore

final class ArchiveTests: XCTestCase {
    func withArchive(_ data: Data, body: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url); defer { try? FileManager.default.removeItem(at: url) }
        try body(url)
    }
    func testStoredAndDeflateAndDescriptor() throws {
        for method in [UInt16(0), UInt16(8)] {
            for descriptor in [false, true] {
                let data = ZIPFixture.make(method: method, descriptor: descriptor)
                try withArchive(data) { url in
                    let archive = try ZIPReader(url: url)
                    XCTAssertEqual(try archive.data(for: archive.entries[0]), Data("hello".utf8))
                    XCTAssertThrowsError(try archive.data(for: archive.entries[0], limit: 4))
                }
            }
        }
    }
    func testRejectUnsafePathsEncryptionCRCAndTruncation() throws {
        for path in ["../evil.jpg", "/evil", "C:/evil", "a/../evil", "a\\evil"] {
            try withArchive(ZIPFixture.make(name: path)) { XCTAssertThrowsError(try ZIPReader(url: $0)) }
        }
        try withArchive(ZIPFixture.make(flags: 1)) { XCTAssertThrowsError(try ZIPReader(url: $0)) }
        try withArchive(ZIPFixture.make(badCRC: true)) { url in
            let reader = try ZIPReader(url: url)
            XCTAssertThrowsError(try reader.data(for: reader.entries[0]))
        }
        try withArchive(Data(ZIPFixture.make().dropLast())) { XCTAssertThrowsError(try ZIPReader(url: $0)) }
        try withArchive(Data(repeating: 0, count: 21)) { XCTAssertThrowsError(try ZIPReader(url: $0)) }
    }
    func testRejectZIP64SymlinkOversizeAndMismatchedLocalHeader() throws {
        let original = ZIPFixture.make()
        let central = try XCTUnwrap(original.range(of: Data([0x50, 0x4B, 0x01, 0x02]))).lowerBound
        let changes: [(Int, UInt32)] = [(central + 20, UInt32.max), (central + 38, 0xA0000000), (central + 24, UInt32(ZIPReader.maxPage + 1)), (18, 4)]
        for (offset, value) in changes {
            var bytes = original
            for i in 0..<4 { bytes[offset + i] = UInt8(truncatingIfNeeded: value >> (8 * i)) }
            try withArchive(bytes) { XCTAssertThrowsError(try ZIPReader(url: $0)) }
        }
    }
    func testCorruptDeflateAndEmptyDirectory() throws {
        var damaged = ZIPFixture.make(method: 8)
        damaged[30 + "page1.txt".utf8.count] = 0xFF
        try withArchive(damaged) { url in
            let zip = try ZIPReader(url: url)
            XCTAssertThrowsError(try zip.data(for: zip.entries[0]))
        }
        let empty = Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18))
        try withArchive(empty) { XCTAssertTrue(try ZIPReader(url: $0).entries.isEmpty) }
    }
}

enum ZIPFixture {
    static func make(name: String = "page1.txt", method: UInt16 = 0, flags: UInt16 = 0, descriptor: Bool = false, badCRC: Bool = false) -> Data {
        let plain = Data("hello".utf8)
        let payload = method == 0 ? plain : Data([0xCB, 0x48, 0xCD, 0xC9, 0xC9, 0x07, 0x00])
        let name = Data(name.utf8); let crc = badCRC ? 0 : CRC32.checksum(plain)
        let bits = flags | (descriptor ? 8 : 0)
        var data = Data()
        func add(_ value: UInt64, _ count: Int) { for i in 0..<count { data.append(UInt8(truncatingIfNeeded: value >> (8 * i))) } }
        add(0x04034B50, 4); add(20, 2); add(UInt64(bits), 2); add(UInt64(method), 2); add(0, 4)
        add(descriptor ? 0 : UInt64(crc), 4); add(descriptor ? 0 : UInt64(payload.count), 4); add(descriptor ? 0 : 5, 4)
        add(UInt64(name.count), 2); add(0, 2); data.append(name); data.append(payload)
        if descriptor { add(0x08074B50, 4); add(UInt64(crc), 4); add(UInt64(payload.count), 4); add(5, 4) }
        let central = data.count
        add(0x02014B50, 4); add(20, 2); add(20, 2); add(UInt64(bits), 2); add(UInt64(method), 2); add(0, 4)
        add(UInt64(crc), 4); add(UInt64(payload.count), 4); add(5, 4); add(UInt64(name.count), 2)
        add(0, 2); add(0, 2); add(0, 2); add(0, 2); add(0, 4); add(0, 4); data.append(name)
        let centralSize = data.count - central
        add(0x06054B50, 4); add(0, 4); add(1, 2); add(1, 2); add(UInt64(centralSize), 4); add(UInt64(central), 4); add(0, 2)
        return data
    }
}
