import Foundation
import Combine

@MainActor final class ReaderPreferences: ObservableObject {
    static let defaults: [String: Any] = [
        "reader_auto_turn_position": 0, "image_auto_turn_mode": 0, "ebook_auto_turn_mode": 0,
        "reader_double_tap_action": 0, "reader_fast_tap": false, "pref_double_tap_to_zoom": false,
        "pref_press_hold_zoom": 0, "pref_last_press_hold_zoom": 160, "pref_press_hold_zoom_toggle": false,
        "pref_default_reading_mode_key": 4, "pref_dual_page_landscape": true, "pref_landscape_cover_mode": 2,
        "pref_dual_page_gap": false, "pref_webtoon_landscape_mode": 1, "pref_pdf_webtoon_landscape_mode": 2,
        "pref_webtoon_rtl": true, "pref_ebook_charset": 0, "pref_ebook_font_size": 24, "pref_ebook_line_height": 150
    ]
    private let store: UserDefaults
    @Published private(set) var revision = 0
    init(store: UserDefaults = .standard) {
        self.store = store
        if store.object(forKey: "reader_double_tap_action") == nil, store.bool(forKey: "pref_double_tap_to_zoom") {
            store.set(1, forKey: "reader_double_tap_action")
        }
        store.register(defaults: Self.defaults)
    }
    func integer(_ key: String) -> Int { store.integer(forKey: key) }
    func bool(_ key: String) -> Bool { store.bool(forKey: key) }
    func set(_ key: String, _ value: Int) {
        store.set(value, forKey: key)
        if !["reader_auto_turn_position", "image_auto_turn_mode", "ebook_auto_turn_mode"].contains(key) { revision += 1 }
    }
    func set(_ key: String, _ value: Bool) { store.set(value, forKey: key); revision += 1 }
    var position: Double {
        get { ReaderRules.restoredPosition(integer("reader_auto_turn_position")) }
        set { set("reader_auto_turn_position", ReaderRules.savedPosition(newValue)) }
    }
    var layout: ReadingMode { ReadingMode(rawValue: integer("pref_default_reading_mode_key")) ?? .webtoon }
    func autoMode(kind: ReaderKind, layout: ReadingMode) -> AutoTurnMode {
        guard let key = ReaderRules.modeMemoryKey(kind: kind) else { return layout.continuous ? .scroll : .page }
        return ReaderRules.mode(saved: integer(key), layout: layout)
    }
    func remember(_ mode: AutoTurnMode, kind: ReaderKind) {
        guard let key = ReaderRules.modeMemoryKey(kind: kind) else { return }
        set(key, mode.rawValue)
    }
}
