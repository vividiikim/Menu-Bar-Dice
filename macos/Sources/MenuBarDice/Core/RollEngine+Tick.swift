import Foundation

// MARK: - RollEngine: tick / rolling advance

extension RollEngine {
    // MARK: Tick

    /// One timer tick. The App layer owns the Timer itself
    /// (60 Hz rolling, 120 Hz settled) and performs the
    /// returned events; all motion math happens here.
    mutating func tick(now: Double) -> RollTickOutcome {
        var outcome = RollTickOutcome()
        let rawDt = now - lastTick
        lastTick = now
        // Only rolling/decelerating ticks (60 Hz) count toward
        // measuredFPS; the settled reaction runs at 120 Hz and
        // would otherwise inflate the next roll's speed cap.
        if (state == .rolling || state == .decelerating),
           rawDt > 0, rawDt < 0.25 {
            measuredFPS = measuredFPS * 0.9 + (1.0 / rawDt) * 0.1
        }
        let dt = ClickClassification.clampedDt(rawDt: rawDt, tuning: tuning)
        guard dt > 0 else { return outcome }

        switch state {
        case .rolling:
            updateSpeed(dt: dt)
            advanceRolling(dt: dt, now: now)
            if ClickClassification.shouldEnterDecel(
                now: now, rollStart: rollStartTime,
                lastClick: lastClickTime, tuning: tuning) {
                enterDeceleration(at: now, penalty: false)
            }
        case .decelerating:
            if let begin = decelBeginAt {
                if now >= begin { beginDeceleration(at: now) }
                else { advanceRolling(dt: dt, now: now) }
            } else if advanceDecelerating(dt: dt, now: now) {
                outcome.events.append(.settled)
            }
        case .settled:
            if now - settledAt >= reactionDuration {
                // Reaction ends, but the settled result stays on screen:
                // idle renders idleSymbols, which enterSettled fixed to the
                // predetermined result. Never re-randomize here.
                state = .idle
                outcome.events.append(.becameIdle)
            }
        case .idle:
            outcome.events.append(.idleTimerStop)
        }
        outcome.shouldRender = true
        return outcome
    }

    private mutating func updateSpeed(dt: Double) {
        guard let engine = clickEngine else { return }
        let capScale = ClickEngine.capScale(tuning: tuning, measuredFPS: measuredFPS,
                                            modeMultiplier: tuning.modeMultiplier(mode))
        if capScale < 1, tuning.baseSpeed * capScale < tuning.vMin {
            #if DEBUG
            NSLog("MenuBarDice scaled stage-1 speed below v_min")
            #endif
        }
        let target = engine.targetSpeed(capScale: capScale) * tuning.modeMultiplier(mode)
        currentSpeed = ClickClassification.smoothedSpeed(
            current: currentSpeed, target: target, dt: dt, tuning: tuning)
    }

    private mutating func advanceRolling(dt: Double, now: Double) {
        for i in tracks.indices {
            let before = Int(floor(tracks[i].logical))
            tracks[i].logical += currentSpeed * dt
            let crossed = Int(floor(tracks[i].logical)) - before
            if crossed > 0 {
                if mode == .dice, diceTumbling {
                    // 3D tumble: each crossed cell rolls the
                    // die one step in a random direction, so
                    // consecutive faces are always adjacent.
                    for _ in 0..<crossed {
                        diceRoll?.rollRandom(intBelow: randomness.intBelow)
                    }
                    if let diceRoll { diceOrientation = diceRoll.orientation }
                }
            }
            advanceDisplay(i, now: now, finalSegment: false)
        }
    }
}
