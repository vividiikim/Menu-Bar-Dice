import Foundation

// MARK: - Predetermined result (uniform, no modulo bias — spec §1)

enum RollResult: Equatable {
    case yesNo(Bool)          // true = Y
    case dice(Int)            // 1...6
    case digits(Int)          // 0...99, drawn once then split
    case ox(Bool)             // true = O, false = X
    case upDown(Bool)
    case leftRight(Bool)      // true = right

    static func draw(mode: GameMode, digitRange: ClosedRange<Int> = 0...99) -> RollResult {
        switch mode {
        case .yesNo: return .yesNo(Bool.random())
        case .dice: return .dice(Int.random(in: 1...6))
        case .digits: return .digits(Int.random(in: digitRange))
        case .ox: return .ox(Bool.random())
        case .upDown: return .upDown(Bool.random())
        case .leftRight: return .leftRight(Bool.random())
        }
    }
}

// MARK: - Click chain / count / stage (spec §4)

struct ClickEvent: Equatable {
    var penaltyApplied = false
    var stageUp: Int? = nil
    var penaltyDecel = false
}

struct ClickEngine {
    var tuning: Tuning
    private(set) var count: Int
    private(set) var stage: Int // 1...3, never decreases
    private(set) var chainActive: Bool
    private(set) var lastClickTime: Double
    private(set) var peakProgress: Double
    private var stageUpFired: Set<Int>

    init(tuning: Tuning, startTime: Double) {
        self.tuning = tuning
        count = tuning.rollStartBufferCount
        stage = 1
        chainActive = false
        lastClickTime = startTime
        peakProgress = 0
        stageUpFired = []
    }

    /// Test/seeding initializer.
    init(tuning: Tuning, count: Int, stage: Int, startTime: Double) {
        self.tuning = tuning
        self.count = count
        self.stage = stage
        chainActive = false
        lastClickTime = startTime
        peakProgress = 0
        stageUpFired = stage >= 2 ? [2] : []
        if stage >= 3 { stageUpFired.insert(3) }
    }

    var stageStartThreshold: Int {
        switch stage {
        case 1: return 0
        case 2: return tuning.stage2Threshold
        default: return tuning.stage3Threshold
        }
    }
    var stageSpan: Int { stage == 1 ? tuning.clicksStage1to2 : tuning.clicksStage2to3 }
    var progress: Double {
        guard stage < 3, stageSpan > 0 else { return 0 }
        return min(1, max(0, Double(count - stageStartThreshold) / Double(stageSpan)))
    }
    var appliedProgress: Double { tuning.penaltyDropsSpeed ? progress : peakProgress }

    mutating func click(at now: Double) -> ClickEvent {
        var event = ClickEvent()
        let dt = now - lastClickTime
        lastClickTime = now
        if stage == 3 { return event } // clicks only extend decel entry (handled by caller)

        if !chainActive {
            if dt <= tuning.tFast {
                count += 1
                chainActive = true
            } else {
                chainActive = false // this click is the new chain start point
            }
        } else if dt <= tuning.tFast {
            count += 1
        } else if dt <= tuning.tBreak {
            count -= (stage == 1 ? tuning.penaltyStage1 : tuning.penaltyStage2)
            event.penaltyApplied = true
            if count <= tuning.decelFloorCount {
                event.penaltyDecel = true
                return event
            }
        } else {
            chainActive = false
        }

        peakProgress = max(peakProgress, progress)
        // Stage only rises; event fires once per stage per roll.
        if stage == 1, count >= tuning.stage2Threshold {
            stage = 2; peakProgress = 0
            if !stageUpFired.contains(2) { stageUpFired.insert(2); event.stageUp = 2 }
        }
        if stage == 2, count >= tuning.stage3Threshold {
            stage = 3; peakProgress = 0
            if !stageUpFired.contains(3) { stageUpFired.insert(3); event.stageUp = 3 }
        }
        return event
    }

