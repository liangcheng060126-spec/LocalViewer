import Foundation
import UIKit

@MainActor final class ReaderGestures: NSObject, UIGestureRecognizerDelegate {
    private weak var controller: ReaderCanvasController?
    private let session: ReaderSession
    private let driver: AutoTurnDriver
    private let touch = CanvasTouchRecognizer()
    private let edge = UIPanGestureRecognizer()
    private let twoFinger = UITapGestureRecognizer()
    private var activeDoubleTap = DoubleTapTracker()
    private var optionalDoubleTap = DoubleTapTracker()
    private var tapTask: Task<Void, Never>?
    private var origin = CGPoint.zero
    private var startSpeed = 0.0
    private var direction: HoldGesture = .pending
    private var zoomHolding = false
    private var zoomWasReset = false
    private var modeApplied = false

    init(controller: ReaderCanvasController, session: ReaderSession, driver: AutoTurnDriver) {
        self.controller = controller; self.session = session; self.driver = driver
        super.init()
        touch.delegate = self; edge.delegate = self; twoFinger.delegate = self
        touch.onDown = { [weak self] point in self?.down(point) }
        touch.onHold = { [weak self] point in self?.hold(point) }
        touch.onMove = { [weak self] point in self?.move(point) }
        touch.onUp = { [weak self] point, time, duration, held in self?.up(point, time: time, duration: duration, held: held) }
        touch.onCancel = { [weak self] multi in self?.cancel(multi: multi) }
        edge.maximumNumberOfTouches = 1; edge.addTarget(self, action: #selector(edgeMoved(_:)))
        twoFinger.numberOfTouchesRequired = 2; twoFinger.numberOfTapsRequired = 2
        twoFinger.addTarget(self, action: #selector(resetZoom(_:)))
        controller.view.addGestureRecognizer(touch); controller.view.addGestureRecognizer(edge); controller.view.addGestureRecognizer(twoFinger)
        controller.scrollRecognizer.require(toFail: edge)
    }
    func reset() {
        touch.clearTimer(); activeDoubleTap.reset(); optionalDoubleTap.reset(); tapTask?.cancel(); tapTask = nil
        direction = .pending
        if zoomHolding && !session.preferences.bool("pref_press_hold_zoom_toggle") { session.zoomAction?(1, nil, false) }
        zoomHolding = false
    }
    private func down(_ point: CGPoint) {
        let zoom = session.holdZoom > 0 && !driver.active
        touch.holdDelay = zoom ? max(0.001, ReaderRules.longPressSeconds * 2 / 5) : ReaderRules.longPressSeconds
        touch.allowHold = !driver.active
        if !driver.active { activeDoubleTap.reset() }
    }
    private func hold(_ point: CGPoint) {
        tapTask?.cancel(); optionalDoubleTap.reset(); activeDoubleTap.reset()
        guard !driver.active else { return }
        origin = point; startSpeed = session.preferences.position; direction = .pending; modeApplied = false
        if session.holdZoom > 0 {
            zoomHolding = true
            zoomWasReset = session.preferences.bool("pref_press_hold_zoom_toggle") && (session.zoomScaleAction?() ?? 1) > 1.01
            UIView.animate(withDuration: 0.12) { self.session.zoomAction?(self.zoomWasReset ? 1 : self.session.holdZoom, point, false) }
        } else { driver.begin(at: point) }
    }
    private func move(_ point: CGPoint) {
        activeDoubleTap.reset(); optionalDoubleTap.reset(); tapTask?.cancel()
        if zoomHolding { if !zoomWasReset { session.zoomPanAction?(CGPoint(x: point.x - origin.x, y: point.y - origin.y)) }; return }
        guard driver.active else { return }
        let dx = Double(point.x - origin.x), dy = Double(point.y - origin.y)
        let threshold = UIDevice.current.userInterfaceIdiom == .pad ? 104.0 : 120.0
        if session.book.kind == .pdf {
            if direction == .pending && abs(dy) > 10 && abs(dy) > abs(dx) * 1.25 { direction = .speed }
        } else { direction = direction.updated(dx: dx, dy: dy, threshold: threshold) }
        switch direction {
        case .pending: break
        case .speed: driver.speed(startSpeed + dy / max(1, Double(session.viewport.height) * 0.25))
        case .scroll: if !modeApplied { driver.select(.scroll); modeApplied = true }
        case .page: if !modeApplied { driver.select(.page); modeApplied = true }
        }
    }
    private func up(_ point: CGPoint, time: Double, duration: Double, held: Bool) {
        if zoomHolding {
            if !session.preferences.bool("pref_press_hold_zoom_toggle") { session.zoomAction?(1, nil, true) }
            zoomHolding = false; return
        }
        if held { if driver.active { driver.release() }; return }
        if driver.active {
            if activeDoubleTap.up(time: time, x: Double(point.x), y: Double(point.y), duration: duration) { driver.stop() }
            return
        }
        guard session.ready else { return }
        if session.preferences.integer("reader_double_tap_action") == 1 {
            if optionalDoubleTap.up(time: time, x: Double(point.x), y: Double(point.y), duration: duration) {
                tapTask?.cancel(); tapTask = nil
                session.zoomAction?((session.zoomScaleAction?() ?? 1) > 1.05 ? 1 : 2, point, true)
            } else if session.preferences.bool("reader_fast_tap") { session.tap(at: point) }
            else {
                tapTask?.cancel()
                tapTask = Task { [weak self] in
                    do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
                    self?.session.tap(at: point)
                }
            }
        } else { session.tap(at: point) }
    }
    private func cancel(multi: Bool) {
        activeDoubleTap.reset(); optionalDoubleTap.reset(); tapTask?.cancel()
        // A second finger inherits the current scale for pinch; a true cancellation restores a momentary hold zoom.
        if zoomHolding && !multi && !session.preferences.bool("pref_press_hold_zoom_toggle") { session.zoomAction?(1, nil, true) }
        zoomHolding = false; direction = .pending; driver.stop()
    }
    @objc private func edgeMoved(_ gesture: UIPanGestureRecognizer) { if gesture.state == .began { session.openContents() } }
    @objc private func resetZoom(_ gesture: UITapGestureRecognizer) { driver.stop(); session.zoomAction?(1, nil, true) }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let view = controller?.view else { return false }
        if gestureRecognizer === edge {
            let point = touch.location(in: view)
            let height = min(200, view.bounds.height); let top = (view.bounds.height - height) / 2
            return point.x <= 24 && point.y >= top && point.y <= top + height
        }
        return !(touch.view is UIControl)
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === edge {
            let delta = edge.translation(in: controller?.view)
            return delta.x > 10 && delta.x > abs(delta.y) * 1.5 && edge.numberOfTouches <= 1
        }
        return true
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === twoFinger || otherGestureRecognizer === twoFinger || gestureRecognizer is UIPinchGestureRecognizer || otherGestureRecognizer is UIPinchGestureRecognizer
    }
}

@MainActor private final class CanvasTouchRecognizer: UIGestureRecognizer {
    var onDown: ((CGPoint) -> Void)?
    var onHold: ((CGPoint) -> Void)?
    var onMove: ((CGPoint) -> Void)?
    var onUp: ((CGPoint, Double, Double, Bool) -> Void)?
    var onCancel: ((Bool) -> Void)?
    var holdDelay = 0.5
    var allowHold = true
    private var timer: Timer?
    private var origin = CGPoint.zero
    private var lastPoint = CGPoint.zero
    private var started = 0.0
    private var holding = false
    init() { super.init(target: nil, action: nil); cancelsTouchesInView = true; delaysTouchesBegan = false; delaysTouchesEnded = false }
    func clearTimer() { timer?.invalidate(); timer = nil }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard (event.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0) == 1, let touch = touches.first else {
            clearTimer(); onCancel?(true); state = holding ? .cancelled : .failed; return
        }
        origin = touch.location(in: view); lastPoint = origin; started = touch.timestamp; holding = false
        onDown?(origin)
        if allowHold {
            timer = Timer.scheduledTimer(withTimeInterval: holdDelay, repeats: false) { [weak self] _ in
                guard let self = self, self.state == .possible else { return }
                self.holding = true; self.state = .began; self.onHold?(self.lastPoint)
            }
        }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first else { return }; lastPoint = touch.location(in: view)
        if holding { state = .changed; onMove?(lastPoint) }
        else if hypot(lastPoint.x - origin.x, lastPoint.y - origin.y) > 10 { clearTimer(); onCancel?(false); state = .failed }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        clearTimer()
        guard state != .failed, state != .cancelled, let touch = touches.first else { return }
        onUp?(touch.location(in: view), touch.timestamp, touch.timestamp - started, holding)
        state = .ended
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { clearTimer(); onCancel?(false); state = .cancelled }
    override func reset() { super.reset(); clearTimer(); holding = false }
}
