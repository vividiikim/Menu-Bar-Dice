import Foundation

// MARK: - RollEngine: presentation / stage effects

extension RollEngine {
    // MARK: Presentation state for the renderer

    /// Symbols to draw right now. Settled and idle show the
    /// exact same fixed result image (idleSymbols, set from
    /// the predetermined result in enterSettled); the image
    /// never reverts to the initial symbol.
    var displaySymbols: [String] {
        switch state {
        case .idle, .settled:
            return idleSymbols
        case .rolling, .decelerating:
            if mode == .dice, diceTumbling {
                return ["D\(diceOrientation.top)"]
            }
            return tracks.enumerated().map { i, track in
                sequences[i][track.displayIndex]
            }
        }
    }

    /// First track's logical position; the renderer derives
    /// the arrow card-flip squash from its fractional part.
    var firstTrackLogical: Double { tracks.first?.logical ?? 0 }

    /// Reaction grow-shrink pulse amount at `now` (0 outside
    /// the settled reaction window).
    func reactionPulseValue(now wallNow: Double) -> Double {
        guard state == .settled else { return 0 }
        let elapsed = animationTime(wallNow: wallNow) - settledAt
        guard elapsed < reactionDuration else { return 0 }
        // sin^2 shape (ReactionPulse): zero slope at both
        // ends, so the pulse grows out of the settled tile
        // instead of jump-cutting to 57% size on frame one.
        return ReactionPulse.value(elapsed: elapsed, tuning: tuning)
    }

    /// Stage-effect frame for one render. Mutates the effect
    /// latch state exactly as the old render() did.
    ///
    /// Stage 2: the inversion effect flashes twice, then stops.
    /// Stage 3: that same inversion holds inverted while the
    /// user keeps clicking. The whole tile also shakes:
    /// left-right 1.4pt from count 27, then left-right/up-down
    /// 1.8pt from count 60. The level is latched: it persists
    /// into stage 3 and until clicking stops, even if a penalty
    /// drops the count back under the threshold. Both effects
    /// share one short click hold (Flash release 0.10 s base,
    /// adaptive up to +0.15 s by click pace): stop clicking and
    /// the inversion snaps back to normal and the shake stops
    /// at the same moment, well before deceleration formally
    /// begins. Deriving them from stage/count guarantees they
    /// show even if a stage-up event was missed.
    mutating func effectFrame(now wallNow: Double, reduceMotion: Bool) -> RollEffectFrame {
        let now = animationTime(wallNow: wallNow)
        var frame = RollEffectFrame()
        var inversionActive = false
        let stage = clickEngine?.stage ?? 1
        let secondsSinceClick = now - lastClickTime
        // Flash release slider: visual only. Inversion and
        // shake are one set: both turn off together this long
        // after clicks stop. Game logic (penalty, decel,
        // result) never reads this value.
        let effectHold = StageEffect.clickHold(lastInterval: lastClickInterval, baseHold: tuning.flashReleaseHold)
        let shakeHold = effectHold
        if StageEffect.inversionActive(stage: stage,
                                       rolling: state == .rolling,
                                       secondsSinceClick: secondsSinceClick,
                                       hold: effectHold) {
            if stageInvertStart == nil { stageInvertStart = now }
            stageInvertContinuous = true
            if let inverted = StageInvertEffect.isInverted(
                elapsed: now - (stageInvertStart ?? now), continuous: true,
                tuning: tuning, reduceMotion: reduceMotion) {
                frame.inverted = inverted
                inversionActive = true
            }
        } else if let start = stageInvertStart {
            // Non-continuous flashes are stage 2 only. At stage 3, once
            // the short click hold has passed (or deceleration has
            // begun) the effect must be off outright — never fall
            // through to the stage-2 flash, which could keep blinking
            // past the cutoff if stageInvertStart was (re)set late.
            // A stage-2 flash already in progress plays to the end
            // even if deceleration begins during it (spec §8-2);
            // only the stage-3 continuous effect cuts off.
            if stage < 3, state == .rolling || state == .decelerating,
               let inverted = StageInvertEffect.isInverted(
                   elapsed: now - start, continuous: false,
                   tuning: tuning, reduceMotion: reduceMotion) {
                frame.inverted = inverted
                inversionActive = true
            } else {
                stageInvertStart = nil
                stageInvertContinuous = false
            }
        }
        // Whole-tile shake: left-right 1.4pt from count 27,
        // left-right/up-down 1.8pt from count 60, latched at
        // the highest level reached, persists through stage 3, and ends at
        // the exact same click-stop cutoff as the stage-3
        // inversion. It is NOT suppressed by Reduce Motion: this
        // shake is the explicit, user-requested game effect, and
        // silently disabling it made it look broken. (Penalty
        // blink still honors it.)
        let currentLevel = StageEffect.shakeLevel(
            stage: stage, count: clickEngine?.count ?? 0,
            tuning: tuning, rolling: state == .rolling,
            secondsSinceClick: secondsSinceClick, hold: shakeHold)
        if currentLevel > latchedShakeLevel {
            latchedShakeLevel = currentLevel
        }
        if latchedShakeLevel != .none,
           StageEffect.effectsLive(rolling: state == .rolling,
                                   secondsSinceClick: secondsSinceClick,
                                   hold: shakeHold) {
            let offset = StageEffect.shakeOffset(at: now,
                                                 level: latchedShakeLevel)
            frame.shakeOffsetX = offset.x
            frame.shakeOffsetY = offset.y
        }
        if !inversionActive, let start = blinkStart, !reduceMotion {
            let elapsed = now - start
            let total = tuning.blinkCycleTime * Double(tuning.blinkCount)
            if elapsed < total {
                let phase = (elapsed / tuning.blinkCycleTime).truncatingRemainder(dividingBy: 1)
                frame.blinkAlpha = 1 - (1 - tuning.blinkMinAlpha) * sin(Double.pi * phase)
            } else { blinkStart = nil }
        }
        return frame
    }
}
