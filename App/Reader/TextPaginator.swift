import Foundation
import UIKit
import CoreText

struct TextPage {
    let range: NSRange
    let attributed: NSAttributedString
    let anchors: [TextLineAnchor]
}
struct TextLineAnchor { let offset: Int; let fraction: Double }
enum TextPaginator {
    static func paginate(text: String, size: CGSize, font: Int, line: Int) throws -> (pages: [TextPage], lineHeight: CGFloat) {
        let metrics = ReaderRules.textMetrics(slider: font, width: Double(size.width), linePercent: line)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = CGFloat(metrics.line); paragraph.maximumLineHeight = CGFloat(metrics.line)
        paragraph.lineBreakMode = .byWordWrapping
        let full = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: CGFloat(metrics.font)), .foregroundColor: UIColor.label, .paragraphStyle: paragraph])
        let framesetter = CTFramesetterCreateWithAttributedString(full as CFAttributedString)
        let rect = CGRect(x: 0, y: 0, width: max(40, size.width - 40), height: max(40, size.height - 48))
        let path = CGPath(rect: rect, transform: nil)
        var offset = 0; var pages: [TextPage] = []
        let ns = text as NSString
        while offset < full.length {
            let remaining = NSRange(location: offset, length: full.length - offset)
            let ff = ns.range(of: "\u{000C}", options: [], range: remaining)
            if ff.location == offset { offset += 1; continue }
            let available = ff.location == NSNotFound ? remaining.length : ff.location - offset
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: available), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            let count = min(available, max(1, visible.length))
            let range = NSRange(location: offset, length: count)
            let lines = CTFrameGetLines(frame) as! [CTLine]
            var origins = [CGPoint](repeating: .zero, count: lines.count)
            origins.withUnsafeMutableBufferPointer { pointer in
                if let base = pointer.baseAddress { CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), base) }
            }
            let anchors = lines.enumerated().map { index, item in
                TextLineAnchor(offset: CTLineGetStringRange(item).location, fraction: Double(max(0, rect.height - origins[index].y + 24) / max(1, size.height)))
            }
            pages.append(TextPage(range: range, attributed: full.attributedSubstring(from: range), anchors: anchors))
            guard pages.count <= 50_000 else { throw DocumentError.tooLarge }
            offset += count
        }
        if pages.isEmpty { pages.append(TextPage(range: NSRange(location: 0, length: 0), attributed: NSAttributedString(string: ""), anchors: [])) }
        return (pages, CGFloat(metrics.line))
    }
}
