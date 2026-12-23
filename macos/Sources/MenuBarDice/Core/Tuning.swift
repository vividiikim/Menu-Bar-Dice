import Foundation

/// All numeric constants live here (spec §0/§11). Nothing else hard-codes tuning values.
struct Tuning: Codable, Equatable {
    /// Saved-data schema version, so migrations run once by
    /// version instead of guessing from values every launch.
    /// JSON saved before this field existed decodes as 0
    /// (see the custom decoder below); AppModel migrates
    /// version 0 once and stamps it current. New/reset
    /// Tuning values are already current.
    static let currentSchemaVersion = 1
    var schemaVersion: Int = Tuning.currentSchemaVersion
    // Click judgement
    var tFast: Double = 0.300
    var tBreak: Double = 0.700
    var clicksStage1to2: Int = 13
    var clicksStage2to3: Int = 66
    var penaltyStage1: Int = 2
    var penaltyStage2: Int = 10
    var decelFloorCount: Int = 0
    var rollStartBufferCount: Int = 0
    var penaltyDecelWaitsMinTime: Bool = false
    var decelWaitAfterClick: Double = 1.0
    var minRollTime: Double = 2.0
    var maxRollTime: Double = 0 // 0 = unlimited
    // Speed (cells/sec). Stage 1 starts at 8; stage ratios
    // 1 : 2 : 3.5 with the baked Stage speed scale 0.80
    // below give stage entry speeds of 8 / 12.8 / 22.4.
    var baseSpeed: Double = 8
    var stage2Multiplier: Double = 2.0
    var stage3Multiplier: Double = 3.5
    var microAccelMaxRatio: Double = 0.35
    /// Easter-egg "Stage speed" slider: one scale applied to
    /// BOTH stage entry multipliers (stage 2 = 2.0x, stage 3
    /// = 3.5x before the baked 0.80 scale, i.e. entry speeds
    /// 12.8 / 22.4 cells/sec), so the stage-entry jump can
    /// be softened or sharpened without touching the stage
    /// click thresholds (13 / 79) or shake counts (27 / 60).
    /// Own defaults key in AppModel, excluded from CodingKeys
    /// like the other easter-egg values.
    var stageSpeedScale: Double = 0.80
    /// Easter-egg "Accel curve" slider: exponent applied to
    /// click progress in the micro-acceleration term,
    /// pow(progress, exponent). Baked 0.90 rises slightly
    /// faster early than linear; above 1 rises slowly early
    /// and faster late in the stage. Own
    /// defaults key, excluded from CodingKeys.
    var accelCurveExponent: Double = 0.90
    var modeSpeedMultiplier: [String: Double] = [:] // default 1.0 per mode
    var absoluteSpeedCap: Double = 50
    var penaltyDropsSpeed: Bool = true
    var speedUpSmoothing: Double = 0.1
    var speedDownSmoothing: Double = 0.25
    var vMin: Double = 1.0
    // Frame lag
    var displayCarryCap: Int = 3
    var minCellDisplayTime: Double = 1.0 / 60.0
    var settledMaxWait: Double = 0.5
    var dtCap: Double = 0.1
    // Deceleration
    var decelTimeMin: Double = 3.0
    var decelTimeMax: Double = 4.0
    var decelStageFactors: [Double] = [1.0, 1.3, 1.6]
    var pNominal: Double = 2.0
    var pMin: Double = 1.0
    var pMax: Double = 4.0
    // d_min = factor * N. 0.4 (not 1.0) so the stage-1 speed can
    // still find an in-range decel curve for the Number reels (N = 10)
    // instead of stretching deceleration to 5-7 seconds.
    var decelMinDistanceFactor: Double = 0.4
    var tRatioMin: Double = 0.7
    var tRatioMax: Double = 1.5
    var nearMissExact: Double = 0.6
    var nearMissShort: Double = 0.2
    var nearMissOver: Double = 0.2
    var lastCellDelay: Double = 0.35
    /// Short beat with the final symbol on screen before the
    /// reaction pulse starts. Baked in at 0.5 s from the
    /// dialed-in Temporary Tuning sliders; those sliders are
    /// now hidden behind an easter egg in Settings (separate
    /// defaults keys in AppModel; excluded from Tuning JSON
    /// below so old saved Tuning data still decodes).
    var finalSymbolHold: Double = 0.5
    var digitStopDelayMin: Double = 0.2
    var digitStopDelayMax: Double = 0.8
    // Reaction
    var reactionNone: Double = 70
    var reactionLight: Double = 25
    var reactionStrong: Double = 5
    var reactionStageMultipliers: [[Double]] = [[1, 1], [1.3, 1.5], [1.6, 3.0]]
    var reactionDuration: Double = 0.12 // per grow-shrink pulse
    /// Rest gap between consecutive pulses: baked in at 0.45s,
    /// longer than the 0.12s pulse, so repeated pulses read as
    /// separate pops instead of one continuous wobble.
    /// Adjustable only via the hidden easter-egg sliders
    /// (see finalSymbolHold).
    var reactionPulseGap: Double = 0.45
    /// Pulse curve exponent in pow(sin(pi * phase), exponent).
    /// Baked in at 2.30 (a little softer/narrower than the
    /// sin^2 shape at 2.0); lower rises/falls more sharply,
    /// higher is softer and narrower. Adjustable only via
    /// the hidden easter-egg sliders (see finalSymbolHold).
    var reactionCurveExponent: Double = 2.30
    // Effects
    var blinkCount: Int = 3
    var blinkCycleTime: Double = 0.05
    var blinkMinAlpha: Double = 0.3
    var invertCount: Int = 2
    var invertOnTime: Double = 0.070
    var invertOffTime: Double = 0.050
    var invertBoxPaddingDots: Int = 1
    /// Seconds after the last click before stage-3 inversion
    /// (and shake) release. Easter-egg slider, own defaults
    /// key, excluded from CodingKeys like the pulse values.
    var flashReleaseHold: Double = 0.10
    // Rendering
    var baseScale: Int = 2
    var reactionScale: Int = 3

