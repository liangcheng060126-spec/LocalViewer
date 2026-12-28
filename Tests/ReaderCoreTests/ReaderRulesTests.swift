import XCTest
@testable import ReaderCore

final class ReaderRulesTests: XCTestCase {
    func testCurveAndMonotonicity() {
        XCTAssertEqual(ReaderRules.turnsPerSecond(-1), 12, accuracy: 0.000001)
        XCTAssertEqual(ReaderRules.turnsPerSecond(0), 2)
        XCTAssertEqual(ReaderRules.turnsPerSecond(1), 1 / 60.0, accuracy: 0.000001)
        XCTAssertEqual(ReaderRules.turnsPerSecond(4), ReaderRules.turnsPerSecond(1))
        for i in -100..<100 { XCTAssertGreaterThan(ReaderRules.turnsPerSecond(Double(i) / 100), ReaderRules.turnsPerSecond(Double(i + 1) / 100)) }
    }
    func testPersistenceAndDefaults() {
        for i in [-10000, -1, 0, 1, 10000] { XCTAssertEqual(ReaderRules.savedPosition(ReaderRules.restoredPosition(i)), i) }
        XCTAssertEqual(ReaderRules.savedPosition(-0.00005), 0)
        XCTAssertEqual(ReaderRules.mode(saved: 0, layout: .webtoon), .scroll)
        XCTAssertEqual(ReaderRules.mode(saved: -3, layout: .leftToRight), .page)
        XCTAssertEqual(ReaderRules.mode(saved: 2, layout: .webtoon), .page)
        XCTAssertEqual(ReaderRules.multiplier(0), "1.00×")
        XCTAssertEqual(ReaderRules.multiplier(1), "0.008×")
    }
    func testTapRegions() {
        XCTAssertEqual(ReaderRules.tap(x: 0.1, y: 0.5, horizontal: true, rtl: true), .next)
        XCTAssertEqual(ReaderRules.tap(x: 0.5, y: 0.1, horizontal: false, rtl: false), .previous)
        XCTAssertEqual(ReaderRules.tap(x: 0.1, y: 0.9, horizontal: false, rtl: false), .next)
    }
    func testIndependentModeMemoryAndSharedSpeed() throws {
        let name = "ReaderCoreTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let image = try XCTUnwrap(ReaderRules.modeMemoryKey(kind: .image))
        let text = try XCTUnwrap(ReaderRules.modeMemoryKey(kind: .text))
        XCTAssertNotEqual(image, text); XCTAssertNil(ReaderRules.modeMemoryKey(kind: .pdf))
        defaults.set(AutoTurnMode.page.rawValue, forKey: image)
        defaults.set(AutoTurnMode.scroll.rawValue, forKey: text)
        defaults.set(ReaderRules.savedPosition(-0.5), forKey: "reader_auto_turn_position")
        XCTAssertEqual(ReaderRules.mode(saved: defaults.integer(forKey: image), layout: .webtoon), .page)
        XCTAssertEqual(ReaderRules.mode(saved: defaults.integer(forKey: text), layout: .leftToRight), .scroll)
        XCTAssertEqual(ReaderRules.restoredPosition(defaults.integer(forKey: "reader_auto_turn_position")), -0.5)
    }
    func testAllSpreadsAndRoundTrips() {
        for count in 0...11 {
            for cover in [false, true] {
                for rtl in [false, true] {
                    let layout = SpreadLayout(pageCount: count, dual: true, cover: cover, rtl: rtl)
                    let flattened = (0..<layout.count).flatMap { layout.pages(in: $0).compactMap { $0 } }.sorted()
                    XCTAssertEqual(flattened, Array(0..<count))
                    for page in 0..<count { XCTAssertTrue(layout.pages(in: layout.slot(for: page)).contains(page)) }
                }
            }
        }
        XCTAssertEqual(SpreadLayout(pageCount: 5, dual: true, cover: true, rtl: true).pages(in: 0), [nil, 0])
    }
}
