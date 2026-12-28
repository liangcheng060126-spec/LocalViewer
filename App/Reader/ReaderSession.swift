import Foundation
import UIKit
import Combine

final class RenderPipeline {
    struct Metadata {
        let count: Int
        let contents: [ContentsEntry]
        let lineHeight: CGFloat
        let offsets: [Int]
        let anchors: [[TextLineAnchor]]
        let charset: TextCharset?
    }
    private let queue: OperationQueue = {
        let queue = OperationQueue(); queue.name = "LocalViewer.pages"; queue.maxConcurrentOperationCount = 1; queue.qualityOfService = .userInitiated; return queue
    }()
    private var source: ReaderPageSource?
    private let cache = NSCache<NSString, UIImage>()
    init() { cache.totalCostLimit = 96 * 1024 * 1024 }
    func load(url: URL, kind: ReaderKind, charset: TextCharset, size: CGSize, font: Int, line: Int, completion: @escaping (Result<Metadata, Error>) -> Void) {
        queue.cancelAllOperations()
        queue.addOperation { [weak self] in
            guard let self = self else { return }
            let result: Result<Metadata, Error>
            do {
                self.source = nil; self.cache.removeAllObjects()
                let source = try PageSourceFactory.open(url: url, kind: kind, charset: charset, width: size.width, height: size.height, font: font, line: line)
                self.source = source
                result = .success(Metadata(count: source.pageCount, contents: source.contents, lineHeight: (source as? TextPageSource)?.lineHeight ?? 0,
                                           offsets: kind == .text ? (0..<source.pageCount).map { source.textOffset(page: $0) ?? 0 } : [], anchors: (source as? TextPageSource)?.pages.map(\.anchors) ?? [], charset: (source as? TextPageSource)?.charset))
            } catch { result = .failure(error) }
            DispatchQueue.main.async { completion(result) }
        }
    }
    @discardableResult func render(page: Int, target: CGSize, completion: @escaping (UIImage?, CGFloat) -> Void) -> Operation {
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak operation] in
            guard let self = self, operation?.isCancelled == false, let source = self.source else { return }
            let key = "\(page)-\(Int(target.width))-\(Int(target.height))" as NSString
            let aspect = source.aspectRatio(page: page)
            let image: UIImage?
            if let cached = self.cache.object(forKey: key) { image = cached }
            else {
                image = autoreleasepool { try? source.render(page: page, target: target) }
                if let image = image, let cg = image.cgImage { self.cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height) }
            }
            guard operation?.isCancelled == false else { return }
            DispatchQueue.main.async { if operation?.isCancelled == false { completion(image, aspect) } }
        }
        queue.addOperation(operation); return operation
    }
    func close() {
        queue.cancelAllOperations()
        queue.addOperation { [weak self] in self?.source = nil; self?.cache.removeAllObjects() }
    }
}

@MainActor final class ReaderSession: ObservableObject {
    let book: Book
    let preferences: ReaderPreferences
    let store: LibraryStore
    let pipeline = RenderPipeline()
    @Published var page: Int
    @Published private(set) var pageCount: Int
    @Published private(set) var ready = false
    @Published private(set) var errorKey: String?
    @Published private(set) var contents: [ContentsEntry] = []
    @Published var layout: ReadingMode
    @Published var menuVisible = true
    @Published var showContents = false
    @Published var showImageMenu = false
    @Published private(set) var generation = 0
    @Published var charset: TextCharset
    var progress: ReadingProgress
    var offsets: [Int] = []
    var anchors: [[TextLineAnchor]] = []
    var lineHeight: CGFloat = 20
    var viewport = CGSize(width: 360, height: 640)
    var scrollAction: ((Double) -> Bool)?
    var pageAction: ((Int) -> Bool)?
    var jumpAction: ((Int, Double) -> Void)?
    var zoomAction: ((CGFloat, CGPoint?, Bool) -> Void)?
    var zoomPanAction: ((CGPoint) -> Void)?
    var zoomScaleAction: (() -> CGFloat)?
    var resetGestureAction: (() -> Void)?
    var stopAction: (() -> Void)?
    private var saveTask: Task<Void, Never>?
    private var sourceURL: URL?
    private var loadedFont = 24
    private var loadedLine = 150
    private var open = false

