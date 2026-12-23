import Foundation

// MARK: - Stage inversion effect timing

/// Stage 2: inversion flashes `invertCount` times then stops.
/// Stage 3: inversion holds statically while clicking continues.
/// Returns nil when the (non-continuous) effect has finished.
enum StageInvertEffect {
    static func isInverted(elapsed: Double, continuous: Bool,
                           tuning: Tuning, reduceMotion: Bool) -> Bool? {
        guard elapsed >= 0 else { return nil }
        // Reduce Motion does NOT suppress the flash: it is the
        // explicit, user-requested game effect (same rule as
        // the shake), and the easter-egg Flash on/off sliders
        // must visibly change it. Suppressing it made stage 2
        // a single static inversion and the sliders dead.
        _ = reduceMotion
        // Stage 3 (continuous): hold the inverted state
        // statically while clicking continues instead of
        // flashing (dialed in 2026-12-21). It releases as
        // soon as clicking stops (click-hold cutoff in
        // RollEngine). Stage 2 still flashes invertCount times.
        if continuous { return true }
        let cycle = tuning.invertOnTime + tuning.invertOffTime
        guard cycle > 0 else { return nil }
        // Boundary snap: 0.070 + 0.050 is 0.12000000000000001
        // in Double, so an elapsed of exactly 0.12 (second
        // flash start) or 0.24 (effect end) would fall a hair
        // short of the boundary and read as the previous
        // phase. Snap within 1 ns of a boundary onto it.
        let eps = 1e-9
        if elapsed >= cycle * Double(tuning.invertCount) - eps { return nil }
        var phase = elapsed.truncatingRemainder(dividingBy: cycle)
        if phase >= cycle - eps { phase = 0 }
        if abs(phase - tuning.invertOnTime) < eps { phase = tuning.invertOnTime }
        return phase < tuning.invertOnTime
    }
}

