import Foundation
import Combine

@MainActor final class AppModel: ObservableObject {
    @Published private(set) var books: [Book] = []
    @Published private(set) var busy = false
    @Published var errorKey: String?
    let preferences = ReaderPreferences()
    let diagnostics = DiagnosticsService()
    private(set) var store: LibraryStore?
    init() {
        do { store = try LibraryStore() }
        catch { errorKey = "error_library" }
        Task { await refresh() }
    }
    func refresh() async {
        if let store = store { books = await store.snapshot() }
    }
    func importURLs(_ urls: [URL]) {
        guard !busy, let store = store else { return }; busy = true
        let charset = TextCharset(rawValue: preferences.integer("pref_ebook_charset")) ?? .automatic
        Task {
            defer { busy = false }
            for url in urls {
                do { _ = try await store.importDocument(url, charset: charset) }
                catch { errorKey = ReaderSession.message(error) }
            }
            await refresh()
        }
    }
    func move(_ book: Book, trash: Bool) {
        guard !busy, let store = store else { return }; busy = true
        Task {
            defer { busy = false }
            do { try await store.move(book.id, toTrash: trash); await refresh() }
            catch { errorKey = "error_library" }
        }
    }
    func delete(_ book: Book) {
        guard !busy, let store = store else { return }; busy = true
        Task {
            defer { busy = false }
            do { try await store.delete(book.id); await refresh() }
            catch { errorKey = "error_library" }
        }
    }
}
