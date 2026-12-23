import Foundation

// MARK: - Tuning validation report + grouped views + clamps
//
// The Claude build reported validation problems as a list of
// strings (validate()) and grouped tuning values by topic.
// This app keeps its flat Tuning storage (saved JSON and every
// call site stay unchanged) and its sanitized() auto-repair;
// validate() below is the reporting counterpart: it names
// every contradiction sanitized() would repair, without
// changing any value. Grouped views are read-only mirrors.

extension Tuning {
    /// Every contradiction in the current values, as readable
    /// problem names. Empty means the values are consistent.
    /// This never mutates; sanitized() is the repair path.
    func validate() -> [String] {
        var problems: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { problems.append(name) }
        }
        check(tFast.isFinite && tBreak.isFinite && tFast > 0 && tFast < tBreak,
              "tFast must be positive and below tBreak")
        check(clicksStage1to2 >= 1, "clicksStage1to2 must be at least 1")
        check(clicksStage2to3 >= 1, "clicksStage2to3 must be at least 1")
        check(stage2Threshold < stage3Threshold,
              "stage 2 threshold must be below stage 3 threshold")
        check(penaltyStage1 >= 0, "penaltyStage1 must not be negative")
        check(penaltyStage2 >= 0, "penaltyStage2 must not be negative")
        check(baseSpeed.isFinite && baseSpeed > 0, "baseSpeed must be positive")
        check(stage2Multiplier.isFinite && stage3Multiplier.isFinite
              && stage2Multiplier >= 1 && stage3Multiplier >= stage2Multiplier,
              "stage multipliers must not decrease by stage")
        check(absoluteSpeedCap.isFinite && absoluteSpeedCap > 0,
              "absoluteSpeedCap must be positive")
        check(microAccelMaxRatio.isFinite && (0...1).contains(microAccelMaxRatio),
              "microAccelMaxRatio must be within 0...1")
        check(stageSpeedScale.isFinite && (0.5...1.5).contains(stageSpeedScale),
              "stageSpeedScale must be within 0.5...1.5")
        check(accelCurveExponent.isFinite && (0.5...3).contains(accelCurveExponent),
              "accelCurveExponent must be within 0.5...3")
        check(decelTimeMin.isFinite && decelTimeMax.isFinite
              && decelTimeMin > 0 && decelTimeMin <= decelTimeMax,
              "decel time range must be positive and ordered")
        check(decelStageFactors.count == 3
              && decelStageFactors.allSatisfy { $0.isFinite && $0 > 0 },
              "decelStageFactors must be 3 positive factors")
        check(pMin.isFinite && pNominal.isFinite && pMax.isFinite
              && pMin > 0 && pMin <= pNominal && pNominal <= pMax,
              "pMin <= pNominal <= pMax required")
        check(tRatioMin.isFinite && tRatioMax.isFinite
              && tRatioMin > 0 && tRatioMin <= tRatioMax,
              "time ratio range must be positive and ordered")
        check(nearMissExact >= 0 && nearMissShort >= 0 && nearMissOver >= 0
              && nearMissExact + nearMissShort + nearMissOver > 0,
              "near-miss weights must not all be zero")
        check(digitStopDelayMin.isFinite && digitStopDelayMax.isFinite
              && digitStopDelayMin >= 0
              && digitStopDelayMin <= digitStopDelayMax,
              "digit stop delay range must be ordered")
        check(reactionNone >= 0 && reactionLight >= 0 && reactionStrong >= 0
              && reactionNone + reactionLight + reactionStrong > 0,
              "reaction weights must not all be zero")
        check(reactionStageMultipliers.count == 3
              && reactionStageMultipliers.allSatisfy {
                  $0.count == 2 && $0.allSatisfy { $0.isFinite && $0 >= 0 }
              },
              "reactionStageMultipliers must be 3 rows of 2")
        check(invertCount >= 1, "invertCount must be at least 1")
        check(invertOnTime.isFinite && invertOnTime > 0,
              "invertOnTime must be positive")
        check(invertOffTime.isFinite && invertOffTime > 0,
              "invertOffTime must be positive")
        check(flashReleaseHold.isFinite && flashReleaseHold > 0,
              "flashReleaseHold must be positive")
        check(reactionDuration.isFinite && reactionDuration > 0,
              "reactionDuration must be positive")
        check(reactionPulseGap.isFinite && reactionPulseGap >= 0,
              "reactionPulseGap must not be negative")
        check(finalSymbolHold.isFinite && finalSymbolHold >= 0,
              "finalSymbolHold must not be negative")
        check(minRollTime.isFinite && minRollTime >= 0,
              "minRollTime must not be negative")
        check(decelWaitAfterClick.isFinite && decelWaitAfterClick >= 0,
              "decelWaitAfterClick must not be negative")
        check(maxRollTime.isFinite && maxRollTime >= 0
              && (maxRollTime == 0 || maxRollTime >= minRollTime),
              "maxRollTime must be 0 (unlimited) or at least minRollTime")
        check(vMin.isFinite && vMin > 0, "vMin must be positive")
        check(dtCap.isFinite && dtCap > 0, "dtCap must be positive")
        check(baseScale >= 1 && reactionScale >= baseScale,
              "reactionScale must be at least baseScale")
        return problems
    }

    var isValid: Bool { validate().isEmpty }

    /// Stage speed in cells/sec before micro-acceleration:
    /// baked stage entry speeds are 8 / 12.8 / 22.4
    /// (Stage speed scale 0.80), capped at absoluteSpeedCap.
    func cellsPerSecond(stage: AccelStage, modeMultiplier: Double = 1.0) -> Double {
        let multiplier: Double
        switch stage {
        case .one: multiplier = 1
        case .two: multiplier = stage2Multiplier * stageSpeedScale
        case .three: multiplier = stage3Multiplier * stageSpeedScale
        }
        return min(absoluteSpeedCap, baseSpeed * multiplier * modeMultiplier)
    }

    /// Deceleration duration range for a stage:
    /// 3.0...4.0 scaled by 1.0 / 1.3 / 1.6.
    func decelDurationRange(stage: AccelStage) -> ClosedRange<Double> {
        let factor = decelStageFactors.indices.contains(stage.index)
            ? decelStageFactors[stage.index] : 1
        let lo = min(decelTimeMin, decelTimeMax) * factor
        let hi = max(decelTimeMin, decelTimeMax) * factor
        return lo...hi
    }

    /// Reaction probabilities for a stage, normalized to sum 1.
    func reactionProbabilities(stage: AccelStage)
        -> (none: Double, light: Double, strong: Double) {
        ReactionPicker.probabilities(tuning: self, stage: stage.rawValue)
    }

    // Grouped read-only views (Claude-style topic grouping
    // without changing storage or saved JSON).
    var clickGroup: ClickTuningView {
        ClickTuningView(tFast: tFast, tBreak: tBreak,
                        stage2At: stage2Threshold, stage3At: stage3Threshold,
                        penaltyStage1: penaltyStage1, penaltyStage2: penaltyStage2)
    }
    var speedGroup: SpeedTuningView {
        SpeedTuningView(baseCellsPerSecond: baseSpeed,
                        stageMultiplier: [1, stage2Multiplier * stageSpeedScale,
                                          stage3Multiplier * stageSpeedScale],
                        maxCellsPerSecond: absoluteSpeedCap,
                        microAccelMaxRatio: microAccelMaxRatio,
                        stageSpeedScale: stageSpeedScale,
                        accelCurveExponent: accelCurveExponent)
    }
    var decelGroup: DecelTuningView {
        DecelTuningView(minRunSeconds: minRollTime,
                        waitAfterLastClickSeconds: decelWaitAfterClick,
                        durationMinSeconds: decelTimeMin,
                        durationMaxSeconds: decelTimeMax,
                        stageFactor: decelStageFactors)
    }
    var reactionGroup: ReactionTuningView {
        ReactionTuningView(baseNone: reactionNone, baseLight: reactionLight,
                           baseStrong: reactionStrong,
                           pulseSeconds: reactionDuration,
                           pulseGapSeconds: reactionPulseGap,
                           curveExponent: reactionCurveExponent,
                           settleWaitSeconds: finalSymbolHold)
    }
}

