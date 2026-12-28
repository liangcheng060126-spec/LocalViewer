import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

struct ComicMetadata: Codable, Equatable {
    var series: String?
    var number: String?
    var title: String?
    var writer: String?
}
enum ComicInfoParser {
    static let maxBytes = 524_288
    static func parse(_ data: Data) -> ComicMetadata? {
        guard (1...maxBytes).contains(data.count) else { return nil }
        // Removing NULs catches declarations in UTF-16/32 as well as UTF-8.
        let ascii = String(decoding: data.filter { $0 != 0 }, as: UTF8.self).uppercased()
        guard !ascii.contains("<!DOCTYPE"), !ascii.contains("<!ENTITY") else { return nil }
        let delegate = ComicDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        #if canImport(Darwin)
        parser.externalEntityResolvingPolicy = .never
        #endif
        parser.delegate = delegate
        guard parser.parse(), delegate.valid, delegate.depth == 0 else { return nil }
        return delegate.metadata
    }
}
private final class ComicDelegate: NSObject, XMLParserDelegate {
    var metadata = ComicMetadata()
    var depth = 0
    var valid = true
    private var field: String?
    private var value = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        depth += 1
        if depth > 32 || (depth == 1 && elementName.lowercased() != "comicinfo") { valid = false; parser.abortParsing(); return }
        if depth == 2 {
            let key = elementName.lowercased()
            field = ["series", "number", "title", "writer"].contains(key) ? key : nil
            value = ""
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard depth == 2, field != nil else { return }
        let remaining = 512 - value.utf16.count
        if remaining > 0 { value += String(decoding: string.utf16.prefix(remaining), as: UTF16.self) }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let text = String(data: CDATABlock, encoding: .utf8) { self.parser(parser, foundCharacters: text) }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if depth == 2, let field = field {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let result: String? = text.isEmpty ? nil : text
            switch field {
            case "series": metadata.series = result
            case "number": metadata.number = result
            case "title": metadata.title = result
            case "writer": metadata.writer = result
            default: break
            }
            self.field = nil
        }
        depth -= 1
    }
    func parser(_ parser: XMLParser, resolveExternalEntityName name: String, systemID: String?) -> Data? {
        valid = false; parser.abortParsing(); return nil
    }
}
