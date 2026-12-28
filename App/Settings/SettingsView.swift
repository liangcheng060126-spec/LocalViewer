import SwiftUI
import Foundation

@MainActor struct SettingsView: View {
    @ObservedObject var preferences: ReaderPreferences
    var diagnostics: DiagnosticsService?
    var store: LibraryStore?
    var body: some View {
        Form {
            Section("gestures") {
                Picker("double_tap", selection: integer("reader_double_tap_action")) { Text("off").tag(0); Text("zoom").tag(1) }
                Toggle("fast_tap", isOn: boolean("reader_fast_tap"))
                Picker("hold_zoom", selection: integer("pref_press_hold_zoom")) {
                    Text("off").tag(0)
                    ForEach([120, 140, 160, 180, 200], id: \.self) { value in Text(String(format: "%.1f×", Double(value) / 100)).tag(value) }
                }.onChange(of: preferences.integer("pref_press_hold_zoom")) { value in if value > 0 { preferences.set("pref_last_press_hold_zoom", value) } }
                Button("restore_hold_zoom") { preferences.set("pref_press_hold_zoom", preferences.integer("pref_last_press_hold_zoom")) }
                Toggle("hold_zoom_toggle", isOn: boolean("pref_press_hold_zoom_toggle"))
                Text("gesture_help").font(.caption).foregroundColor(.secondary)
            }
            Section("pages") {
                Toggle("dual_landscape", isOn: boolean("pref_dual_page_landscape"))
                Picker("cover_mode", selection: integer("pref_landscape_cover_mode")) { Text("automatic").tag(0); Text("cover_single").tag(1); Text("off").tag(2) }
                Toggle("page_gap", isOn: boolean("pref_dual_page_gap"))
                Toggle("strip_rtl", isOn: boolean("pref_webtoon_rtl"))
                Picker("image_landscape", selection: integer("pref_webtoon_landscape_mode")) { Text("horizontal_strip").tag(1); Text("vertical_continuous").tag(2) }
                Picker("pdf_landscape", selection: integer("pref_pdf_webtoon_landscape_mode")) { Text("vertical_continuous").tag(1); Text("dual_pages").tag(2) }
            }
            Section("text_settings") {
                Stepper("\(NSLocalizedString("font_size", comment: "")): \(preferences.integer("pref_ebook_font_size"))", value: integer("pref_ebook_font_size"), in: 12...48)
                Stepper("\(NSLocalizedString("line_height", comment: "")): \(preferences.integer("pref_ebook_line_height"))%", value: integer("pref_ebook_line_height"), in: 100...200, step: 10)
                Picker("charset", selection: integer("pref_ebook_charset")) { ForEach(TextCharset.allCases, id: \.rawValue) { Text(LocalizedStringKey($0.label)).tag($0.rawValue) } }
            }
            if let diagnostics = diagnostics, let store = store {
                Section("diagnostics") { NavigationLink("diagnostics") { DiagnosticsView(service: diagnostics, store: store) } }
            }
            Section("about") { Text("LocalViewer Reader 1.0.0 (1)"); Text("rules_baseline").font(.caption); Text("offline_notice").font(.caption) }
        }.navigationTitle("settings")
    }
    private func integer(_ key: String) -> Binding<Int> { Binding(get: { preferences.integer(key) }, set: { preferences.set(key, $0) }) }
    private func boolean(_ key: String) -> Binding<Bool> { Binding(get: { preferences.bool(key) }, set: { preferences.set(key, $0) }) }
}