struct ClickTuningView: Equatable {
    var tFast: Double
    var tBreak: Double
    var stage2At: Int
    var stage3At: Int
    var penaltyStage1: Int
    var penaltyStage2: Int
    func penalty(in stage: AccelStage) -> Int {
        stage == .one ? penaltyStage1 : penaltyStage2
    }
}

struct SpeedTuningView: Equatable {
    var baseCellsPerSecond: Double
    var stageMultiplier: [Double]
    var maxCellsPerSecond: Double
    var microAccelMaxRatio: Double
    var stageSpeedScale: Double
    var accelCurveExponent: Double
}

struct DecelTuningView: Equatable {
    var minRunSeconds: Double
    var waitAfterLastClickSeconds: Double
    var durationMinSeconds: Double
    var durationMaxSeconds: Double
    var stageFactor: [Double]
}

struct ReactionTuningView: Equatable {
    var baseNone: Double
    var baseLight: Double
    var baseStrong: Double
    var pulseSeconds: Double
    var pulseGapSeconds: Double
    var curveExponent: Double
    var settleWaitSeconds: Double
}

/// Auto-roll bounds (Claude AutoRollTuning): 1...60 minutes,
/// default 10. Pure clamp so load, save, and Settings all
/// agree on the same rule.
enum AutoRollTuning {
    static let minMinutes: Double = 1
    static let maxMinutes: Double = 60
    static let defaultMinutes: Double = 10
    static func clamped(_ minutes: Double) -> Double {
        guard minutes.isFinite else { return defaultMinutes }
        return min(maxMinutes, max(minMinutes, minutes))
    }
}

/// Pure settings clamps shared by load and save paths.
enum SettingsClamp {
    static func autoRollMinutes(_ value: Double) -> Double {
        AutoRollTuning.clamped(value)
    }
    static func digitBound(_ value: Int) -> Int {
        min(99, max(0, value))
    }
    static func digitRange(min lo: Int, max hi: Int) -> ClosedRange<Int> {
        let a = digitBound(min(lo, hi))
        let b = digitBound(max(lo, hi))
        return a...b
    }
}
