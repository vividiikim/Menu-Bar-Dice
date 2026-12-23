import Foundation

// MARK: - Pure click / timing classification
//
// The Claude build's ClickJudge reported a rich result kind
// per click and owned the deceleration-entry time rule.
// ClickEngine here keeps its exact behavior; these pure
// helpers name the same rules so they can be tested without
// a running app, and RollEngine uses them for the
// entry-time and frame-dt rules (identical formulas).

enum ClickKind: Equatable {
    case fast     // interval <= tFast: count +1
    case stumble  // tFast < interval <= tBreak, chain active: penalty
    case broken   // interval > tBreak, or slow click with no chain
    case stage3   // stage 3: clicks only extend the wait
}

enum ClickClassification {
    static func kind(interval: Double, chainActive: Bool,
                     stage: Int, tuning: Tuning) -> ClickKind {
        if stage >= 3 { return .stage3 }
        // Same integer-nanosecond boundaries as ClickEngine,
        // so exactly 300/700 ms classify identically here.
        let intervalNs = Int64((interval * 1_000_000_000).rounded())
        if intervalNs <= Int64((tuning.tFast * 1_000_000_000).rounded()) { return .fast }
        if chainActive
            && intervalNs <= Int64((tuning.tBreak * 1_000_000_000).rounded()) { return .stumble }
        return .broken
    }

    /// Penalty for a stumble in the given stage (0 otherwise).
    static func penalty(kind: ClickKind, stage: Int, tuning: Tuning) -> Int {
        guard kind == .stumble else { return 0 }
        return stage == 1 ? tuning.penaltyStage1 : tuning.penaltyStage2
    }

    /// Normal deceleration entry: at least minRollTime after
    /// the roll started and decelWaitAfterClick after the
    /// last click, whichever is later.
    static func decelEntryTime(rollStart: Double, lastClick: Double,
                               tuning: Tuning) -> Double {
        max(rollStart + tuning.minRollTime,
            lastClick + tuning.decelWaitAfterClick)
    }

    static func shouldEnterDecel(now: Double, rollStart: Double,
                                 lastClick: Double, tuning: Tuning) -> Bool {
        if tuning.maxRollTime > 0 && now >= rollStart + tuning.maxRollTime {
            return true
        }
        return now >= decelEntryTime(rollStart: rollStart,
                                     lastClick: lastClick, tuning: tuning)
    }

    /// Penalty deceleration begins immediately unless the
    /// tuning asks it to wait out the minimum roll time.
    static func penaltyDecelBeginTime(now: Double, rollStart: Double,
                                      tuning: Tuning) -> Double {
        if tuning.penaltyDecelWaitsMinTime
            && now < rollStart + tuning.minRollTime {
            return rollStart + tuning.minRollTime
        }
        return now
    }

    /// Frame dt is capped so a long stall (sleep, clock jump)
    /// is never integrated as motion.
    static func clampedDt(rawDt: Double, tuning: Tuning) -> Double {
        min(rawDt, tuning.dtCap)
    }

    /// Exponential speed smoothing step, identical to the
    /// RollEngine tick: rise uses speedUpSmoothing,
    /// fall uses speedDownSmoothing, tau <= 0 snaps.
    static func smoothedSpeed(current: Double, target: Double,
                              dt: Double, tuning: Tuning) -> Double {
        let tau = target >= current
            ? tuning.speedUpSmoothing : tuning.speedDownSmoothing
        if tau <= 0 { return target }
        return current + (target - current) * (1 - exp(-dt / tau))
    }

    /// Display-lag rule: when the display cell lags the
    /// logical cell by more than displayCarryCap outside the
    /// final segment, it jumps forward to the logical cell.
    static func displayJumpTarget(displayCell: Int, logical: Double,
                                  tuning: Tuning,
                                  finalSegment: Bool) -> Int? {
        let logicalCell = Int(floor(logical))
        if logicalCell - displayCell > tuning.displayCarryCap && !finalSegment {
            return logicalCell
        }
        return nil
    }
}

extension DecelPlan {
    /// Correction step after the curve: exact 0, short +1
    /// (one more cell forward), over -1 (one cell back).
    var correctionStep: Int { -nearMiss.rawValue }
    /// Curve end relative to the final cell, in cells.
    var curveEndOffset: Int { nearMiss.rawValue }
}

extension RollResult {
    /// Outcome index in ModeSpec order (dice 0...5 for faces
    /// 1...6, Number 0...99, two-outcome modes 0/1).
    var outcomeIndex: Int {
        switch self {
        case .yesNo(let yes): return yes ? 0 : 1
        case .dice(let face): return face - 1
        case .digits(let value): return value
        case .ox(let isO): return isO ? 0 : 1
        case .upDown(let up): return up ? 0 : 1
        case .leftRight(let right): return right ? 1 : 0
        }
    }

    /// Predetermined draw with an injectable generator, so
    /// tests can seed it. Same uniform distributions as
    /// draw(mode:digitRange:); Number draws once.
    static func draw<G: RandomNumberGenerator>(
        mode: GameMode, digitRange: ClosedRange<Int> = 0...99,
        using rng: inout G) -> RollResult {
        switch mode {
        case .yesNo: return .yesNo(Bool.random(using: &rng))
        case .dice: return .dice(Int.random(in: 1...6, using: &rng))
        case .digits: return .digits(Int.random(in: digitRange, using: &rng))
        case .ox: return .ox(Bool.random(using: &rng))
        case .upDown: return .upDown(Bool.random(using: &rng))
        case .leftRight: return .leftRight(Bool.random(using: &rng))
        }
    }
}
