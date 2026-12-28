import Foundation
import UIKit
import CoreText

final class TextPageSource: ReaderPageSource {
    let pages: [TextPage]
    let contents: [ContentsEntry]
    let lineHeight: CGFloat
    let charset: TextCharset
    let size: CGSize
    private let framesetter: CTFramesetter
    private let starts: [Int]
    private let isCancelled: () -> Bool
    var pageCount: Int { pages.count }
    init(url: URL, charset: TextCharset, size: CGSize, font: Int, line: Int, isCancelled: @escaping () -> Bool = { false }) throws {
        self.isCancelled = isCancelled
        if isCancelled() { throw CancellationError() }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard try handle.seekToEnd() <= UInt64(TextDecoder.maxBytes) else { throw DocumentError.tooLarge }
        try handle.seek(toOffset: 0)
        let decoded = try TextDecoder.decode(handle.readToEnd() ?? Data(), preferred: charset)
        guard !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DocumentError.empty }
        let parsed = try ChapterParser.parse(decoded.text, isCancelled: isCancelled)
        let pagination = try TextPaginator.paginate(text: parsed.text, size: size, font: font, line: line, isCancelled: isCancelled)
        self.pages = pagination.pages; self.lineHeight = pagination.lineHeight; self.charset = decoded.charset; self.size = size
        framesetter = pagination.framesetter
        let starts = pagination.pages.map { $0.range.location }; self.starts = starts
        contents = parsed.chapters.map { chapter in
            var chapter = chapter
            chapter.page = TextNavigation.page(for: chapter.offset, starts: starts)
            return chapter
        }
    }
    func aspectRatio(page: Int) -> CGFloat { size.width / max(1, size.height) }
    func textOffset(page: Int) -> Int? { pages.indices.contains(page) ? pages[page].range.location : nil }
    func page(forTextOffset offset: Int) -> Int { TextNavigation.page(for: offset, starts: starts) }
    func render(page: Int, target: CGSize) throws -> UIImage {
        guard pages.indices.contains(page) else { throw DocumentError.corrupt }
        if isCancelled() { throw CancellationError() }
        let range = pages[page].range
        let path = CGPath(rect: CGRect(x: 20, y: 24, width: max(40, size.width - 40), height: max(40, size.height - 48)), transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: range.location, length: range.length), path, nil)
        guard CTFrameGetVisibleStringRange(frame).length >= range.length else { throw DocumentError.unavailable }
        let format = UIGraphicsImageRendererFormat(); format.scale = min(3, max(1, target.width / max(1, size.width))); format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemBackground.setFill(); context.fill(CGRect(origin: .zero, size: size))
            let cg = context.cgContext
            cg.textMatrix = .identity
            cg.translateBy(x: 0, y: size.height); cg.scaleBy(x: 1, y: -1)
            CTFrameDraw(frame, cg)
        }
    }
}
