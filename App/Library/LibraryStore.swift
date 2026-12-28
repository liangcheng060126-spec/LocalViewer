import Foundation
import CryptoKit

actor LibraryStore {
    struct Operation: Codable {
        enum Kind: String, Codable { case importing, trash, restore, delete }
        let kind: Kind
        let id: UUID
        let next: [Book]
    }
    let root: URL
    let covers: URL
    private var books: [Book] = []
    private let manager = FileManager.default
    init() throws {
        let fm = FileManager.default
        root = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        covers = try fm.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Covers", isDirectory: true)
        for name in ["Library", "Trash", "Staging"] { try fm.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true) }
        try fm.createDirectory(at: covers, withIntermediateDirectories: true)
        let documents = try fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        try fm.createDirectory(at: documents.appendingPathComponent("Imports"), withIntermediateDirectories: true)
        let index = root.appendingPathComponent("library.json")
        books = fm.fileExists(atPath: index.path) ? try JSONDecoder().decode([Book].self, from: Data(contentsOf: index)) : []
        let journal = root.appendingPathComponent("operations.json")
        if fm.fileExists(atPath: journal.path) {
            let operation = try JSONDecoder().decode(Operation.self, from: Data(contentsOf: journal))
            try Self.apply(operation, root: root)
            books = operation.next
            try Self.write(books, to: index)
            try fm.removeItem(at: journal)
        }
        // Incomplete staging copies without a journal were never committed.
        for file in try fm.contentsOfDirectory(at: root.appendingPathComponent("Staging"), includingPropertiesForKeys: nil) { try fm.removeItem(at: file) }
        if !fm.fileExists(atPath: index.path) { try Self.write(books, to: index) }
        try Self.write(Dictionary(uniqueKeysWithValues: books.map { ($0.id.uuidString, $0.progress) }), to: root.appendingPathComponent("progress.json"))
    }
    func snapshot() -> [Book] { books }
    func sourceURL(_ book: Book) -> URL {
        root.appendingPathComponent(book.trashed ? "Trash" : "Library").appendingPathComponent(book.id.uuidString).appendingPathComponent("source").appendingPathComponent(book.sourceName)
    }
    private static func write<T: Encodable>(_ value: T, to url: URL) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
    private static func apply(_ operation: Operation, root: URL) throws {
        let fm = FileManager.default
        let id = operation.id.uuidString
        let library = root.appendingPathComponent("Library").appendingPathComponent(id)
        let trash = root.appendingPathComponent("Trash").appendingPathComponent(id)
        let stage = root.appendingPathComponent("Staging").appendingPathComponent(id)
        if operation.kind == .delete {
            if fm.fileExists(atPath: trash.path) { try fm.removeItem(at: trash) }
            return
        }
        let from = operation.kind == .importing ? stage : operation.kind == .trash ? library : trash
        let to = operation.kind == .trash ? trash : library
        if fm.fileExists(atPath: to.path) {
            guard !fm.fileExists(atPath: from.path) else { throw DocumentError.conflict }
        } else { try fm.moveItem(at: from, to: to) }
    }
    private func transact(_ operation: Operation) throws {
        let journal = root.appendingPathComponent("operations.json")
        guard !manager.fileExists(atPath: journal.path) else { throw DocumentError.unavailable }
        try Self.write(operation, to: journal)
        try Self.apply(operation, root: root)
        try Self.write(operation.next, to: root.appendingPathComponent("library.json"))
        books = operation.next
        try Self.write(Dictionary(uniqueKeysWithValues: books.map { ($0.id.uuidString, $0.progress) }), to: root.appendingPathComponent("progress.json"))
        try manager.removeItem(at: journal)
    }
    func importDocument(_ external: URL, charset: TextCharset) async throws -> Book {
        let access = external.startAccessingSecurityScopedResource()
        defer { if access { external.stopAccessingSecurityScopedResource() } }
        let id = UUID()
        let stage = root.appendingPathComponent("Staging").appendingPathComponent(id.uuidString)
        let source = stage.appendingPathComponent("source")
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        var committed = false
        defer { if !committed && !manager.fileExists(atPath: root.appendingPathComponent("operations.json").path) { try? manager.removeItem(at: stage) } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var copyError: Error?
        let name = external.lastPathComponent
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { throw DocumentError.invalidPath }
        let local = source.appendingPathComponent(name)
        coordinator.coordinate(readingItemAt: external, options: [], error: &coordinationError) { url in
            do {
                try Self.validateImportTree(url)
                try self.manager.copyItem(at: url, to: local)
            } catch { copyError = error }
        }
        if let error = coordinationError { throw error }
        if let error = copyError { throw error }
        try Self.validateImportTree(local)
        let values = try local.resourceValues(forKeys: [.isDirectoryKey])
        let ext = local.pathExtension.lowercased()
        let kind: ReaderKind = values.isDirectory == true ? .image : ext == "pdf" ? .pdf : ext == "txt" ? .text : .image
        let pageSource = try PageSourceFactory.open(url: local, kind: kind, charset: charset)
        let fingerprint = try Self.fingerprint(local)
        if let existing = books.first(where: { $0.fingerprint == fingerprint && !$0.trashed }) { return existing }
        var book = Book(id: id, title: external.deletingPathExtension().lastPathComponent, kind: kind, sourceName: name,
                        fingerprint: fingerprint, pageCount: pageSource.pageCount, imported: Date())
        book.charset = charset
        if let image = pageSource as? ImagePageSource {
            book.comic = image.comic
            if let title = image.comic?.title { book.title = title }
        }
        book.detectedWideCover = pageSource.aspectRatio(page: 0) > 1
        try Self.write(book, to: stage.appendingPathComponent("metadata.json"))
        // Rendering here is serialized with library operations; no detached mutation of the source.
        try await ThumbnailService(root: covers).create(id: id, source: pageSource)
        try transact(Operation(kind: .importing, id: id, next: books + [book]))
        committed = true
        return book
    }
    private static func validateImportTree(_ url: URL) throws {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .fileSizeKey]
        let first = try url.resourceValues(forKeys: keys)
        guard first.isSymbolicLink != true else { throw DocumentError.invalidPath }
        if first.isDirectory != true {
            guard first.isRegularFile == true, (first.fileSize ?? 0) <= 8 * 1024 * 1024 * 1024 else { throw DocumentError.tooLarge }; return
        }
        var count = 0; var total: UInt64 = 0
        var enumerationError: Error?
        guard let files = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, error in enumerationError = error; return false }) else { throw DocumentError.unavailable }
        for case let file as URL in files {
            let values = try file.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true, values.isDirectory == true || values.isRegularFile == true else { throw DocumentError.invalidPath }
            count += 1; total += UInt64(max(0, values.fileSize ?? 0))
            guard count <= 50_000, total <= 8 * 1024 * 1024 * 1024 else { throw DocumentError.tooLarge }
        }
        if let error = enumerationError { throw error }
    }
    private static func fingerprint(_ url: URL) throws -> String {
        var hash = SHA256()
        let isFolder = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        let files: [URL]
        if isFolder {
            guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey]) else { throw DocumentError.unavailable }
            var found: [URL] = []
            for case let file as URL in enumerator { if try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true { found.append(file) } }
            files = found.sorted { $0.path < $1.path }
        } else { files = [url] }
        for file in files {
            if isFolder { hash.update(data: Data(file.path.dropFirst(url.path.count).utf8)); hash.update(data: Data([0])) }
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty { hash.update(data: chunk) }
            hash.update(data: Data([0xFF]))
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    func move(_ id: UUID, toTrash: Bool) throws {
        guard let index = books.firstIndex(where: { $0.id == id }), books[index].trashed != toTrash else { return }
        var next = books; next[index].trashed = toTrash
        try transact(Operation(kind: toTrash ? .trash : .restore, id: id, next: next))
    }
    func delete(_ id: UUID) throws {
        guard books.contains(where: { $0.id == id && $0.trashed }) else { throw DocumentError.unavailable }
        try transact(Operation(kind: .delete, id: id, next: books.filter { $0.id != id }))
        try? manager.removeItem(at: covers.appendingPathComponent(id.uuidString + ".jpg"))
    }
    func saveProgress(id: UUID, progress: ReadingProgress, pageCount: Int, charset: TextCharset) throws {
        guard let index = books.firstIndex(where: { $0.id == id }) else { return }
        var next = books
        next[index].progress = progress; next[index].pageCount = pageCount; next[index].lastRead = Date(); next[index].charset = charset
        try Self.write(next, to: root.appendingPathComponent("library.json"))
        books = next
        try Self.write(Dictionary(uniqueKeysWithValues: books.map { ($0.id.uuidString, $0.progress) }), to: root.appendingPathComponent("progress.json"))
    }
    func validateIndex() -> Bool {
        guard let bytes = try? Data(contentsOf: root.appendingPathComponent("library.json")), let decoded = try? JSONDecoder().decode([Book].self, from: bytes) else { return false }
        return decoded.count == books.count
    }
}
