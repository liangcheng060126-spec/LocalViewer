import Foundation

struct ReadingProgress: Codable, Equatable {
    var realPage = 0
    var chapterIndex: Int?
    var characterOffset: Int?
    var pageFraction = 0.0
}
struct Book: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var kind: ReaderKind
    var sourceName: String
    var fingerprint: String
    var pageCount: Int
    var imported: Date
    var lastRead: Date?
    var trashed = false
    var progress = ReadingProgress()
    var charset: TextCharset = .automatic
    var detectedWideCover: Bool?
    var comic: ComicMetadata?
}
struct ContentsEntry: Identifiable, Equatable {
    var id: Int
    var title: String
    var depth: Int
    var offset: Int
    var page: Int
}
enum DocumentError: Error { case unsupported, corrupt, encrypted, empty, tooLarge, invalidPath, unavailable, conflict }
