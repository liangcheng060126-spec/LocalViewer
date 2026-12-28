import SwiftUI

@MainActor struct SpeedPanel: View {
    @ObservedObject var driver: AutoTurnDriver
    @ObservedObject var session: ReaderSession
    private var modeKey: String {
        if session.book.kind == .text { return driver.mode == .scroll ? "reader_auto_turn_line" : "reader_auto_turn_page_scroll" }
        return driver.mode == .scroll ? "reader_auto_turn_scroll" : "reader_auto_turn_page"
    }
    var body: some View {
        GeometryReader { geometry in
            HStack {
                Spacer()
                if driver.collapsed {
                    Button(action: driver.expand) {
                        Image(systemName: "chevron.left").frame(width: 24, height: 48).background(Color.black.opacity(0.32)).cornerRadius(12)
                            .frame(width: 44, height: 60).contentShape(Rectangle())
                    }.accessibilityLabel(Text("reader_auto_turn_expand"))
                } else {
                    panel(height: min(300, max(120, geometry.size.height * 0.72)))
                }
            }.padding(.trailing, 8).frame(maxHeight: .infinity)
        }.foregroundColor(.white)
    }
    private func panel(height: CGFloat) -> some View {
        VStack(spacing: 5) {
            Button(action: driver.stop) { Image(systemName: "xmark").frame(width: 44, height: 28) }.accessibilityLabel(Text("stop"))
            Text(ReaderRules.multiplier(driver.position)).font(.caption.monospacedDigit()).minimumScaleFactor(0.5).lineLimit(1)
            Text(LocalizedStringKey(modeKey)).font(.system(size: 10)).lineLimit(2)
            rail
            Button("1×") { driver.speed(0); driver.scheduleCollapse() }.frame(minHeight: 28)
            if session.book.kind == .image {
                Button { driver.stop(); session.showImageMenu = true } label: { Image(systemName: "ellipsis").frame(width: 44, height: 24) }.accessibilityLabel(Text("page_menu"))
            }
        }.padding(.vertical, 6).frame(width: 72, height: height).background(Color.black.opacity(0.26)).cornerRadius(18)
    }
    private var rail: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 4)
                Circle().fill(Color.white).frame(width: 20, height: 20).offset(y: CGFloat((driver.position + 1) / 2) * max(0, geometry.size.height - 20))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    driver.panelTouching(); driver.speed(Double(value.location.y / max(1, geometry.size.height)) * 2 - 1)
                }.onEnded { _ in driver.scheduleCollapse() })
                .accessibilityElement().accessibilityLabel(Text("speed"))
                .accessibilityValue(ReaderRules.multiplier(driver.position))
                .accessibilityAdjustableAction { direction in driver.speed(driver.position + (direction == .increment ? -0.05 : 0.05)); driver.scheduleCollapse() }
        }.frame(minHeight: 20)
    }
}
