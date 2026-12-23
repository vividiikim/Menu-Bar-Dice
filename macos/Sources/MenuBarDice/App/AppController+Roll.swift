import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

extension AppController {
// MARK: Roll input (forwarded to Core RollEngine)

    func modeChanged() {
        engine.tuning = model.tuning
        // Same mode re-set (e.g. by the settings picker) must never clear a
        // settled result back to a random initial symbol; the engine
        // reports whether anything actually changed. A real change
        // applies immediately, even mid-roll.
        guard engine.cancelForModeChange(to: model.mode,
                                         digitRange: model.digitRange) else { return }
        stopTimer()
        resetAutoTimer()
        render()
    }

    func handleLeftClick(auto: Bool) {
        engine.tuning = model.tuning
        let events = engine.click(now: CACurrentMediaTime(), auto: auto,
                                  requestedMode: model.mode,
                                  digitRange: model.digitRange)
        // A click while rolling/decelerating produces no event and
        // no immediate render, exactly as before: the next 60 Hz
        // tick draws the new state.
        handleEngineEvents(events)
    }

    /// Timer / auto-roll side effects the engine asks for.
    /// Rendering itself stays with the caller (tick / click),
    /// except roll start, which drew immediately before.
    func handleEngineEvents(_ events: [RollEngineEvent]) {
        for event in events {
            switch event {
            case .rollStarted:
                // A roll in progress must not let the idle auto-roll timer
                // fire mid-roll (it would skip and push the next auto roll
                // a full interval out); settling restarts it.
                autoTimer?.invalidate()
                startTimer()
                render()
            case .rollUnavailable:
                resetAutoTimer()
            case .settled:
                resetAutoTimer() // every finished roll resets the auto-roll interval
                // Sample the short reaction pulse at 120 Hz (settled only,
                // under a second): at 60 fps a 0.12 s pulse has ~7 samples
                // and one late/coalesced tick visibly eats its start.
                // Roll start / mode change / stopTimer restore/stop as before.
                startTimer(interval: 1.0 / 120.0)
            case .becameIdle:
                stopTimer()
                if engine.activeMode != model.mode { modeChanged() }
                else if digitRangeFixPending { fixDigitRangeIfNeeded() }
            case .idleTimerStop:
                stopTimer()
            }
        }
    }
}