/// Stage 2 -> 3 approach / stage 3 effects.
///
/// Shake levels (travel = total distance between opposite extremes,
/// the same measure quoted to the user: the old shake was 8.4pt):
/// - From 20% of the stage-2 span (count 27 with the default
///   13 + 66 thresholds; count 26 is 13/66 = 19.7%, still under)
///   the whole tile shakes left-right, 1.4pt total travel
///   +0.7 <-> -0.7, no vertical movement).
/// - Past 70% (count 60; count 59 is 46/66 = 69.7%, still under)
///   it switches to a fast cardinal shake, 1.8pt total travel,
///   alternating left-right and up-down:
///   (+0.9,0) -> (-0.9,0) -> (0,+0.9) -> (0,-0.9) -> ...
///   Opposite extremes on either axis are 1.8pt apart; there is
///   no diagonal offset.
/// Once a level is reached it is latched for the roll (a penalty
/// dropping the count back under the threshold does not switch it
/// off or downgrade it) and it stays on through stage 3 for as
/// long as clicking continues.
/// - At stage 3 the inversion holds statically (no flashing).
/// - Both effects share one short click hold: they vanish
///   together shortly after the last click, so the moment clicking
///   stops the inversion snaps back to normal and the shaking stops
///   with it. The hold adapts to the user's click pace (1.8x the
///   last click interval, base Flash release 0.10s, adaptive up to +0.15s), so the shake
///   never blinks off between clicks at any pace that can build
///   count (<=300 ms) or even in the penalty zone, yet still dies
///   shortly after the last click.
enum ShakeLevel: Int, Comparable {
    case none = 0
    case horizontal = 1 // >=20% of stage 2 -> 3, left-right 1.4pt
    case cardinal = 2   // >70% of stage 2 -> 3, left-right/up-down 1.8pt
    static func < (lhs: ShakeLevel, rhs: ShakeLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

enum StageEffect {
    /// Fallback hold for callers that pass no base; the app
    /// always passes tuning.flashReleaseHold (0.10 s baked).
    static let clickHoldTime: Double = 0.35
    static let horizontalStartProgress: Double = 0.2
    static let cardinalStartProgress: Double = 0.7
    /// Total left-right travel (pt) at the 20% level.
    static let horizontalTravel: Double = 1.4
    /// Total travel between opposite extremes (pt) past 70%,
    /// on either the left-right or the up-down axis.
    static let cardinalTravel: Double = 1.8
    static var horizontalAmplitude: Double { horizontalTravel / 2 } // 0.7
    /// Amplitude on the active axis so opposite extremes are
    /// exactly `cardinalTravel` apart: 2 * 0.9 = 1.8.
    static var cardinalAmplitude: Double { cardinalTravel / 2 }

    /// How long the effects stay on after the last click, adapted
    /// to the current click pace.
    static func clickHold(lastInterval: Double?,
                          baseHold: Double = clickHoldTime) -> Double {
        let base = min(0.8, max(0.1, baseHold))
        guard let lastInterval, lastInterval > 0 else { return base }
        return min(base + 0.15, max(base, lastInterval * 1.8))
    }

    /// Effects live only while rolling and clicks keep coming.
    static func effectsLive(rolling: Bool, secondsSinceClick: Double,
                            hold: Double = clickHoldTime) -> Bool {
        rolling && secondsSinceClick <= hold
    }

    static func inversionActive(stage: Int, rolling: Bool,
                                secondsSinceClick: Double,
                                hold: Double = clickHoldTime) -> Bool {
        stage >= 3 && effectsLive(rolling: rolling,
                                  secondsSinceClick: secondsSinceClick,
                                  hold: hold)
    }

    /// Shake level for the current stage/count, or .none when the
    /// click hold has expired / not rolling. Stage 3 keeps the
    /// cardinal level (it persists beyond stage 3 while clicking).
    static func shakeLevel(stage: Int, count: Int, tuning: Tuning,
                           rolling: Bool,
                           secondsSinceClick: Double,
                           hold: Double = clickHoldTime) -> ShakeLevel {
        guard effectsLive(rolling: rolling,
                          secondsSinceClick: secondsSinceClick,
                          hold: hold) else { return .none }
        if stage >= 3 { return .cardinal }
        guard stage == 2, tuning.clicksStage2to3 > 0 else { return .none }
        let progress = Double(count - tuning.stage2Threshold)
            / Double(tuning.clicksStage2to3)
        if progress > cardinalStartProgress { return .cardinal }
        if progress >= horizontalStartProgress { return .horizontal }
        return .none
    }

    static func vibrationActive(stage: Int, count: Int, tuning: Tuning,
                                rolling: Bool,
                                secondsSinceClick: Double,
                                hold: Double = clickHoldTime) -> Bool {
        shakeLevel(stage: stage, count: count, tuning: tuning,
                   rolling: rolling, secondsSinceClick: secondsSinceClick,
                   hold: hold) != .none
    }

    /// Fast square-wave shake: every rendered frame sits at full
    /// displacement (a sine spends much of each cycle near zero,
    /// which reads as nothing happening).
    /// - horizontal: (+0.7, 0) <-> (-0.7, 0), 30 steps/sec,
    ///   1.4pt total left-right travel.
    /// - cardinal: 30 steps/sec through (+0.9,0), (-0.9,0),
    ///   (0,+0.9), (0,-0.9), rapidly alternating left-right and
    ///   up-down; opposite extremes are 1.8pt apart and no step
    ///   is diagonal.
    static func shakeOffset(at time: Double,
                            level: ShakeLevel) -> (x: Double, y: Double) {
        let step = Int((time * 30).rounded(.down))
        switch level {
        case .none:
            return (x: 0, y: 0)
        case .horizontal:
            let sign: Double = step % 2 == 0 ? 1 : -1
            return (x: horizontalAmplitude * sign, y: 0)
        case .cardinal:
            let a = cardinalAmplitude
            switch ((step % 4) + 4) % 4 {
            case 0: return (x: a, y: 0)
            case 1: return (x: -a, y: 0)
            case 2: return (x: 0, y: a)
            default: return (x: 0, y: -a)
            }
        }
    }
}
