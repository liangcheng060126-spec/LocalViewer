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
    static func parse(_ input: String, isCancelled: () -> Bool = { false }) throws -> ChapterDocument {
        if isCancelled() { throw CancellationError() }
        let text = normalize(input)
        let markdown = try! NSRegularExpression(pattern: #"^(#{1,6})\s+(.+)$"#)
        let markdownPrefix = try! NSRegularExpression(pattern: #"^#{1,6}\s"#)
        let volume = try! NSRegularExpression(pattern: "^(?:第" + number + "[卷部篇册冊]|(?i:part)\\s+" + number + ")" + suffix + "$")
        let chapter = try! NSRegularExpression(pattern: "^(?:第" + number + "[章节節回部卷篇册冊]|(?i:chapter|part)\\s+" + number + ")" + suffix + "$")
        let special = try! NSRegularExpression(pattern: "^(?:序章|楔子|引子|前言|后记|後記|尾声|尾聲|终章|終章|番外|(?i:prologue|epilogue)|(?:附录|附錄|(?i:appendix))" + suffix + ")$")
        let contents = try! NSRegularExpression(pattern: #"(?i)^(?:contents|table\s+of\s+contents|toc|目录|目錄|目次|目\s*录)$"#)
        var entries: [ContentsEntry] = []
        var isContents: [Bool] = []
        var hasVolume = false
        let ns = text as NSString
        let separators = CharacterSet(charactersIn: "\n\u{000C}")
        let nonWhitespace = CharacterSet.whitespacesAndNewlines.inverted
        func trimmedRange(_ range: NSRange) -> NSRange {
            let first = ns.rangeOfCharacter(from: nonWhitespace, range: range)
            guard first.location != NSNotFound else { return NSRange(location: range.location, length: 0) }
            let last = ns.rangeOfCharacter(from: nonWhitespace, options: .backwards, range: range)
            return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        }
        var offset = 0
        // Stream ranges instead of allocating every line of a 64 MiB document.
        while offset < ns.length {
            if isCancelled() { throw CancellationError() }
            let delimiter = ns.rangeOfCharacter(from: separators, range: NSRange(location: offset, length: ns.length - offset))
            let end = delimiter.location == NSNotFound ? ns.length : delimiter.location
            let start = offset
            offset = delimiter.location == NSNotFound ? ns.length : NSMaxRange(delimiter)
            let titleRange = trimmedRange(NSRange(location: start, length: end - start))
            guard titleRange.length > 0 else { continue }
            // Long prose cannot match bounded chapter headings. Preserve long
            // Markdown titles while avoiding copies of every long body line.
            if titleRange.length > 80 {
                let prefix = ns.substring(with: NSRange(location: titleRange.location, length: min(8, titleRange.length)))
                guard markdownPrefix.firstMatch(in: prefix, range: NSRange(location: 0, length: prefix.utf16.count)) != nil else { continue }
            }
            let title = ns.substring(with: titleRange)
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
                entries.append(ContentsEntry(id: start, title: displayed, depth: depth, offset: start, page: 0))
                isContents.append(contents.firstMatch(in: title, range: range) != nil)
            }
        }
        var short = [Bool](repeating: false, count: entries.count)
        for i in entries.indices {
            if isCancelled() { throw CancellationError() }
            let start = min(ns.length, entries[i].offset)
            let end = i + 1 < entries.count ? entries[i + 1].offset : ns.length
            let titleRange = NSRange(location: 0, length: entries[i].title.utf16.count)
            guard !isContents[i], chapter.firstMatch(in: entries[i].title, range: titleRange) != nil else { continue }
            var cursor = start, firstLine = true, bodyCount = 0, valid = true
            while cursor < end {
                if isCancelled() { throw CancellationError() }
                let delimiter = ns.rangeOfCharacter(from: separators, range: NSRange(location: cursor, length: end - cursor))
                let lineEnd = delimiter.location == NSNotFound ? end : delimiter.location
                let lineStart = cursor
                cursor = delimiter.location == NSNotFound ? end : NSMaxRange(delimiter)
                if firstLine { firstLine = false; continue }
                let body = trimmedRange(NSRange(location: lineStart, length: lineEnd - lineStart))
                if body.length == 0 { continue }
                bodyCount += 1
                if bodyCount > 2 || body.length > 64 { valid = false; break }
            }
            short[i] = valid
        }
        var folded = Set<Int>()
        var i = 0
        while i < entries.count {
            if isCancelled() { throw CancellationError() }
            guard short[i] else { i += 1; continue }
            var end = i
            while end < entries.count && short[end] { end += 1 }
            if end - i >= 3 { for index in i..<end { folded.insert(index) } }
            i = end
        }
        return ChapterDocument(text: text, chapters: entries.enumerated().filter { !folded.contains($0.offset) }.map { $0.element })
    }
}
