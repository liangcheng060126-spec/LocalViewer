import SwiftUI
import UIKit
import Combine

@MainActor struct ReaderScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var session: ReaderSession
    @StateObject private var driver: AutoTurnDriver
    @ObservedObject private var preferences: ReaderPreferences
    @State private var showSettings = false
    init(book: Book, store: LibraryStore, preferences: ReaderPreferences) {
        let session = ReaderSession(book: book, store: store, preferences: preferences)
        _session = StateObject(wrappedValue: session); _driver = StateObject(wrappedValue: AutoTurnDriver(session: session))
        self.preferences = preferences
    }
    var body: some View {
        ZStack {
            ReaderCanvas(session: session, driver: driver)
            if !session.ready {
                if let error = session.errorKey {
                    VStack(spacing: 20) {
                        Text(LocalizedStringKey(error))
                        Button("retry") { session.reload() }
                        if session.book.kind == .text { Button("charset_auto_retry") { session.reload(charset: .automatic) } }
                        Button("back") { dismiss() }
                    }.padding().background(.regularMaterial)
                }
                else { ProgressView("loading") }
            }
            if session.menuVisible { controls }
            if driver.active { SpeedPanel(driver: driver, session: session) }
        }.background(Color(uiColor: .systemBackground))
            .onAppear { driver.attach(); session.begin() }
            .onDisappear { session.end() }
            .onChange(of: scenePhase) { if $0 != .active { driver.stop(); session.flush() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in driver.stop(); session.flush() }
            .onChange(of: preferences.revision) { _ in session.preferencesChanged() }
            .sheet(isPresented: $session.showContents) { ContentsView(session: session) }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsView(preferences: preferences, diagnostics: nil, store: nil) } }
            .confirmationDialog("page_menu", isPresented: $session.showImageMenu, titleVisibility: .visible) {
                Button("contents") { session.openContents() }
                Button("reset_zoom") { session.zoomAction?(1, nil, true) }
                Button("cancel", role: .cancel) {}
            }
            .alert("error_title", isPresented: Binding(get: { session.ready && session.errorKey != nil }, set: { if !$0 { session.clearError() } })) {
                Button("ok", role: .cancel) { session.clearError() }
            } message: { Text("error_save") }
    }
    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Button { driver.stop(); session.flush(); dismiss() } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }.accessibilityLabel(Text("back"))
                Text(session.book.title).lineLimit(1)
                Spacer()
                Button { session.openContents() } label: { Image(systemName: "list.bullet") }.accessibilityLabel(Text("contents"))
                layoutMenu
                Button { driver.stop(); showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel(Text("settings"))
            }.padding(12).background(.regularMaterial)
            Spacer()
            VStack(spacing: 6) {
                if session.book.kind == .text { charsetMenu }
                Slider(value: Binding(get: { Double(session.page) }, set: { session.jump(Int($0)) }), in: 0...Double(max(1, session.pageCount - 1)), step: 1).disabled(!session.ready)
                Text("\(min(session.pageCount, session.page + 1)) / \(session.pageCount)").font(.caption.monospacedDigit())
            }.padding(12).background(.regularMaterial)
        }
    }
    private var layoutMenu: some View {
        Menu {
            ForEach([ReadingMode.leftToRight, .rightToLeft, .vertical, .webtoon, .continuousVertical, .horizontalStrip], id: \.rawValue) { mode in
                Button(LocalizedStringKey("layout_\(mode.rawValue)")) { session.selectLayout(mode) }
            }
        } label: { Image(systemName: "rectangle.split.2x1") }.accessibilityLabel(Text("reading_layout")).disabled(!session.ready)
    }
    private var charsetMenu: some View {
        Picker("charset", selection: Binding(get: { session.requestedCharset }, set: { value in driver.stop(); session.reload(charset: value) })) {
            ForEach(TextCharset.allCases, id: \.rawValue) { value in Text(LocalizedStringKey(value.label)).tag(value) }
        }.pickerStyle(.menu)
    }
}
