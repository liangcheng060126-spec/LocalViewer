import Foundation

enum ReaderKind: String, Codable, Hashable { case image, text, pdf }
enum AutoTurnMode: Int, Codable, Hashable { case scroll = 1, page = 2 }
enum ReadingMode: Int, Codable, CaseIterable, Hashable {
    case `default` = 0, leftToRight = 1, rightToLeft = 2, vertical = 3
    case webtoon = 4, continuousVertical = 5, slideshow = 6, horizontalStrip = 7
    var continuous: Bool { self == .webtoon || self == .continuousVertical || self == .horizontalStrip }
    var horizontal: Bool { self == .leftToRight || self == .rightToLeft || self == .horizontalStrip }
}
enum TapAction: Equatable { case previous, menu, next }
enum ReaderRules {
    static let longPressSeconds = 0.5
    static let touchSlop = 10.0
    static let edgeWidth = 24.0
    static let edgeHeight = 200.0
    static let manualViewportFraction = 0.75
    static let autoViewportFraction = 0.9
    static func clamp(_ value: Double, _ low: Double = -1, _ high: Double = 1) -> Double {
        value.isFinite ? min(high, max(low, value)) : 0
    }
    static func turnsPerSecond(_ position: Double) -> Double {
        let p = clamp(position)
        return p < 0 ? 2 * pow(6, -p) : 2 * pow(1 / 120.0, p)
    }
    static func restoredPosition(_ saved: Int) -> Double { Double(min(10_000, max(-10_000, saved))) / 10_000 }
    static func savedPosition(_ position: Double) -> Int { Int(floor(clamp(position) * 10_000 + 0.5)) }
    static func multiplier(_ position: Double) -> String {
        let value = turnsPerSecond(position) / 2
        return String(format: value < 0.1 ? "%.3f×" : "%.2f×", locale: Locale(identifier: "en_US_POSIX"), value)
    }
    static func mode(saved: Int, layout: ReadingMode) -> AutoTurnMode {
        AutoTurnMode(rawValue: saved) ?? (layout.continuous ? .scroll : .page)
    }
    static func modeMemoryKey(kind: ReaderKind) -> String? {
        switch kind { case .image: return "image_auto_turn_mode"; case .text: return "ebook_auto_turn_mode"; case .pdf: return nil }
    }
    static func tap(x: Double, y: Double, horizontal: Bool, rtl: Bool) -> TapAction {
        if horizontal {
            if x < 0.33 { return rtl ? .next : .previous }
            if x >= 0.66 { return rtl ? .previous : .next }
            return .menu
        }
        if y < 0.33 { return .previous }
        if y >= 0.66 { return .next }
        if x < 0.33 { return .previous }
        if x >= 0.66 { return .next }
        return .menu
    }
    static func textMetrics(slider: Int, width: Double, linePercent: Int) -> (font: Double, line: Double) {
        let display = max(1, floor(Double(min(48, max(12, slider))) * 360 / max(1, width) + 0.5))
        let font = max(1, width * display / 560)
        return (font, font * Double(min(200, max(100, linePercent))) / 100)
    }
}

enum HoldGesture: Equatable {
    case pending, speed, scroll, page
    func updated(dx: Double, dy: Double, threshold: Double = 120, slop: Double = 10) -> HoldGesture {
        guard self == .pending else { return self }
        if abs(dx) >= threshold && abs(dx) > abs(dy) * 1.25 { return dx < 0 ? .scroll : .page }
        if abs(dy) > slop && abs(dy) > abs(dx) * 1.25 { return .speed }
        return .pending
    }
}

struct DoubleTapTracker {
    private var previous: (time: Double, x: Double, y: Double)?
    mutating func reset() { previous = nil }
    mutating func up(time: Double, x: Double, y: Double, duration: Double) -> Bool {
        guard duration >= 0, duration < ReaderRules.longPressSeconds else { reset(); return false }
        let old = previous
        previous = (time, x, y)
        if let old = old, time - old.time >= 0, time - old.time <= 0.3,
           pow(x - old.x, 2) + pow(y - old.y, 2) <= 1600 {
            reset(); return true
        }
        return false
    }
}
