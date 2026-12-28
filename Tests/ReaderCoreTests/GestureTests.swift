import XCTest
@testable import ReaderCore

final class GestureTests: XCTestCase {
    func testDirectionLock() {
        XCTAssertEqual(HoldGesture.pending.updated(dx: 119.9, dy: 0), .pending)
        XCTAssertEqual(HoldGesture.pending.updated(dx: 120, dy: 0), .page)
        XCTAssertEqual(HoldGesture.pending.updated(dx: -120, dy: 0), .scroll)
        XCTAssertEqual(HoldGesture.pending.updated(dx: 125, dy: 100), .pending)
        XCTAssertEqual(HoldGesture.pending.updated(dx: 0, dy: 11).updated(dx: 500, dy: 0), .speed)
    }
    func testDoubleTapLifecycle() {
        var tracker = DoubleTapTracker()
        XCTAssertFalse(tracker.up(time: 1, x: 0, y: 0, duration: 0.1))
        XCTAssertTrue(tracker.up(time: 1.2, x: 40, y: 0, duration: 0.1))
        XCTAssertFalse(tracker.up(time: 2, x: 0, y: 0, duration: 0.1))
        XCTAssertFalse(tracker.up(time: 2.2, x: 41, y: 0, duration: 0.1))
        tracker.reset()
        XCTAssertFalse(tracker.up(time: 2.3, x: 41, y: 0, duration: 0.1))
        XCTAssertFalse(tracker.up(time: 3, x: 41, y: 0, duration: 0.1))
    }
    func testHoldingAndPDFImmediate() {
        for kind in [ReaderKind.image, .text, .pdf] {
            var machine = AutoTurnMachine()
            machine.begin(kind: kind, mode: .page, forward: false, position: -1)
            XCTAssertEqual(machine.state, kind == .pdf ? .playing : .holding)
            if kind != .pdf { XCTAssertEqual(machine.frame(timestamp: 0, distanceUnit: 100), .none) }
            machine.release()
            XCTAssertEqual(machine.frame(timestamp: 1, distanceUnit: 100), .page(-1))
            // Large gaps are capped; at most one page per display frame.
            XCTAssertEqual(machine.frame(timestamp: 9, distanceUnit: 100), .page(-1))
            XCTAssertLessThanOrEqual(machine.credit, 2)
            machine.select(.scroll)
            XCTAssertEqual(machine.credit, 0)
            machine.stop(); machine.stop()
            XCTAssertFalse(machine.active)
            XCTAssertEqual(machine.frame(timestamp: 10, distanceUnit: 100), .none)
        }
    }
    func testLayoutNotReadyRetainsPlaying() {
        var machine = AutoTurnMachine()
        machine.begin(kind: .text, mode: .scroll, forward: true, position: 0); machine.release()
        XCTAssertEqual(machine.frame(timestamp: 1, distanceUnit: 25, ready: false), .none)
        XCTAssertEqual(machine.state, .playing)
        if case .scroll(let value) = machine.frame(timestamp: 1.05, distanceUnit: 25) { XCTAssertEqual(value, 2.5, accuracy: 0.000001) }
        else { XCTFail("Expected a continuous step") }
    }
}
