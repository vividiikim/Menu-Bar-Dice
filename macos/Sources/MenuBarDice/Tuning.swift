import Foundation

/// All numeric constants live here (spec §0/§11). Nothing else hard-codes tuning values.
struct Tuning: Codable, Equatable {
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
    var invertOnTime: Double = 0.085
    var invertOffTime: Double = 0.085
    var invertBoxPaddingDots: Int = 1
    // Rendering
    var baseScale: Int = 2
    var reactionScale: Int = 3

    /// Hidden easter-egg slider values are persisted by AppModel
    /// under their own defaults keys, not in Tuning JSON. Excluding
    /// them here keeps old saved Tuning JSON decodable (no missing
    /// keys) and stops the old-default reactionDuration migration
    /// from overriding a value the user dialed in.
    private enum CodingKeys: String, CodingKey {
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
