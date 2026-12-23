import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

extension AppController {
// MARK: Timer / tick (motion math lives in Core RollEngine)

    func startTimer(interval: Double = 1.0 / 60.0) {
        stopTimer()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        // The 0.12 s reaction pulse is only ~7 frames at 60 fps, so a
        // coalesced/delayed tick eats a visible chunk of it. Keep the
        // tolerance tiny so ticks are not batched late.
        t.tolerance = 0.001
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func stopTimer() { timer?.invalidate(); timer = nil }

    func tick() {
        engine.tuning = model.tuning
        let now = CACurrentMediaTime()
        let outcome = engine.tick(now: now)
        handleEngineEvents(outcome.events)
        if outcome.shouldRender { render(now: now) }
    }
}
