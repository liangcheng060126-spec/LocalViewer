import SwiftUI
import UIKit

@MainActor struct LibraryView: View {
    @ObservedObject var model: AppModel
    @State private var importing = false
    @State private var folder = false
    @State private var selected: Book?
    private var books: [Book] { model.books.filter { !$0.trashed }.sorted { ($0.lastRead ?? $0.imported) > ($1.lastRead ?? $1.imported) } }
    var body: some View {
        TabView {
            NavigationStack {
                List {
                    if books.isEmpty { Text("library_empty").foregroundColor(.secondary).padding(.vertical, 24) }
                    ForEach(books) { book in
                        Button { selected = book } label: { BookRow(book: book) }
                            .buttonStyle(.plain)
                            .swipeActions { Button(role: .destructive) { model.move(book, trash: true) } label: { Label("move_trash", systemImage: "trash") } }
                    }
                }.navigationTitle("library")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Menu {
                                Button("import_files") { folder = false; importing = true }
                                Button("import_folder") { folder = true; importing = true }
                            } label: { Image(systemName: "plus") }.disabled(model.busy || model.store == nil).accessibilityLabel(Text("import_files"))
                        }
                    }
                    .overlay { if model.busy { ProgressView("importing").padding().background(.regularMaterial).cornerRadius(12) } }
            }.tabItem { Label("library", systemImage: "books.vertical") }
            TrashView(model: model).tabItem { Label("trash", systemImage: "trash") }
            NavigationStack { SettingsView(preferences: model.preferences, diagnostics: model.diagnostics, store: model.store) }
                .tabItem { Label("settings", systemImage: "gearshape") }
        }
        .sheet(isPresented: $importing) { DocumentPicker(folder: folder) { urls in importing = false; model.importURLs(urls) } }
        .fullScreenCover(item: $selected, onDismiss: { Task { await model.refresh() } }) { book in
            if let store = model.store { ReaderScreen(book: book, store: store, preferences: model.preferences) }
        }
        .alert("error_title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil } })) {
            Button("ok", role: .cancel) { model.errorKey = nil }
        } message: { Text(LocalizedStringKey(model.errorKey ?? "error_document")) }
    }
}

@MainActor struct BookRow: View {
    let book: Book
    var body: some View {
        HStack(spacing: 12) {
            CoverImage(id: book.id).frame(width: 52, height: 72).clipped().cornerRadius(4)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).lineLimit(2)
                if let series = book.comic?.series { Text(series).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                Text(LocalizedStringKey(book.kind == .image ? "kind_image" : book.kind == .text ? "kind_text" : "kind_pdf")).font(.caption).foregroundColor(.secondary)
                Text("\(min(book.pageCount, book.progress.realPage + 1)) / \(book.pageCount)").font(.caption.monospacedDigit()).foregroundColor(.secondary)
                if let date = book.lastRead { Text(date, style: .relative).font(.caption2).foregroundColor(.secondary) }
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundColor(.secondary)
        }.padding(.vertical, 4)
    }
}
@MainActor private struct CoverImage: View {
    let id: UUID
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Color.secondary.opacity(0.1)
            if let image = image { Image(uiImage: image).resizable().scaledToFit() }
            else { Image(systemName: "book.closed").foregroundColor(.secondary) }
        }.task(id: id) {
            let bookID = id
            let loaded = await Task.detached(priority: .utility) { () -> UIImage? in
                guard let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
                return UIImage(contentsOfFile: root.appendingPathComponent("Covers").appendingPathComponent(bookID.uuidString + ".jpg").path)
            }.value
            if !Task.isCancelled { image = loaded }
        }
    }
}