    /// Hidden easter-egg slider values are persisted by AppModel
    /// under their own defaults keys, not in Tuning JSON. Excluding
    /// them here keeps old saved Tuning JSON decodable (no missing
    /// keys) and stops the old-default reactionDuration migration
    /// from overriding a value the user dialed in.
    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case tFast, tBreak, clicksStage1to2, clicksStage2to3
        case penaltyStage1, penaltyStage2, decelFloorCount
        case rollStartBufferCount, penaltyDecelWaitsMinTime
        case decelWaitAfterClick, minRollTime, maxRollTime
        case baseSpeed, stage2Multiplier, stage3Multiplier
        case microAccelMaxRatio, modeSpeedMultiplier
        case absoluteSpeedCap, penaltyDropsSpeed
        case speedUpSmoothing, speedDownSmoothing, vMin
        case displayCarryCap, minCellDisplayTime, settledMaxWait, dtCap
        case decelTimeMin, decelTimeMax, decelStageFactors
        case pNominal, pMin, pMax, decelMinDistanceFactor
        case tRatioMin, tRatioMax
        case nearMissExact, nearMissShort, nearMissOver, lastCellDelay
        case digitStopDelayMin, digitStopDelayMax
        case reactionNone, reactionLight, reactionStrong
        case reactionStageMultipliers
        case blinkCount, blinkCycleTime, blinkMinAlpha
        case invertCount, invertOnTime, invertOffTime, invertBoxPaddingDots
        case baseScale, reactionScale
    }

    func modeMultiplier(_ mode: GameMode) -> Double { modeSpeedMultiplier[mode.rawValue] ?? 1.0 }
    var stage2Threshold: Int { clicksStage1to2 }
    var stage3Threshold: Int { clicksStage1to2 + clicksStage2to3 }

    /// Swift-source form for the Debug "copy constants" button.
    var swiftSource: String {
        """
        // Tuning constants copied from Menu Bar Dice Debug
        baseSpeed = \(baseSpeed), stage2Multiplier = \(stage2Multiplier), stage3Multiplier = \(stage3Multiplier)
        microAccelMaxRatio = \(microAccelMaxRatio), stageSpeedScale = \(stageSpeedScale), accelCurveExponent = \(accelCurveExponent)
        tFast = \(tFast), tBreak = \(tBreak)
        decelTime = \(decelTimeMin)...\(decelTimeMax), pNominal = \(pNominal), pRange = \(pMin)...\(pMax)
        nearMiss exact/short/over = \(nearMissExact)/\(nearMissShort)/\(nearMissOver)
        """
    }
}