    /// Target speed before mode multiplier and absolute cap (spec §5).
    func targetSpeed(capScale: Double) -> Double {
        let s1 = tuning.baseSpeed * capScale
        let s2 = s1 * tuning.stage2Multiplier
        let s3 = s1 * tuning.stage3Multiplier
        switch stage {
        case 1: return s1 + (s2 - s1) * tuning.microAccelMaxRatio * appliedProgress
        case 2: return s2 + (s3 - s2) * tuning.microAccelMaxRatio * appliedProgress
        default: return s3
        }
    }

    /// Scale keeping stage ratios when the absolute cap bites (spec §5).
    static func capScale(tuning: Tuning, measuredFPS: Double, modeMultiplier: Double) -> Double {
        guard measuredFPS.isFinite, measuredFPS > 0 else { return 1 }
        let cap = min(tuning.absoluteSpeedCap, measuredFPS * 0.8)
        let stage3Final = tuning.baseSpeed * tuning.stage3Multiplier * modeMultiplier
        guard stage3Final > 0 else { return 1 }
        return min(1, cap / stage3Final)
    }
}

// MARK: - Deceleration planner (spec §7)

enum NearMiss: Int { case exact = 0, short = -1, over = 1 }

struct DecelPlan: Equatable {
    var distance: Double      // d_k, lands exactly on target after near-miss step
    var curveDistance: Double // d_k + delta
    var duration: Double      // T or T'
    var exponent: Double      // p
    var nearMiss: NearMiss
    var withinTimeRatio: Bool
    var candidateExists: Bool
}

enum DecelPlanner {
    static func pickNearMiss(tuning: Tuning) -> NearMiss {
        // Debug sliders can zero all three weights; random(in: 0..<0)
        // would crash, so fall back to an exact landing.
        let exact = max(0, tuning.nearMissExact)
        let short = max(0, tuning.nearMissShort)
        let over = max(0, tuning.nearMissOver)
        let total = exact + short + over
        guard total > 0 else { return .exact }
        let x = Double.random(in: 0..<total)
        if x < exact { return .exact }
        if x < exact + short { return .short }
        return .over
    }

    /// r = cells from current position to target cell (0..<N, fractional position aware:
    /// caller passes distance to the next target boundary).
    static func plan(tuning: Tuning, v0: Double, targetTime: Double, cells n: Int,
                     distanceToTarget r: Double, nearMiss: NearMiss) -> DecelPlan {
        let delta = Double(nearMiss.rawValue)
        let cells = max(1, n)
        let targetTime = targetTime.isFinite && targetTime > 0 ? targetTime : 3.5
        let dMin = max(Double(cells) * tuning.decelMinDistanceFactor, 1)
        if v0 < tuning.vMin {
            var d = r
            while d < dMin { d += Double(cells) }
            return DecelPlan(distance: d, curveDistance: d + delta,
                             duration: max(0.1, (d + delta) * tuning.lastCellDelay),
                             exponent: 0, nearMiss: nearMiss,
                             withinTimeRatio: true, candidateExists: true)
        }
        struct Candidate { var d: Double; var p: Double }
        var candidates: [Candidate] = []
        var k = 0
        while k < 10000 {
            let d = r + Double(k * cells)
            if d >= dMin {
                let curve = d + delta
                if curve > 0 {
                    candidates.append(Candidate(d: d, p: v0 * targetTime / curve - 1))
                }
            }
            if d > v0 * targetTime * 4 + Double(cells) * 4 { break }
            k += 1
        }
        let inRange = candidates.filter { $0.p >= tuning.pMin && $0.p <= tuning.pMax }
        if let best = inRange.min(by: { abs($0.p - tuning.pNominal) < abs($1.p - tuning.pNominal) }) {
            return DecelPlan(distance: best.d, curveDistance: best.d + delta,
                             duration: targetTime, exponent: best.p, nearMiss: nearMiss,
                             withinTimeRatio: true, candidateExists: true)
        }
        // No in-range candidate: nearest p, clamp, recompute T'. Target accuracy wins.
        let nearest = candidates.min { a, b in
            func dist(_ p: Double) -> Double { p < tuning.pMin ? tuning.pMin - p : p - tuning.pMax }
            return dist(a.p) < dist(b.p)
        } ?? Candidate(d: {
                // Fallback must stay congruent to the target:
                // smallest r + k*cells that reaches dMin.
                var d = r
                while d < dMin { d += Double(cells) }
                return d
            }(), p: tuning.pNominal)
        let p = min(tuning.pMax, max(tuning.pMin, nearest.p))
        let curve = nearest.d + delta
        let t2 = curve * (p + 1) / v0
        let ratio = targetTime > 0 ? t2 / targetTime : 1
        return DecelPlan(distance: nearest.d, curveDistance: curve, duration: t2,
                         exponent: p, nearMiss: nearMiss,
                         withinTimeRatio: ratio >= tuning.tRatioMin && ratio <= tuning.tRatioMax,
                         candidateExists: false)
    }

