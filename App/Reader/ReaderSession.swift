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
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak operation] in
            guard let self = self, let operation = operation, !operation.isCancelled else { return }
            let result: Result<Metadata, Error>
            do {
                self.source = nil; self.cache.removeAllObjects()
                let source = try PageSourceFactory.open(url: url, kind: kind, charset: charset, width: size.width, height: size.height, font: font, line: line, isCancelled: { [weak operation] in operation?.isCancelled == true })
                guard !operation.isCancelled else { return }
                self.source = source
                result = .success(Metadata(count: source.pageCount, contents: source.contents, lineHeight: (source as? TextPageSource)?.lineHeight ?? 0,
                                           offsets: kind == .text ? (0..<source.pageCount).map { source.textOffset(page: $0) ?? 0 } : [], anchors: (source as? TextPageSource)?.pages.map(\.anchors) ?? [], charset: (source as? TextPageSource)?.charset))
            } catch { result = .failure(error) }
            guard !operation.isCancelled else { return }
            DispatchQueue.main.async { if !operation.isCancelled { completion(result) } }
        }
        queue.addOperation(operation)
    }
    @discardableResult func render(page: Int, target: CGSize, completion: @escaping (Result<UIImage, Error>, CGFloat) -> Void) -> Operation {
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak self, weak operation] in
            guard let self = self, let operation = operation, !operation.isCancelled, let source = self.source else { return }
            let key = "\(page)-\(Int(target.width))-\(Int(target.height))" as NSString
            let aspect = source.aspectRatio(page: page)
            let result: Result<UIImage, Error> = Result {
                if let cached = self.cache.object(forKey: key) { return cached }
                let image = try autoreleasepool { try source.render(page: page, target: target) }
                if let cg = image.cgImage { self.cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height) }
                return image
            }
            guard !operation.isCancelled else { return }
            DispatchQueue.main.async { if !operation.isCancelled { completion(result, aspect) } }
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
    @Published private(set) var canvasReady = false
    @Published private(set) var errorKey: String?
    @Published private(set) var contents: [ContentsEntry] = []
    @Published var layout: ReadingMode
    @Published var menuVisible = true
    @Published var showContents = false
    @Published var showImageMenu = false
    @Published private(set) var generation = 0
    @Published private(set) var charset: TextCharset
    @Published private(set) var requestedCharset: TextCharset
    var progress: ReadingProgress
    var offsets: [Int] = []
    var anchors: [[TextLineAnchor]] = []
    private var chapterPages: [Int] = []
    var lineHeight: CGFloat = 20
    var viewport = CGSize(width: 360, height: 640)
    var scrollAction: ((Double) -> Bool)?
    var pageAction: ((Int) -> Bool)?
    var jumpAction: ((Int, Double) -> Void)?
    var zoomAction: ((CGFloat, CGPoint?, Bool) -> Void)?
    var zoomPanAction: ((CGPoint) -> Void)?
    var zoomScaleAction: (() -> CGFloat)?
    var zoomTargetAction: ((CGPoint) -> Void)?
    var resetGestureAction: (() -> Void)?
    var stopAction: (() -> Void)?
    private var saveTask: Task<Void, Never>?
    private var sourceURL: URL?
    private var loadedFont = 24
    private var loadedLine = 150
    private var open = false
    private var loadGeneration = 0
    private var successfulSnapshot: (progress: ReadingProgress, count: Int, charset: TextCharset)
    private var failedPages = Set<Int>()

    init(book: Book, store: LibraryStore, preferences: ReaderPreferences) {
        self.book = book; self.store = store; self.preferences = preferences
        page = book.progress.realPage; pageCount = book.pageCount; progress = book.progress
        layout = preferences.layout; charset = book.charset
        requestedCharset = book.charset
        successfulSnapshot = (book.progress, book.pageCount, book.charset)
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
    func reload(charset requested: TextCharset? = nil) {
        guard let url = sourceURL, open else { return }
        stopAction?(); saveTask?.cancel(); ready = false; errorKey = nil; invalidateCanvas()
        loadGeneration += 1
        let token = loadGeneration
        let attemptedCharset = requested ?? requestedCharset
        requestedCharset = attemptedCharset
        loadedFont = preferences.integer("pref_ebook_font_size"); loadedLine = preferences.integer("pref_ebook_line_height")
        pipeline.load(url: url, kind: book.kind, charset: attemptedCharset, size: viewport, font: loadedFont, line: loadedLine) { [weak self] result in
            guard let self = self, self.open, token == self.loadGeneration else { return }
            switch result {
            case .failure(let error): self.requestedCharset = self.charset; self.errorKey = Self.message(error)
            case .success(let metadata):
                self.pageCount = metadata.count; self.contents = metadata.contents; self.lineHeight = metadata.lineHeight
                self.chapterPages = metadata.contents.map(\.page)
                self.offsets = metadata.offsets; self.anchors = metadata.anchors
                if let offset = self.progress.characterOffset, !metadata.offsets.isEmpty {
                    self.page = TextNavigation.page(for: offset, starts: metadata.offsets)
                    if self.continuous, metadata.anchors.indices.contains(self.page), offset > metadata.offsets[self.page] {
                        self.progress.pageFraction = metadata.anchors[self.page].last(where: { $0.offset <= offset })?.fraction ?? 0
                    } else { self.progress.pageFraction = 0 }
                }
                self.page = min(max(0, self.page), max(0, metadata.count - 1))
                self.progress.realPage = self.page
                if !self.continuous { self.progress.pageFraction = 0 }
                self.charset = attemptedCharset; self.requestedCharset = attemptedCharset
                self.successfulSnapshot = (self.progress, metadata.count, attemptedCharset)
                self.failedPages.removeAll()
                self.ready = true
                self.invalidateCanvas()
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
        else if ready { invalidateCanvas() }
    }
    func preferencesChanged() {
        guard ready else { return }
        if book.kind == .text && (loadedFont != preferences.integer("pref_ebook_font_size") || loadedLine != preferences.integer("pref_ebook_line_height")) { reload() }
        else { stopAction?(); invalidateCanvas() }
    }
    func selectLayout(_ mode: ReadingMode) {
        guard ready, layout != mode else { return }
        stopAction?(); layout = mode; preferences.set("pref_default_reading_mode_key", mode.rawValue)
        if !continuous { progress.pageFraction = 0; successfulSnapshot.progress.pageFraction = 0 }
        invalidateCanvas()
    }
    func prepareTextScroll() {
        guard ready, book.kind == .text, !continuous || horizontal else { return }
        layout = .continuousVertical; invalidateCanvas()
    }
    func invalidateCanvas() { canvasReady = false; generation += 1 }
    func restoringCanvas() { canvasReady = false }
    func restoredCanvas(generation token: Int) { if ready && token == generation { canvasReady = true } }
    var currentRenderFailed: Bool {
        spread.pages(in: spread.slot(for: page)).compactMap { $0 }.contains { failedPages.contains($0) }
    }
    func rendered(page: Int, result: Result<UIImage, Error>, visible: Bool) {
        switch result {
        case .success: failedPages.remove(page)
        case .failure: failedPages.insert(page); if visible { stopAction?() }
        }
    }
    func updateProgress(page: Int, fraction: Double) {
        guard ready else { return }
        let safe = min(max(0, page), max(0, pageCount - 1))
        if self.page != safe { self.page = safe }
        let chapter = chapterPages.first.map { $0 <= safe } == true ? TextNavigation.page(for: safe, starts: chapterPages) : nil
        let anchor = anchors.indices.contains(safe) ? (anchors[safe].last(where: { $0.fraction <= fraction })?.offset ?? offsets[safe]) : nil
        let next = ReadingProgress(realPage: safe, chapterIndex: chapter, characterOffset: anchor, pageFraction: ReaderRules.clamp(fraction, 0, 1))
        guard progress != next else { return }; progress = next
        successfulSnapshot = (next, pageCount, charset); scheduleSave()
    }
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
            guard let self = self else { return }; await self.persist()
        }
    }
    private func persist() async {
        let snapshot = successfulSnapshot
        do { try await store.saveProgress(id: book.id, progress: snapshot.progress, pageCount: snapshot.count, charset: snapshot.charset) }
        catch { errorKey = "error_save" }
    }
    func flush() { saveTask?.cancel(); saveTask = nil; Task { await persist() } }
    func end() {
        stopAction?(); flush(); open = false; loadGeneration += 1; invalidateCanvas(); pipeline.close()
        scrollAction = nil; pageAction = nil; jumpAction = nil; zoomAction = nil; zoomPanAction = nil; zoomScaleAction = nil; zoomTargetAction = nil; resetGestureAction = nil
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