extension Tuning {
    /// Custom decoder for one reason: schemaVersion must be
    /// optional on decode, because Tuning JSON saved by older
    /// builds has no such key and the synthesized decoder
    /// would reject the whole saved tuning. Missing decodes
    /// as 0 (pre-versioning), which AppModel migrates once.
    /// Every other key decodes per-field with a baked-default
    /// fallback (see the local value() helper below), so
    /// one missing/corrupt field no longer resets all tuning,
    /// and the easter-egg fields excluded from CodingKeys keep
    /// their baked defaults, also as before. Encoding stays
    /// synthesized from CodingKeys, so saved JSON now carries
    /// schemaVersion. Declared in an extension so the
    /// memberwise initializer (Tuning()) is preserved.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Tuning()
        // Per-field fallback: one missing or corrupt saved field
        // falls back to its baked default instead of rejecting
        // the whole saved Tuning (which used to reset every
        // setting). Unknown keys in old JSON (e.g. removed
        // stripe values) are ignored by the container as before.
        func value<T: Decodable>(_ type: T.Type, _ key: CodingKeys,
                                 default fallback: T) -> T {
            do {
                return try c.decodeIfPresent(type, forKey: key) ?? fallback
            } catch {
                return fallback
            }
        }
        schemaVersion = value(Int.self, .schemaVersion, default: 0)
        tFast = value(Double.self, .tFast, default: d.tFast)
        tBreak = value(Double.self, .tBreak, default: d.tBreak)
        clicksStage1to2 = value(Int.self, .clicksStage1to2, default: d.clicksStage1to2)
        clicksStage2to3 = value(Int.self, .clicksStage2to3, default: d.clicksStage2to3)
        penaltyStage1 = value(Int.self, .penaltyStage1, default: d.penaltyStage1)
        penaltyStage2 = value(Int.self, .penaltyStage2, default: d.penaltyStage2)
        decelFloorCount = value(Int.self, .decelFloorCount, default: d.decelFloorCount)
        rollStartBufferCount = value(Int.self, .rollStartBufferCount, default: d.rollStartBufferCount)
        penaltyDecelWaitsMinTime = value(Bool.self, .penaltyDecelWaitsMinTime, default: d.penaltyDecelWaitsMinTime)
        decelWaitAfterClick = value(Double.self, .decelWaitAfterClick, default: d.decelWaitAfterClick)
        minRollTime = value(Double.self, .minRollTime, default: d.minRollTime)
        maxRollTime = value(Double.self, .maxRollTime, default: d.maxRollTime)
        baseSpeed = value(Double.self, .baseSpeed, default: d.baseSpeed)
        stage2Multiplier = value(Double.self, .stage2Multiplier, default: d.stage2Multiplier)
        stage3Multiplier = value(Double.self, .stage3Multiplier, default: d.stage3Multiplier)
        microAccelMaxRatio = value(Double.self, .microAccelMaxRatio, default: d.microAccelMaxRatio)
        modeSpeedMultiplier = value([String: Double].self, .modeSpeedMultiplier, default: d.modeSpeedMultiplier)
        absoluteSpeedCap = value(Double.self, .absoluteSpeedCap, default: d.absoluteSpeedCap)
        penaltyDropsSpeed = value(Bool.self, .penaltyDropsSpeed, default: d.penaltyDropsSpeed)
        speedUpSmoothing = value(Double.self, .speedUpSmoothing, default: d.speedUpSmoothing)
        speedDownSmoothing = value(Double.self, .speedDownSmoothing, default: d.speedDownSmoothing)
        vMin = value(Double.self, .vMin, default: d.vMin)
        displayCarryCap = value(Int.self, .displayCarryCap, default: d.displayCarryCap)
        minCellDisplayTime = value(Double.self, .minCellDisplayTime, default: d.minCellDisplayTime)
        settledMaxWait = value(Double.self, .settledMaxWait, default: d.settledMaxWait)
        dtCap = value(Double.self, .dtCap, default: d.dtCap)
        decelTimeMin = value(Double.self, .decelTimeMin, default: d.decelTimeMin)
        decelTimeMax = value(Double.self, .decelTimeMax, default: d.decelTimeMax)
        decelStageFactors = value([Double].self, .decelStageFactors, default: d.decelStageFactors)
        pNominal = value(Double.self, .pNominal, default: d.pNominal)
        pMin = value(Double.self, .pMin, default: d.pMin)
        pMax = value(Double.self, .pMax, default: d.pMax)
        decelMinDistanceFactor = value(Double.self, .decelMinDistanceFactor, default: d.decelMinDistanceFactor)
        tRatioMin = value(Double.self, .tRatioMin, default: d.tRatioMin)
        tRatioMax = value(Double.self, .tRatioMax, default: d.tRatioMax)
        nearMissExact = value(Double.self, .nearMissExact, default: d.nearMissExact)
        nearMissShort = value(Double.self, .nearMissShort, default: d.nearMissShort)
        nearMissOver = value(Double.self, .nearMissOver, default: d.nearMissOver)
        lastCellDelay = value(Double.self, .lastCellDelay, default: d.lastCellDelay)
        // Excluded from CodingKeys (own defaults keys in
        // AppModel); baked defaults, applied over after decode.
        finalSymbolHold = 0.5
        digitStopDelayMin = value(Double.self, .digitStopDelayMin, default: d.digitStopDelayMin)
        digitStopDelayMax = value(Double.self, .digitStopDelayMax, default: d.digitStopDelayMax)
        reactionNone = value(Double.self, .reactionNone, default: d.reactionNone)
        reactionLight = value(Double.self, .reactionLight, default: d.reactionLight)
        reactionStrong = value(Double.self, .reactionStrong, default: d.reactionStrong)
        reactionStageMultipliers = value([[Double]].self, .reactionStageMultipliers, default: d.reactionStageMultipliers)
        reactionDuration = 0.12
        reactionPulseGap = 0.45
        reactionCurveExponent = 2.30
        flashReleaseHold = 0.10
        stageSpeedScale = 0.80
        accelCurveExponent = 0.90
        blinkCount = value(Int.self, .blinkCount, default: d.blinkCount)
        blinkCycleTime = value(Double.self, .blinkCycleTime, default: d.blinkCycleTime)
        blinkMinAlpha = value(Double.self, .blinkMinAlpha, default: d.blinkMinAlpha)
        invertCount = value(Int.self, .invertCount, default: d.invertCount)
        invertOnTime = value(Double.self, .invertOnTime, default: d.invertOnTime)
        invertOffTime = value(Double.self, .invertOffTime, default: d.invertOffTime)
        invertBoxPaddingDots = value(Int.self, .invertBoxPaddingDots, default: d.invertBoxPaddingDots)
        baseScale = value(Int.self, .baseScale, default: d.baseScale)
        reactionScale = value(Int.self, .reactionScale, default: d.reactionScale)
        // Saved/hand-edited JSON must not crash indexing:
        // pad/truncate stage arrays to the expected shape and
        // replace non-finite or non-positive factors with defaults.
        let defaultFactors = [1.0, 1.3, 1.6]
        decelStageFactors = (0..<3).map { i in
            let v = i < decelStageFactors.count ? decelStageFactors[i] : defaultFactors[i]
            return v.isFinite && v > 0 ? v : defaultFactors[i]
        }
        let defaultMultipliers = [[1.0, 1.0], [1.3, 1.5], [1.6, 3.0]]
        reactionStageMultipliers = (0..<3).map { i in
            let row = i < reactionStageMultipliers.count
                ? reactionStageMultipliers[i] : defaultMultipliers[i]
            return (0..<2).map { j in
                let v = j < row.count ? row[j] : defaultMultipliers[i][j]
                return v.isFinite && v >= 0 ? v : defaultMultipliers[i][j]
            }
        }
        // Range/relationship validation: any value outside its
        // sane range (or contradicting a paired value) falls
        // back to the baked default, field by field. In-range
        // values — including every dialed-in feel value — pass
        // through untouched.
        self = sanitized()
    }

    /// Copy with every out-of-range or self-contradicting
    /// value replaced by its baked default. Ranges are wide
    /// (they cover the Debug/easter-egg slider ranges); this
    /// only catches corrupt or hand-edited saved data, never
    /// a value the app itself can produce.
    func sanitized() -> Tuning {
        var t = self
        let d = Tuning()
        func fix(_ value: Double, _ range: ClosedRange<Double>,
                 _ fallback: Double) -> Double {
            value.isFinite && range.contains(value) ? value : fallback
        }
        func fixInt(_ value: Int, _ range: ClosedRange<Int>,
                    _ fallback: Int) -> Int {
            range.contains(value) ? value : fallback
        }
        // Click judgement: the pair must stay ordered.
        if !(t.tFast.isFinite && t.tBreak.isFinite
             && t.tFast > 0 && t.tFast < t.tBreak && t.tBreak <= 3) {
            t.tFast = d.tFast; t.tBreak = d.tBreak
        }
        t.clicksStage1to2 = fixInt(t.clicksStage1to2, 1...1000, d.clicksStage1to2)
        t.clicksStage2to3 = fixInt(t.clicksStage2to3, 1...1000, d.clicksStage2to3)
        t.penaltyStage1 = fixInt(t.penaltyStage1, 0...100, d.penaltyStage1)
        t.penaltyStage2 = fixInt(t.penaltyStage2, 0...100, d.penaltyStage2)
        t.decelFloorCount = fixInt(t.decelFloorCount, 0...1000, d.decelFloorCount)
        t.rollStartBufferCount = fixInt(t.rollStartBufferCount, 0...100, d.rollStartBufferCount)
        t.decelWaitAfterClick = fix(t.decelWaitAfterClick, 0...10, d.decelWaitAfterClick)
        t.minRollTime = fix(t.minRollTime, 0...60, d.minRollTime)
        t.maxRollTime = fix(t.maxRollTime, 0...3600, d.maxRollTime)
        if t.maxRollTime > 0 && t.maxRollTime < t.minRollTime {
            t.maxRollTime = d.maxRollTime
        }
        // Speed: stage multipliers must not decrease by stage.
        t.baseSpeed = fix(t.baseSpeed, 0.1...100, d.baseSpeed)
        if !(t.stage2Multiplier.isFinite && t.stage3Multiplier.isFinite
             && t.stage2Multiplier >= 1 && t.stage3Multiplier >= t.stage2Multiplier
             && t.stage3Multiplier <= 10) {
            t.stage2Multiplier = d.stage2Multiplier
            t.stage3Multiplier = d.stage3Multiplier
        }
        t.microAccelMaxRatio = fix(t.microAccelMaxRatio, 0...1, d.microAccelMaxRatio)
        t.stageSpeedScale = fix(t.stageSpeedScale, 0.5...1.5, d.stageSpeedScale)
        t.accelCurveExponent = fix(t.accelCurveExponent, 0.5...3, d.accelCurveExponent)
        t.modeSpeedMultiplier = t.modeSpeedMultiplier.filter {
            $0.value.isFinite && (0.1...10).contains($0.value)
        }
        t.absoluteSpeedCap = fix(t.absoluteSpeedCap, 1...1000, d.absoluteSpeedCap)
        t.speedUpSmoothing = fix(t.speedUpSmoothing, 0...5, d.speedUpSmoothing)
        t.speedDownSmoothing = fix(t.speedDownSmoothing, 0...5, d.speedDownSmoothing)
        t.vMin = fix(t.vMin, 0.01...100, d.vMin)
        // Frame lag
        t.displayCarryCap = fixInt(t.displayCarryCap, 0...100, d.displayCarryCap)
        t.minCellDisplayTime = fix(t.minCellDisplayTime, 0...1, d.minCellDisplayTime)
        t.settledMaxWait = fix(t.settledMaxWait, 0...5, d.settledMaxWait)
        t.dtCap = fix(t.dtCap, 0.001...1, d.dtCap)
        // Deceleration: paired ranges must stay ordered.
        if !(t.decelTimeMin.isFinite && t.decelTimeMax.isFinite
             && t.decelTimeMin > 0 && t.decelTimeMin <= t.decelTimeMax
             && t.decelTimeMax <= 30) {
            t.decelTimeMin = d.decelTimeMin; t.decelTimeMax = d.decelTimeMax
        }
        t.decelStageFactors = (0..<3).map { i in
            let v = i < t.decelStageFactors.count
                ? t.decelStageFactors[i] : d.decelStageFactors[i]
            return fix(v, 0.01...10, d.decelStageFactors[i])
        }
        if !(t.pMin.isFinite && t.pNominal.isFinite && t.pMax.isFinite
             && t.pMin > 0 && t.pMin <= t.pNominal
             && t.pNominal <= t.pMax && t.pMax <= 20) {
            t.pMin = d.pMin; t.pNominal = d.pNominal; t.pMax = d.pMax
        }
        t.decelMinDistanceFactor = fix(t.decelMinDistanceFactor, 0...10, d.decelMinDistanceFactor)
        if !(t.tRatioMin.isFinite && t.tRatioMax.isFinite
             && t.tRatioMin > 0 && t.tRatioMin <= t.tRatioMax
             && t.tRatioMax <= 10) {
            t.tRatioMin = d.tRatioMin; t.tRatioMax = d.tRatioMax
        }
        t.nearMissExact = fix(t.nearMissExact, 0...10, d.nearMissExact)
        t.nearMissShort = fix(t.nearMissShort, 0...10, d.nearMissShort)
        t.nearMissOver = fix(t.nearMissOver, 0...10, d.nearMissOver)
        if t.nearMissExact + t.nearMissShort + t.nearMissOver <= 0 {
            t.nearMissExact = d.nearMissExact
            t.nearMissShort = d.nearMissShort
            t.nearMissOver = d.nearMissOver
        }
        t.lastCellDelay = fix(t.lastCellDelay, 0...5, d.lastCellDelay)
        t.finalSymbolHold = fix(t.finalSymbolHold, 0...0.6, d.finalSymbolHold)
        if !(t.digitStopDelayMin.isFinite && t.digitStopDelayMax.isFinite
             && t.digitStopDelayMin >= 0
             && t.digitStopDelayMin <= t.digitStopDelayMax
             && t.digitStopDelayMax <= 10) {
            t.digitStopDelayMin = d.digitStopDelayMin
            t.digitStopDelayMax = d.digitStopDelayMax
        }
        // Reaction
        t.reactionNone = fix(t.reactionNone, 0...1000, d.reactionNone)
        t.reactionLight = fix(t.reactionLight, 0...1000, d.reactionLight)
        t.reactionStrong = fix(t.reactionStrong, 0...1000, d.reactionStrong)
        if t.reactionNone + t.reactionLight + t.reactionStrong <= 0 {
            t.reactionNone = d.reactionNone
            t.reactionLight = d.reactionLight
            t.reactionStrong = d.reactionStrong
        }
        t.reactionStageMultipliers = (0..<3).map { i in
            let row = i < t.reactionStageMultipliers.count
                ? t.reactionStageMultipliers[i] : d.reactionStageMultipliers[i]
            return (0..<2).map { j in
                let v = j < row.count ? row[j] : d.reactionStageMultipliers[i][j]
                return fix(v, 0...100, d.reactionStageMultipliers[i][j])
            }
        }
        t.reactionDuration = fix(t.reactionDuration, 0.05...0.3, d.reactionDuration)
        t.reactionPulseGap = fix(t.reactionPulseGap, 0...0.6, d.reactionPulseGap)
        t.reactionCurveExponent = fix(t.reactionCurveExponent, 0.5...4, d.reactionCurveExponent)
        // Effects
        t.blinkCount = fixInt(t.blinkCount, 1...20, d.blinkCount)
        t.blinkCycleTime = fix(t.blinkCycleTime, 0.001...2, d.blinkCycleTime)
        t.blinkMinAlpha = fix(t.blinkMinAlpha, 0...1, d.blinkMinAlpha)
        t.invertCount = fixInt(t.invertCount, 1...20, d.invertCount)
        t.invertOnTime = fix(t.invertOnTime, 0.03...0.3, d.invertOnTime)
        t.invertOffTime = fix(t.invertOffTime, 0.03...0.3, d.invertOffTime)
        t.invertBoxPaddingDots = fixInt(t.invertBoxPaddingDots, 0...10, d.invertBoxPaddingDots)
        t.flashReleaseHold = fix(t.flashReleaseHold, 0.1...0.8, d.flashReleaseHold)
        // Rendering scales
        t.baseScale = fixInt(t.baseScale, 1...10, d.baseScale)
        t.reactionScale = fixInt(t.reactionScale, 1...10, d.reactionScale)
        if t.reactionScale < t.baseScale { t.reactionScale = t.baseScale }
        return t
    }
}