    /// Exact logical position where the track must land. By construction
    /// planStart + distance is a whole cell (the target), but floating
    /// point can leave it a hair below that integer (e.g. 45.99999999999999),
    /// which would floor() to the previous symbol and stall settling.
    /// Snap to the integer; the curve end is exactly one near-miss
    /// step away from it.
    static func finalLogical(planStartLogical: Double, plan: DecelPlan) -> Double {
        (planStartLogical + plan.distance).rounded()
    }
    static func curveEndLogical(planStartLogical: Double, plan: DecelPlan) -> Double {
        finalLogical(planStartLogical: planStartLogical, plan: plan)
            + Double(plan.nearMiss.rawValue)
    }

    /// Fraction of curve distance covered at time t (integral of v0(1-t/T)^p).
    static func curveFraction(t: Double, duration: Double, exponent p: Double) -> Double {
        guard duration > 0 else { return 1 }
        let x = min(1, max(0, t / duration))
        if p == 0 { return x }
        return 1 - pow(1 - x, p + 1)
    }
}

// MARK: - Dice orientation (spec §2)

struct DiceOrientation: Equatable {
    var top: Int
    var front: Int
    var bottom: Int { 7 - top }
    var back: Int { 7 - front }
    var right: Int { DiceOrientation.rightFace(top: top, front: front) }
    var left: Int { 7 - right }

    static func rightFace(top: Int, front: Int) -> Int {
        // Cross product on cube axes: assign each face a unit vector for a canonical die
        // (1 top, 2 front, 3 right; opposites sum to 7), then rotate.
        func vec(_ face: Int) -> (Int, Int, Int) {
            switch face {
            case 1: return (0, 1, 0); case 6: return (0, -1, 0)
            case 2: return (0, 0, 1); case 5: return (0, 0, -1)
            case 3: return (1, 0, 0); default: return (-1, 0, 0) // 4
            }
        }
        func face(_ v: (Int, Int, Int)) -> Int {
            for f in 1...6 where vec(f) == v { return f }
            return 1
        }
        let t = vec(top), f = vec(front)
        // right = front × top (right-handed: x = z × y ... verified on canonical die:
        // front (0,0,1) × top (0,1,0) = (-1,0,0) is left, so right = top × front)
        let r = (t.1 * f.2 - t.2 * f.1, t.2 * f.0 - t.0 * f.2, t.0 * f.1 - t.1 * f.0)
        return face(r)
    }

    mutating func rollUp() { let t = top; top = front; front = 7 - t }       // toward viewer-top
    mutating func rollDown() { let t = top; top = 7 - front; front = t }
    mutating func rollRight() { top = left }
    mutating func rollLeft() { top = right }

    /// Faces cycled by vertical rolling, in rollUp order starting at top.
    var verticalCycle: [Int] { [top, front, bottom, back] }

    /// Ensure target is in the vertical cycle; rotate once sideways if needed (spec §2).
    mutating func prepareVertical(target: Int) {
        if !verticalCycle.contains(target) { rollRight() }
    }

    static var allOrientations: [DiceOrientation] {
        var out: [DiceOrientation] = []
        for top in 1...6 {
            for front in 1...6 where front != top && front != 7 - top {
                out.append(DiceOrientation(top: top, front: front))
            }
        }
        return out
    }
}

// MARK: - Reaction (spec §8-1)

enum Reaction: Equatable {
    case none, light, strong
    /// Grow-shrink pulse count: none = 1, light = 2, strong = 3.
    /// This is the only reaction motion (no shaking, no other effects).
    var pulseCount: Int {
        switch self {
        case .none: return 1
        case .light: return 2
        case .strong: return 3
        }
    }
}

