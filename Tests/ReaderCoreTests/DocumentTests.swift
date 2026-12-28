import XCTest
@testable import ReaderCore

final class DocumentTests: XCTestCase {
    func testChapterVocabularyAndOffsets() {
        let source = "\u{FEFF}开头正文\r\n第一卷 开始\n第壹章 标题\n正文正文正文\n後記\n尾声正文\n## Markdown\n内容\u{000C}保留文字\nChapter IV End\nEnd"
        let document = ChapterParser.parse(source)
        XCTAssertEqual(document.chapters.map(\.title), ["第一卷 开始", "第壹章 标题", "後記", "Markdown", "Chapter IV End"])
        XCTAssertEqual(document.chapters[1].depth, 1)
        XCTAssertEqual(document.chapters[2].depth, 0)
        XCTAssertTrue(document.text.contains("保留文字"))
        for entry in document.chapters { XCTAssertLessThan(entry.offset, document.text.utf16.count) }
    }
    func testPrintedContentsFoldWithoutTextLoss() {
        let source = "目录\n第一章 开始\n第二章 继续\n第三章 结束\n\n第一章 开始\n" + Array(repeating: "正文", count: 100).joined()
        let result = ChapterParser.parse(source)
        XCTAssertEqual(result.chapters.count, 2)
        XCTAssertEqual(result.text, source)
    }
    func testEncodingAndTruncatedSample() throws {
        let text = "第一章 中文測試\n正文。"
        for charset in [TextCharset.utf8, .utf16LE, .utf16BE, .gb18030, .gbk, .big5] {
            guard let encoding = charset.encoding, let bytes = text.data(using: encoding) else { XCTFail("Missing system encoding"); continue }
            XCTAssertEqual(try TextDecoder.decode(bytes, preferred: charset).text, text)
        }
        let long = String(repeating: "a", count: 65535) + "中" + "尾"
        XCTAssertEqual(try TextDecoder.decode(Data(long.utf8)).text, long)
        XCTAssertEqual(try TextDecoder.decode(Data([0xFF, 0xFE]) + text.data(using: .utf16LittleEndian)!).text, text)
        XCTAssertEqual(try TextDecoder.decode(Data([0xFE, 0xFF]) + text.data(using: .utf16BigEndian)!).text, text)
        XCTAssertEqual(try TextDecoder.decode(text.data(using: .utf16LittleEndian)!).text, text)
    }
    func testComicSafety() {
        let xml = "<ComicInfo><Series>系列</Series><Title>标题</Title><Nested><Title>忽略</Title></Nested></ComicInfo>"
        XCTAssertEqual(ComicInfoParser.parse(Data(xml.utf8))?.title, "标题")
        XCTAssertNil(ComicInfoParser.parse(Data("<!DOCTYPE ComicInfo [<!ENTITY ext SYSTEM 'file:///private/test'>]><ComicInfo/>".utf8)))
        XCTAssertNil(ComicInfoParser.parse("<!DOCTYPE ComicInfo><ComicInfo/>".data(using: .utf16LittleEndian)!))
        XCTAssertNil(ComicInfoParser.parse(Data(repeating: 32, count: 524289)))
        let exact = "<ComicInfo>" + String(repeating: " ", count: 524288 - 23) + "</ComicInfo>"
        XCTAssertEqual(exact.utf8.count, 524288)
        XCTAssertNotNil(ComicInfoParser.parse(Data(exact.utf8)))
        XCTAssertNil(ComicInfoParser.parse(Data(("<ComicInfo>" + String(repeating: "<a>", count: 32) + String(repeating: "</a>", count: 32) + "</ComicInfo>").utf8)))
        let field = "<ComicInfo><Title>" + String(repeating: "a", count: 600) + "</Title></ComicInfo>"
        XCTAssertEqual(ComicInfoParser.parse(Data(field.utf8))?.title?.utf16.count, 512)
    }
}
