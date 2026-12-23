import Foundation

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
        // Integer-nanosecond comparison: 1.3 - 1.0 is
        // 0.30000000000000004 in Double, so a click exactly
        // 300 ms after the previous one would miss the fast
        // window (and could even take a penalty). Rounding
        // the interval and both thresholds to whole
        // nanoseconds makes the 300/700 ms boundaries exact.
        let dtNs = Int64(((now - lastClickTime) * 1_000_000_000).rounded())
        let tFastNs = Int64((tuning.tFast * 1_000_000_000).rounded())
        let tBreakNs = Int64((tuning.tBreak * 1_000_000_000).rounded())
        lastClickTime = now
        if stage == 3 { return event } // clicks only extend decel entry (handled by caller)

        if !chainActive {
            if dtNs <= tFastNs {
                count += 1
                chainActive = true
            } else {
                chainActive = false // this click is the new chain start point
            }
        } else if dtNs <= tFastNs {
            count += 1
        } else if dtNs <= tBreakNs {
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
    /// The easter-egg Stage speed scale multiplies both stage
    /// entry speeds (baked 0.80 = 12.8 / 22.4 cells/sec);
    /// the Accel curve exponent shapes click progress
    /// (baked 0.90). Stage click thresholds and shake
    /// counts are untouched, so the sliders cannot collide
    /// with stage timing.
    func targetSpeed(capScale: Double) -> Double {
        let s1 = tuning.baseSpeed * capScale
        let s2 = s1 * tuning.stage2Multiplier * tuning.stageSpeedScale
        let s3 = s1 * tuning.stage3Multiplier * tuning.stageSpeedScale
        let curvedProgress = pow(appliedProgress, tuning.accelCurveExponent)
        switch stage {
        case 1: return s1 + (s2 - s1) * tuning.microAccelMaxRatio * curvedProgress
        case 2: return s2 + (s3 - s2) * tuning.microAccelMaxRatio * curvedProgress
        default: return s3
        }
    }

    /// Hard speed ceiling (cells/sec): the absolute cap and
    /// 80% of the measured frame rate, whichever is lower.
    /// Applied directly to the actual speed every frame, not
    /// only to the target, so a low-FPS environment can never
    /// run faster than the display can show.
    static func speedCap(tuning: Tuning, measuredFPS: Double) -> Double {
        guard measuredFPS.isFinite, measuredFPS > 0 else {
            return tuning.absoluteSpeedCap
        }
        return min(tuning.absoluteSpeedCap, measuredFPS * 0.8)
    }

    /// Scale keeping stage ratios when the absolute cap bites (spec §5).
    static func capScale(tuning: Tuning, measuredFPS: Double, modeMultiplier: Double) -> Double {
        guard measuredFPS.isFinite, measuredFPS > 0 else { return 1 }
        let cap = speedCap(tuning: tuning, measuredFPS: measuredFPS)
        let stage3Final = tuning.baseSpeed * tuning.stage3Multiplier
            * tuning.stageSpeedScale * modeMultiplier
        guard stage3Final > 0 else { return 1 }
        return min(1, cap / stage3Final)
    }
}