/// Grow-shrink pulse shape. pow(sin, exponent), exponent 2.0
/// (sin^2, raised cosine) by default, not a sharpened
/// pow(sin, 0.65): the old curve has infinite slope at both ends, so
/// at 60 fps the very first frame after settling already jumped to
/// 57% of full size and the last frame dropped from 20% to 0 — the
/// start of the reaction looked eaten/stuttery. sin^2 has zero
/// slope at both ends: first frame 18%, smooth in and out, same
/// 0.12 s duration and same peak.
enum ReactionPulse {
    static func totalDuration(reaction: Reaction, tuning: Tuning) -> Double {
        Double(reaction.pulseCount) * tuning.reactionDuration
            + Double(max(0, reaction.pulseCount - 1)) * tuning.reactionPulseGap
    }

    static func value(elapsed: Double, tuning: Tuning) -> Double {
        guard elapsed >= 0, tuning.reactionDuration > 0 else { return 0 }
        let cycle = tuning.reactionDuration + tuning.reactionPulseGap
        guard cycle > 0 else { return 0 }
        let local = elapsed.truncatingRemainder(dividingBy: cycle)
        guard local < tuning.reactionDuration else { return 0 } // rest gap
        let s = sin(Double.pi * local / tuning.reactionDuration)
        // Exponent is temporarily adjustable from Settings:
        // 2.0 = current sin^2; lower = sharper, higher = softer.
        return pow(max(0, s), max(0.1, tuning.reactionCurveExponent))
    }
}

enum ReactionPicker {
    static func probabilities(tuning: Tuning, stage: Int) -> (none: Double, light: Double, strong: Double) {
        let rows = tuning.reactionStageMultipliers
        let m = rows.indices.contains(min(2, max(0, stage - 1)))
            ? rows[min(2, max(0, stage - 1))] : [1, 1]
        func weight(_ value: Double) -> Double {
            value.isFinite ? max(0, value) : 0
        }
        let none = weight(tuning.reactionNone)
        let light = weight(tuning.reactionLight) * weight(m.first ?? 1)
        let strong = weight(tuning.reactionStrong) * weight(m.count > 1 ? m[1] : 1)
        let total = none + light + strong
        guard total > 0 else { return (1, 0, 0) }
        return (none / total, light / total, strong / total)
    }
    static func pick(tuning: Tuning, stage: Int) -> Reaction {
        let p = probabilities(tuning: tuning, stage: stage)
        let x = Double.random(in: 0..<1)
        if x < p.none { return .none }
        if x < p.none + p.light { return .light }
        return .strong
    }
}

// MARK: - Stage inversion effect timing

/// Stage 2: inversion flashes `invertCount` times then stops.
/// Stage 3: inversion repeats continuously while rolling.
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
        // AppMain). Stage 2 still flashes invertCount times.
        if continuous { return true }
        let cycle = tuning.invertOnTime + tuning.invertOffTime
        guard cycle > 0 else { return nil }
        if elapsed >= cycle * Double(tuning.invertCount) { return nil }
        let phase = elapsed.truncatingRemainder(dividingBy: cycle)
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
/// - At stage 3 the stage-2 inversion repeats inverted <-> normal.
/// - Both effects share one short click hold: they vanish
///   together shortly after the last click, so the moment clicking
///   stops the inversion snaps back to normal and the shaking stops
///   with it. The hold adapts to the user's click pace (1.8x the
///   last click interval, clamped to 0.35...0.50 s), so the shake
///   never blinks off between clicks at any pace that can build
///   count (<=300 ms) or even in the penalty zone, yet still dies
///   within half a second of the last click.
enum ShakeLevel: Int, Comparable {
    case none = 0
    case horizontal = 1 // >=20% of stage 2 -> 3, left-right 1.4pt
    case cardinal = 2   // >70% of stage 2 -> 3, left-right/up-down 1.8pt
    static func < (lhs: ShakeLevel, rhs: ShakeLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

enum StageEffect {
    static let clickHoldTime: Double = 0.35 // minimum hold
    static let maxClickHoldTime: Double = 0.50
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
