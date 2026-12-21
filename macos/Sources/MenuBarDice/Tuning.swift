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
    // Speed (cells/sec). Stage 1 starts at 8; with the 1 : 2 : 3.5
    // stage ratios below, stages run 8 / 16 / 28.
    var baseSpeed: Double = 8
    var stage2Multiplier: Double = 2.0
    var stage3Multiplier: Double = 3.5
    var microAccelMaxRatio: Double = 0.5
    var modeSpeedMultiplier: [String: Double] = [:] // default 1.0 per mode
    var absoluteSpeedCap: Double = 50
    var penaltyDropsSpeed: Bool = true
    var speedUpSmoothing: Double = 0.1
    var speedDownSmoothing: Double = 0.25
    var vMin: Double = 1.0
    // Stripes (motion blur)
    var stripeEnterSpeed: Double = 30
    var stripeExitSpeed: Double = 26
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
        case stripeEnterSpeed, stripeExitSpeed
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
        microAccelMaxRatio = \(microAccelMaxRatio), tFast = \(tFast), tBreak = \(tBreak)
        decelTime = \(decelTimeMin)...\(decelTimeMax), pNominal = \(pNominal), pRange = \(pMin)...\(pMax)
        nearMiss exact/short/over = \(nearMissExact)/\(nearMissShort)/\(nearMissOver)
        stripe enter/exit = \(stripeEnterSpeed)/\(stripeExitSpeed)
        """
    }
}

extension Tuning {
    /// Custom decoder for one reason: schemaVersion must be
    /// optional on decode, because Tuning JSON saved by older
    /// builds has no such key and the synthesized decoder
    /// would reject the whole saved tuning. Missing decodes
    /// as 0 (pre-versioning), which AppModel migrates once.
    /// Every other key stays required exactly as before, and
    /// the easter-egg fields excluded from CodingKeys keep
    /// their baked defaults, also as before. Encoding stays
    /// synthesized from CodingKeys, so saved JSON now carries
    /// schemaVersion. Declared in an extension so the
    /// memberwise initializer (Tuning()) is preserved.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 0
        tFast = try c.decode(Double.self, forKey: .tFast)
        tBreak = try c.decode(Double.self, forKey: .tBreak)
        clicksStage1to2 = try c.decode(Int.self, forKey: .clicksStage1to2)
        clicksStage2to3 = try c.decode(Int.self, forKey: .clicksStage2to3)
        penaltyStage1 = try c.decode(Int.self, forKey: .penaltyStage1)
        penaltyStage2 = try c.decode(Int.self, forKey: .penaltyStage2)
        decelFloorCount = try c.decode(Int.self, forKey: .decelFloorCount)
        rollStartBufferCount = try c.decode(Int.self, forKey: .rollStartBufferCount)
        penaltyDecelWaitsMinTime = try c.decode(Bool.self, forKey: .penaltyDecelWaitsMinTime)
        decelWaitAfterClick = try c.decode(Double.self, forKey: .decelWaitAfterClick)
        minRollTime = try c.decode(Double.self, forKey: .minRollTime)
        maxRollTime = try c.decode(Double.self, forKey: .maxRollTime)
        baseSpeed = try c.decode(Double.self, forKey: .baseSpeed)
        stage2Multiplier = try c.decode(Double.self, forKey: .stage2Multiplier)
        stage3Multiplier = try c.decode(Double.self, forKey: .stage3Multiplier)
        microAccelMaxRatio = try c.decode(Double.self, forKey: .microAccelMaxRatio)
        modeSpeedMultiplier = try c.decode([String: Double].self, forKey: .modeSpeedMultiplier)
        absoluteSpeedCap = try c.decode(Double.self, forKey: .absoluteSpeedCap)
        penaltyDropsSpeed = try c.decode(Bool.self, forKey: .penaltyDropsSpeed)
        speedUpSmoothing = try c.decode(Double.self, forKey: .speedUpSmoothing)
        speedDownSmoothing = try c.decode(Double.self, forKey: .speedDownSmoothing)
        vMin = try c.decode(Double.self, forKey: .vMin)
        stripeEnterSpeed = try c.decode(Double.self, forKey: .stripeEnterSpeed)
        stripeExitSpeed = try c.decode(Double.self, forKey: .stripeExitSpeed)
        displayCarryCap = try c.decode(Int.self, forKey: .displayCarryCap)
        minCellDisplayTime = try c.decode(Double.self, forKey: .minCellDisplayTime)
        settledMaxWait = try c.decode(Double.self, forKey: .settledMaxWait)
        dtCap = try c.decode(Double.self, forKey: .dtCap)
        decelTimeMin = try c.decode(Double.self, forKey: .decelTimeMin)
        decelTimeMax = try c.decode(Double.self, forKey: .decelTimeMax)
        decelStageFactors = try c.decode([Double].self, forKey: .decelStageFactors)
        pNominal = try c.decode(Double.self, forKey: .pNominal)
        pMin = try c.decode(Double.self, forKey: .pMin)
        pMax = try c.decode(Double.self, forKey: .pMax)
        decelMinDistanceFactor = try c.decode(Double.self, forKey: .decelMinDistanceFactor)
        tRatioMin = try c.decode(Double.self, forKey: .tRatioMin)
        tRatioMax = try c.decode(Double.self, forKey: .tRatioMax)
        nearMissExact = try c.decode(Double.self, forKey: .nearMissExact)
        nearMissShort = try c.decode(Double.self, forKey: .nearMissShort)
        nearMissOver = try c.decode(Double.self, forKey: .nearMissOver)
        lastCellDelay = try c.decode(Double.self, forKey: .lastCellDelay)
        // Excluded from CodingKeys (own defaults keys in
        // AppModel); baked defaults, applied over after decode.
        finalSymbolHold = 0.5
        digitStopDelayMin = try c.decode(Double.self, forKey: .digitStopDelayMin)
        digitStopDelayMax = try c.decode(Double.self, forKey: .digitStopDelayMax)
        reactionNone = try c.decode(Double.self, forKey: .reactionNone)
        reactionLight = try c.decode(Double.self, forKey: .reactionLight)
        reactionStrong = try c.decode(Double.self, forKey: .reactionStrong)
        reactionStageMultipliers = try c.decode([[Double]].self, forKey: .reactionStageMultipliers)
        reactionDuration = 0.12
        reactionPulseGap = 0.45
        reactionCurveExponent = 2.30
        flashReleaseHold = 0.10
        blinkCount = try c.decode(Int.self, forKey: .blinkCount)
        blinkCycleTime = try c.decode(Double.self, forKey: .blinkCycleTime)
        blinkMinAlpha = try c.decode(Double.self, forKey: .blinkMinAlpha)
        invertCount = try c.decode(Int.self, forKey: .invertCount)
        invertOnTime = try c.decode(Double.self, forKey: .invertOnTime)
        invertOffTime = try c.decode(Double.self, forKey: .invertOffTime)
        invertBoxPaddingDots = try c.decode(Int.self, forKey: .invertBoxPaddingDots)
        baseScale = try c.decode(Int.self, forKey: .baseScale)
        reactionScale = try c.decode(Int.self, forKey: .reactionScale)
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
    }
}

enum GameMode: String, CaseIterable, Codable {
    case dice, ox, yesNo, upDown, leftRight, digits // Settings order: Dice, O/X second, Number last
    var displayNameEN: String {
        switch self {
        case .yesNo: return "Y / N"
        case .dice: return "Dice"
        case .digits: return "Number"
        case .ox: return "O / X"
        case .upDown: return "Up / Down"
        case .leftRight: return "Left / Right"
        }
    }
    var isVerticalStripe: Bool { self != .leftRight }
}

struct ModeRegistryEntry {
    let mode: GameMode
    var isVisible: Bool = true
    var isPremium: Bool = false
}

enum ModeRegistry {
    // Development: every mode visible, none premium (spec §0). Hide via flags, never delete code.
    static let entries: [ModeRegistryEntry] = GameMode.allCases.map { ModeRegistryEntry(mode: $0) }
    static func entry(_ mode: GameMode) -> ModeRegistryEntry {
        entries.first { $0.mode == mode } ?? ModeRegistryEntry(mode: mode, isVisible: false)
    }
}

enum Entitlements {
    // No payment logic until the sales route is decided (spec §0).
    static func isUnlocked(_ mode: GameMode) -> Bool { true }
    static func isAvailable(_ mode: GameMode) -> Bool {
        ModeRegistry.entry(mode).isVisible && isUnlocked(mode)
    }
    static func resolved(_ mode: GameMode) -> GameMode { isAvailable(mode) ? mode : .dice }
}