    init(book: Book, store: LibraryStore, preferences: ReaderPreferences) {
        self.book = book; self.store = store; self.preferences = preferences
        page = book.progress.realPage; pageCount = book.pageCount; progress = book.progress
        layout = preferences.layout; charset = book.charset
    }
    var horizontal: Bool { layout.horizontal || (layout == .webtoon && book.kind == .image && viewport.width > viewport.height && preferences.integer("pref_webtoon_landscape_mode") == 1) }
    var rtl: Bool { layout == .rightToLeft || (horizontal && continuous && preferences.bool("pref_webtoon_rtl")) }
    var continuous: Bool { layout.continuous }
    var autoMode: AutoTurnMode { preferences.autoMode(kind: book.kind, layout: layout) }
    var holdZoom: CGFloat {
        let value = preferences.integer("pref_press_hold_zoom")
        return book.kind != .text && [120, 140, 160, 180, 200].contains(value) ? CGFloat(value) / 100 : 0
    }
    var cover: Bool {
        let value = preferences.integer("pref_landscape_cover_mode")
        return value == 1 || (value == 0 && book.detectedWideCover == true)
    }
    var spread: SpreadLayout {
        let landscape = viewport.width > viewport.height
        let pdfContinuousDual = book.kind == .pdf && continuous && landscape && preferences.integer("pref_pdf_webtoon_landscape_mode") == 2
        return SpreadLayout(pageCount: pageCount, dual: book.kind != .text && landscape && preferences.bool("pref_dual_page_landscape") && (!continuous || pdfContinuousDual), cover: cover, rtl: rtl)
    }
    func begin() {
        guard !open else { return }; open = true
        Task {
            let url = await store.sourceURL(book)
            guard open else { return }; sourceURL = url; reload()
        }
    }
    func reload() {
        guard let url = sourceURL, open else { return }
        stopAction?(); ready = false; errorKey = nil; generation += 1
        let token = generation
        loadedFont = preferences.integer("pref_ebook_font_size"); loadedLine = preferences.integer("pref_ebook_line_height")
        pipeline.load(url: url, kind: book.kind, charset: charset, size: viewport, font: loadedFont, line: loadedLine) { [weak self] result in
            guard let self = self, self.open, token == self.generation else { return }
            switch result {
            case .failure(let error): self.errorKey = Self.message(error)
            case .success(let metadata):
                self.pageCount = metadata.count; self.contents = metadata.contents; self.lineHeight = metadata.lineHeight
                self.offsets = metadata.offsets; self.anchors = metadata.anchors
                if let offset = self.progress.characterOffset, !metadata.offsets.isEmpty {
                    self.page = metadata.offsets.lastIndex(where: { $0 <= offset }) ?? 0
                    if self.continuous, metadata.anchors.indices.contains(self.page), offset > metadata.offsets[self.page] {
                        self.progress.pageFraction = metadata.anchors[self.page].last(where: { $0.offset <= offset })?.fraction ?? 0
                    } else { self.progress.pageFraction = 0 }
                }
                self.page = min(max(0, self.page), max(0, metadata.count - 1))
                self.ready = true
                self.scheduleSave()
            }
        }
    }
    static func message(_ error: Error) -> String {
        switch error as? DocumentError {
        case .encrypted: return "error_encrypted"
        case .tooLarge: return "error_too_large"
        case .unsupported: return "error_unsupported"
        case .empty: return "error_empty"
        default: return "error_document"
        }
    }
    func clearError() { errorKey = nil }
    func resized(_ size: CGSize) {
        guard size.width > 0, size.height > 0, abs(size.width - viewport.width) > 1 || abs(size.height - viewport.height) > 1 else { return }
        stopAction?(); viewport = size
        if book.kind == .text && sourceURL != nil { reload() }
        else if ready { generation += 1 }
    }
    func preferencesChanged() {
        guard ready else { return }
        if book.kind == .text && (loadedFont != preferences.integer("pref_ebook_font_size") || loadedLine != preferences.integer("pref_ebook_line_height")) { reload() }
        else { stopAction?(); generation += 1 }
    }
    func selectLayout(_ mode: ReadingMode) {
        stopAction?(); layout = mode; preferences.set("pref_default_reading_mode_key", mode.rawValue); generation += 1
    }
    func prepareTextScroll() {
        if book.kind == .text && !continuous { layout = .continuousVertical; generation += 1 }
    }
    func updateProgress(page: Int, fraction: Double) {
        guard ready else { return }
        let safe = min(max(0, page), max(0, pageCount - 1))
        self.page = safe
        let chapter = contents.lastIndex(where: { $0.page <= safe })
        let anchor = anchors.indices.contains(safe) ? (anchors[safe].last(where: { $0.fraction <= fraction })?.offset ?? offsets[safe]) : nil
        let next = ReadingProgress(realPage: safe, chapterIndex: chapter, characterOffset: anchor, pageFraction: ReaderRules.clamp(fraction, 0, 1))
        guard progress != next else { return }; progress = next; scheduleSave()
    }
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
            guard let self = self else { return }; await self.persist()
        }
    }
    private func persist() async {
        do { try await store.saveProgress(id: book.id, progress: progress, pageCount: pageCount, charset: charset) }
        catch { errorKey = "error_save" }
    }
    func flush() { saveTask?.cancel(); saveTask = nil; Task { await persist() } }
    func end() {
        stopAction?(); flush(); open = false; generation += 1; pipeline.close()
        scrollAction = nil; pageAction = nil; jumpAction = nil; zoomAction = nil; zoomPanAction = nil; zoomScaleAction = nil; resetGestureAction = nil
    }
    @discardableResult func turn(_ direction: Int) -> Bool { pageAction?(direction) ?? false }
    @discardableResult func scroll(_ distance: Double) -> Bool { scrollAction?(distance) ?? false }
    func jump(_ page: Int) { stopAction?(); jumpAction?(min(max(0, page), max(0, pageCount - 1)), 0) }
    func tap(at point: CGPoint) {
        let action = ReaderRules.tap(x: Double(point.x / max(1, viewport.width)), y: Double(point.y / max(1, viewport.height)), horizontal: horizontal, rtl: rtl)
        switch action {
        case .menu: menuVisible.toggle()
        case .previous: if continuous { _ = scroll(-Double((horizontal ? viewport.width : viewport.height) * 0.75)) } else { _ = turn(-1) }
        case .next: if continuous { _ = scroll(Double((horizontal ? viewport.width : viewport.height) * 0.75)) } else { _ = turn(1) }
        }
    }
    func openContents() { stopAction?(); showContents = true }
}
