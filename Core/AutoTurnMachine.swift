import Foundation

struct AutoTurnMachine {
    enum State: Equatable { case idle, holding, playing }
    enum Step: Equatable { case none, page(Int), scroll(Double) }
    private(set) var state: State = .idle
    private(set) var mode: AutoTurnMode = .page
    private(set) var direction = 1
    var position = 0.0
    private var previousTimestamp: Double?
    private(set) var credit = 1.0
    var active: Bool { state != .idle }

    mutating func begin(kind: ReaderKind, mode: AutoTurnMode, forward: Bool, position: Double) {
        guard state == .idle else { return }
        self.mode = mode; self.direction = forward ? 1 : -1
        self.position = ReaderRules.clamp(position)
        state = kind == .pdf ? .playing : .holding
        previousTimestamp = nil; credit = 1
    }
    mutating func release() {
        if state == .holding { state = .playing; previousTimestamp = nil; credit = 1 }
    }
    mutating func select(_ mode: AutoTurnMode) {
        if self.mode != mode { self.mode = mode; credit = 0 }
    }
    mutating func stop() { state = .idle; previousTimestamp = nil; credit = 1 }
    mutating func frame(timestamp: Double, distanceUnit: Double, ready: Bool = true) -> Step {
        guard state == .playing, timestamp.isFinite else { return .none }
        let dt = previousTimestamp.map { ReaderRules.clamp(timestamp - $0, 0, 0.1) } ?? 0
        previousTimestamp = timestamp
        guard ready else { return .none }
        let rate = ReaderRules.turnsPerSecond(position)
        if mode == .page {
            credit = min(2, credit + dt * rate)
            if credit >= 1 { credit -= 1; return .page(direction) }
            return .none
        }
        return .scroll(Double(direction) * max(0, distanceUnit) * rate * dt)
    }
}
