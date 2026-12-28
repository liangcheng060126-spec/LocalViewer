import XCTest
@testable import ReaderCore

final class LibraryIndexTests: XCTestCase {
    private func book() -> Book {
        Book(id: UUID(), title: "sample", kind: .text, sourceName: "sample.txt", fingerprint: "fixture", pageCount: 5, imported: Date(timeIntervalSince1970: 0))
    }
    func testDuplicateIDsAndUnsafeNamesAreRejected() throws {
        let value = book()
        XCTAssertThrowsError(try LibraryIndex.validated([value, value]))
        for name in ["", ".", "..", "a/b", "a\\b", "a\0b"] {
            var invalid = value; invalid.sourceName = name
            XCTAssertThrowsError(try LibraryIndex.validated([invalid]))
        }
        var invalid = value; invalid.pageCount = -1
        XCTAssertThrowsError(try LibraryIndex.validated([invalid]))
    }
    func testProgressRecoveryCannotOverflowShelfPage() throws {
        var value = book()
        value.progress = ReadingProgress(realPage: Int.max, chapterIndex: -1, characterOffset: -1, pageFraction: .infinity)
        let recovered = try XCTUnwrap(LibraryIndex.validated([value]).first)
        XCTAssertEqual(recovered.progress.realPage, 4)
        XCTAssertEqual(recovered.progress.realPage + 1, 5)
        XCTAssertEqual(recovered.progress.pageFraction, 0)
        XCTAssertNil(recovered.progress.chapterIndex); XCTAssertNil(recovered.progress.characterOffset)
        value.pageCount = 0; value.progress.realPage = -1; value.progress.pageFraction = -0.5
        XCTAssertEqual(try LibraryIndex.validated([value])[0].progress.realPage, 0)
        XCTAssertEqual(try LibraryIndex.validated([value])[0].progress.pageFraction, 0)
        value.pageCount = Int.max; value.progress.realPage = Int.max
        XCTAssertEqual(try LibraryIndex.validated([value])[0].progress.realPage + 1, Int.max)
    }
    private func withRoot(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for folder in ["Library", "Trash", "Staging"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try body(root)
    }
    func testPendingTrashRecoveryPrecedesProgressAndIsIdempotent() throws {
        try withRoot { root in
            let old = book(); var next = old; next.trashed = true
            try LibraryJournal.writeIndex([old], root: root)
            // Simulate a successful move followed by a failed index write.
            try FileManager.default.createDirectory(at: root.appendingPathComponent("Trash").appendingPathComponent(old.id.uuidString), withIntermediateDirectories: true)
            try LibraryJournal.write(LibraryJournal.Operation(kind: .trash, id: old.id, next: [next]), to: root.appendingPathComponent("operations.json"))
            let progress = ReadingProgress(realPage: 3, pageFraction: 0.4)
            let saved = try LibraryJournal.saveProgress(id: old.id, progress: progress, pageCount: 5, charset: .utf8, books: [old], root: root)
            XCTAssertTrue(try XCTUnwrap(saved.first).trashed)
            XCTAssertEqual(saved[0].progress, progress)
            XCTAssertNil(try LibraryJournal.recoverPending(root: root))
            XCTAssertEqual(try JSONDecoder().decode([Book].self, from: Data(contentsOf: root.appendingPathComponent("library.json"))), saved)
        }
    }
    func testFailedRecoveryBlocksProgressAndRetainsJournal() throws {
        for blocked in ["library.json", "progress.json"] {
            try withRoot { root in
                let old = book(); var next = old; next.trashed = true
                try LibraryJournal.writeIndex([old], root: root)
                try FileManager.default.createDirectory(at: root.appendingPathComponent("Trash").appendingPathComponent(old.id.uuidString), withIntermediateDirectories: true)
                let journal = root.appendingPathComponent("operations.json")
                try LibraryJournal.write(LibraryJournal.Operation(kind: .trash, id: old.id, next: [next]), to: journal)
                let blockedURL = root.appendingPathComponent(blocked)
                try FileManager.default.removeItem(at: blockedURL)
                try FileManager.default.createDirectory(at: blockedURL, withIntermediateDirectories: true)
                let before = try Data(contentsOf: journal)
                XCTAssertThrowsError(try LibraryJournal.saveProgress(id: old.id, progress: ReadingProgress(realPage: 4), pageCount: 5, charset: .big5, books: [old], root: root))
                XCTAssertEqual(try Data(contentsOf: journal), before)
                try FileManager.default.removeItem(at: blockedURL)
                let saved = try LibraryJournal.saveProgress(id: old.id, progress: ReadingProgress(realPage: 4), pageCount: 5, charset: .utf8, books: [old], root: root)
                XCTAssertTrue(saved[0].trashed); XCTAssertEqual(saved[0].progress.realPage, 4)
            }
        }
    }
    func testInvalidJournalIsRejectedBeforeFileMove() throws {
        try withRoot { root in
            let old = book(); var next = old; next.trashed = true
            let source = root.appendingPathComponent("Library").appendingPathComponent(old.id.uuidString)
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            try LibraryJournal.write(LibraryJournal.Operation(kind: .trash, id: old.id, next: [next, next]), to: root.appendingPathComponent("operations.json"))
            XCTAssertThrowsError(try LibraryJournal.recoverPending(root: root))
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        }
    }
    func testDeletedBookCannotBeResurrectedByProgress() throws {
        try withRoot { root in
            let old = book()
            try LibraryJournal.writeIndex([old], root: root)
            try LibraryJournal.write(LibraryJournal.Operation(kind: .delete, id: old.id, next: []), to: root.appendingPathComponent("operations.json"))
            XCTAssertEqual(try LibraryJournal.saveProgress(id: old.id, progress: ReadingProgress(realPage: 1), pageCount: 5, charset: .utf8, books: [old], root: root), [])
        }
    }
}
