import Foundation

// MARK: - RollEngine: deceleration / landing / settled

extension RollEngine {
    mutating func enterDeceleration(at now: Double, penalty: Bool) {
        state = .decelerating
        decelEntrySpeed = currentSpeed
        let beginAt = ClickClassification.penaltyDecelBeginTime(
            now: now, rollStart: rollStartTime, tuning: tuning)
        if penalty, beginAt > now {
            decelBeginAt = beginAt
        } else {
            beginDeceleration(at: now)
        }
    }

    mutating func beginDeceleration(at now: Double) {
        decelBeginAt = nil
        if mode == .dice, case .dice(let face)? = result {
            // 3D settling: reverse-plan from the orientation
            // on screen right now. Sequence[0] is the face
            // already displayed (no jump at deceleration
            // entry, even when the target is a side face —
            // the sideways roll is the first settling step),
            // and sequence[targetIndex] is the predetermined
            // result exactly.
            var roll = diceRoll ?? DiceRoll(initial: diceOrientation,
                                            targetFace: face,
                                            directionA: randomness.bool(),
                                            leftFirst: randomness.bool())
            let plan = roll.resolve()
            diceRoll = roll
            sequences = [plan.faces.map { "D\($0)" }]
            tracks[0].cells = plan.faces.count
            tracks[0].targetIndex = plan.targetIndex
            tracks[0].logical = 0
            tracks[0].displayCell = 0
            diceOrientation = plan.finalOrientation
            diceTumbling = false
        }
        let stage = clickEngine?.stage ?? 1
        let factor = tuning.decelStageFactors[min(2, stage - 1)]
        let delayedTrack = mode == .digits ? randomness.intBelow(tracks.count) : -1
        for i in tracks.indices {
            // Sorted bounds via ReelSetupBuilder: Debug tuning
            // could invert min/max, and random(in:) with a
            // reversed range crashes.
            let delay = i == delayedTrack
                ? randomness.doubleInRange(ReelSetupBuilder.digitDelayBounds(tuning: tuning)) : 0
            tracks[i].delayUntil = now + delay
            if tracks[i].delayUntil <= now {
                planTrack(i, at: now, stageFactor: factor)
            }
        }
        if mode == .dice, let roll = diceRoll, let plan = tracks.first?.plan {
            // Follow the orientation through the laps the
            // plan actually travels, not only to targetIndex:
            // a full lap of the side-face sequence changes the
            // front face, and the next roll must start from
            // the orientation that was really on screen.
            diceOrientation = roll.orientation(
                afterSteps: Int(plan.distance.rounded()))
        }
    }

    private mutating func planTrack(_ i: Int, at now: Double, stageFactor: Double) {
        let track = tracks[i]
        let frac = track.logical - floor(track.logical)
        let currentIndex = ((Int(floor(track.logical)) % track.cells) + track.cells) % track.cells
        let delta = (track.targetIndex - currentIndex + track.cells) % track.cells
        var r = Double(delta) - frac
        if r < 0 { r += Double(track.cells) }
        let decelLo = min(tuning.decelTimeMin, tuning.decelTimeMax)
        let decelHi = max(tuning.decelTimeMin, tuning.decelTimeMax)
        let targetTime = randomness.doubleInRange(decelLo...decelHi) * stageFactor
        let plan = DecelPlanner.plan(tuning: tuning, v0: decelEntrySpeed, targetTime: targetTime,
                                     cells: track.cells, distanceToTarget: r,
                                     nearMiss: DecelPlanner.pickNearMiss(
                                        tuning: tuning, randomBelow: randomness.doubleBelow))
        tracks[i].plan = plan
        tracks[i].planStartLogical = track.logical
        tracks[i].planStartTime = now
        if !plan.withinTimeRatio {
            #if DEBUG
            NSLog("MenuBarDice decel time ratio out of range: plan=%@", String(describing: plan))
            #endif
        }
    }


