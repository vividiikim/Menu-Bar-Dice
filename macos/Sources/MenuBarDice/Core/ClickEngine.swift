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

    /// Scale keeping stage ratios when the absolute cap bites (spec §5).
    static func capScale(tuning: Tuning, measuredFPS: Double, modeMultiplier: Double) -> Double {
        guard measuredFPS.isFinite, measuredFPS > 0 else { return 1 }
        let cap = min(tuning.absoluteSpeedCap, measuredFPS * 0.8)
        let stage3Final = tuning.baseSpeed * tuning.stage3Multiplier
            * tuning.stageSpeedScale * modeMultiplier
        guard stage3Final > 0 else { return 1 }
        return min(1, cap / stage3Final)
    }
}
