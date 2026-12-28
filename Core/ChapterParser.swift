import Foundation

struct ChapterDocument {
    let text: String
    let chapters: [ContentsEntry]
}
enum ChapterParser {
    // Vocabulary follows txtautotoc (MIT); see NOTICE. Text is retained even when printed TOC entries are folded.
    static let number = "[0-9０-９零〇一二三四五六七八九十百千两兩壹贰貳叁參肆伍陆陸柒捌玖拾佰仟廿卅IVXLCDMivxlcdm]+"
    static let suffix = #"(?:[\s\p{Z}\-:：.、，。!！?？\[\]【】()（）《》·_].*)?"#
    static func normalize(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        return result
    }
    static func parse(_ input: String) -> ChapterDocument {
        let text = normalize(input)
        let markdown = try! NSRegularExpression(pattern: #"^(#{1,6})\s+(.+)$"#)
        let volume = try! NSRegularExpression(pattern: "^(?:第" + number + "[卷部篇册冊]|(?i:part)\\s+" + number + ")" + suffix + "$")
        let chapter = try! NSRegularExpression(pattern: "^(?:第" + number + "[章节節回部卷篇册冊]|(?i:chapter|part)\\s+" + number + ")" + suffix + "$")
        let special = try! NSRegularExpression(pattern: "^(?:序章|楔子|引子|前言|后记|後記|尾声|尾聲|终章|終章|番外|(?i:prologue|epilogue)|(?:附录|附錄|(?i:appendix))" + suffix + ")$")
        let contents = try! NSRegularExpression(pattern: #"(?i)^(?:contents|table\s+of\s+contents|toc|目录|目錄|目次|目\s*录)$"#)
        var entries: [ContentsEntry] = []
        var isContents: [Bool] = []
        var offset = 0
        var hasVolume = false
        // A form feed separates body sections without dropping the rest of its line.
        let lines = text.components(separatedBy: CharacterSet(charactersIn: "\n\u{000C}"))
        for line in lines {
            let title = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let range = NSRange(location: 0, length: title.utf16.count)
            var depth: Int?
            var displayed = title
            if let m = markdown.firstMatch(in: title, range: range), let r = Range(m.range(at: 1), in: title), let t = Range(m.range(at: 2), in: title) {
                depth = title[r].count - 1; displayed = String(title[t])
            } else if range.length <= 80 {
                if volume.firstMatch(in: title, range: range) != nil { depth = 0; hasVolume = true }
                else if special.firstMatch(in: title, range: range) != nil { depth = 0 }
                else if chapter.firstMatch(in: title, range: range) != nil { depth = hasVolume ? 1 : 0 }
                else if contents.firstMatch(in: title, range: range) != nil { depth = 0 }
            }
            if let depth = depth {
                entries.append(ContentsEntry(id: offset, title: displayed, depth: depth, offset: offset, page: 0))
                isContents.append(contents.firstMatch(in: title, range: range) != nil)
            }
            offset += line.utf16.count + 1
        }
        let ns = text as NSString
        var short = [Bool](repeating: false, count: entries.count)
        for i in entries.indices {
            let start = min(ns.length, entries[i].offset)
            let end = i + 1 < entries.count ? entries[i + 1].offset : ns.length
            let block = ns.substring(with: NSRange(location: start, length: max(0, end - start)))
            let body = block.components(separatedBy: CharacterSet(charactersIn: "\n\u{000C}")).dropFirst()
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            let titleRange = NSRange(location: 0, length: entries[i].title.utf16.count)
            short[i] = !isContents[i] && chapter.firstMatch(in: entries[i].title, range: titleRange) != nil && body.count <= 2 && body.allSatisfy { (1...64).contains($0.utf16.count) }
        }
        var folded = Set<Int>()
        var i = 0
        while i < entries.count {
            guard short[i] else { i += 1; continue }
            var end = i
            while end < entries.count && short[end] { end += 1 }
            if end - i >= 3 { for index in i..<end { folded.insert(index) } }
            i = end
        }
        return ChapterDocument(text: text, chapters: entries.enumerated().filter { !folded.contains($0.offset) }.map { $0.element })
    }
}