    /// Returns true on the tick the last track finishes and
    /// the roll settles.
    mutating func advanceDecelerating(dt: Double, now: Double) -> Bool {
        let stage = clickEngine?.stage ?? 1
        let factor = tuning.decelStageFactors[min(2, stage - 1)]
        for i in tracks.indices where !tracks[i].done {
            if tracks[i].plan == nil {
                if now >= tracks[i].delayUntil {
                    planTrack(i, at: now, stageFactor: factor)
                } else {
                    tracks[i].logical += decelEntrySpeed * dt
                    advanceDisplay(i, now: now, finalSegment: false)
                    continue
                }
            }
            guard let plan = tracks[i].plan else { continue }
            let elapsed = now - tracks[i].planStartTime
            var stepDone = false
            if elapsed < plan.duration {
                let fraction = DecelPlanner.curveFraction(t: elapsed, duration: plan.duration, exponent: plan.exponent)
                tracks[i].logical = tracks[i].planStartLogical + plan.curveDistance * fraction
            } else {
                // Near-miss final step: short = one more click forward, over = step back.
                if tracks[i].curveDoneAt == nil { tracks[i].curveDoneAt = now }
                // Snap to the exact target cell: planStart + distance is a
                // whole cell by construction, but floating point can leave
                // it just below the integer, flooring to the wrong symbol.
                let curveEnd = DecelPlanner.curveEndLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan)
                let final = DecelPlanner.finalLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan)
                // Exact landing has no near-miss step to play, and
                // short/over keep the 0.35 s suspense step. But the
                // final symbol must not pop in and pulse in the
                // same instant: with no hold at all the last change
                // looked sudden and the reaction looked eaten,
                // while the old 0.35 s hold froze dead. So the
                // track only finishes after the final symbol has
                // been on screen for tuning.finalSymbolHold
                // (0.5 s, checked below after advanceDisplay).
                let stepT = plan.nearMiss == .exact
                    ? 1
                    : min(1, (now - (tracks[i].curveDoneAt ?? now)) / max(0.01, tuning.lastCellDelay))
                tracks[i].logical = curveEnd + (final - curveEnd) * stepT
                if stepT >= 1 {
                    tracks[i].logical = final
                    stepDone = true
                }
            }
            let remaining = (tracks[i].planStartLogical + plan.distance) - tracks[i].logical
            advanceDisplay(i, now: now, finalSegment: remaining <= Double(tracks[i].cells))
            if tracks[i].curveDoneAt != nil {
                // Final-step phase (exact, or near-miss step): start
                // the registration beat the first tick the final
                // symbol is actually displayed, finish when it has
                // been shown for finalSymbolHold and the step is
                // complete. Over shows the final symbol early in
                // its step, so its beat is already served by the
                // time the step ends; exact/short show it at the
                // end and get the full 0.5 s.
                let finalCell = Int(DecelPlanner.finalLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan))
                if tracks[i].displayCell == finalCell {
                    if tracks[i].finalShownAt == nil { tracks[i].finalShownAt = now }
                    if stepDone,
                       now - (tracks[i].finalShownAt ?? now) >= tuning.finalSymbolHold {
                        tracks[i].done = true
                    }
                } else if stepDone,
                          now - (tracks[i].curveDoneAt ?? now) > tuning.settledMaxWait {
                    // Display never caught up (should not happen at
                    // tail speed): snap to the final symbol and
                    // serve half the beat instead of stalling.
                    tracks[i].displayCell = finalCell
                    while lastDisplayAdvance.count <= i { lastDisplayAdvance.append(0) }
                    lastDisplayAdvance[i] = now
                    if tracks[i].finalShownAt == nil {
                        tracks[i].finalShownAt = now - tuning.finalSymbolHold / 2
                    }
                }
            }
        }
        if tracks.allSatisfy({ $0.done }) {
            enterSettled(at: now)
            return true
        }
        return false
    }

    mutating func advanceDisplay(_ i: Int, now: Double, finalSegment: Bool) {
        while lastDisplayAdvance.count <= i { lastDisplayAdvance.append(0) }
        let desired = Int(floor(tracks[i].logical))
        guard desired != tracks[i].displayCell else { return }
        if desired < tracks[i].displayCell {
            // Only near-miss overshoot return may move display backward.
            if state == .decelerating {
                tracks[i].displayCell = desired
                lastDisplayAdvance[i] = now
            }
            return
        }
        let gap = desired - tracks[i].displayCell
        if gap > tuning.displayCarryCap && !finalSegment {
            tracks[i].displayCell = desired
            // Record the jump: without it the next final-
            // segment advance could replace this cell sooner
            // than minCellDisplayTime after it appeared.
            lastDisplayAdvance[i] = now
            return
        }
        if finalSegment, now - lastDisplayAdvance[i] < tuning.minCellDisplayTime { return }
        tracks[i].displayCell += 1
        lastDisplayAdvance[i] = now
    }

    private mutating func enterSettled(at now: Double) {
        state = .settled
        settledAt = now
        // Inversion/blink end here so the settled result is clean.
        stageInvertStart = nil; stageInvertContinuous = false; blinkStart = nil
        // Reaction is always on (no Settings toggle).
        reaction = ReactionPicker.pick(tuning: tuning, stage: clickEngine?.stage ?? 1,
                                       randomUnit: randomness.doubleBelow(1))
        // Fix the idle display to the predetermined result itself (not the
        // track display cells), so the settled image can never flip back to
        // the pre-roll / initial symbol when the reaction ends.
        switch result {
        case .yesNo(let yes): idleSymbols = [yes ? "Y" : "N"]
        case .dice(let face): idleSymbols = ["D\(face)"]
        case .digits(let value): idleSymbols = [String(value / 10), String(value % 10)]
        case .ox(let isO): idleSymbols = [isO ? "O" : "X"]
        case .upDown(let up): idleSymbols = [up ? "UP" : "DOWN"]
        case .leftRight(let right): idleSymbols = [right ? "RIGHT" : "LEFT"]
        case nil: break
        }
    }
}
