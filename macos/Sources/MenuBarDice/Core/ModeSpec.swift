import Foundation

// MARK: - Mode specification (outcome labels / counts / tiers)
//
// Ported from the Claude build's ModeSpec design, adapted to
// this app's confirmed mode set and order:
// Dice -> O/X -> Y/N -> Up/Down -> Left/Right -> Number.
// There is no stock mode. Every mode is visible in Settings;
// tier is descriptive only and never hides a mode.

enum ModeTier: String, Codable {
    case core
    case undecided
}

struct ModeSpec {
    let mode: GameMode
    let displayNameEN: String
    let outcomeLabels: [String]
    let speedMultiplier: Double
    let tier: ModeTier
    var isVisible: Bool = true
    var isPremium: Bool = false

    var outcomeCount: Int { outcomeLabels.count }
    /// Uniform outcomes: Y/N 1/2, dice 1/6, Number 1/100.
    var outcomeProbability: Double {
        outcomeCount > 0 ? 1.0 / Double(outcomeCount) : 0
    }
    /// Reel layout: Number is two 10-cell reels, dice rolls on
    /// a 4-cell vertical cycle, every other mode is one 2-cell reel.
    var reelCount: Int { mode == .digits ? 2 : 1 }
    var cellsPerReel: Int {
        switch mode {
        case .digits: return 10
        case .dice: return 4
        default: return 2
        }
    }
}

extension ModeRegistry {
    /// First screen always starts on Dice, regardless of the
    /// mode used last time.
    static let defaultMode: GameMode = .dice

    static let allSpecs: [ModeSpec] = GameMode.allCases.map { makeSpec($0) }

    static func spec(for mode: GameMode) -> ModeSpec {
        allSpecs.first { $0.mode == mode } ?? makeSpec(mode)
    }

    /// Uniform outcome index with an injectable generator, so
    /// tests can seed it. Number draws once over 0..<100;
    /// the two digits are never drawn separately.
    static func randomOutcomeIndex<G: RandomNumberGenerator>(
        for mode: GameMode, using rng: inout G) -> Int {
        Int.random(in: 0..<spec(for: mode).outcomeCount, using: &rng)
    }

    static func randomIdleSymbolIndex<G: RandomNumberGenerator>(
        for mode: GameMode, using rng: inout G) -> Int {
        randomOutcomeIndex(for: mode, using: &rng)
    }

    private static func makeSpec(_ mode: GameMode) -> ModeSpec {
        switch mode {
        case .dice:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: ["1", "2", "3", "4", "5", "6"],
                            speedMultiplier: 1.0, tier: .core)
        case .ox:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: ["O", "X"],
                            speedMultiplier: 1.0, tier: .undecided)
        case .yesNo:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: ["Y", "N"],
                            speedMultiplier: 1.0, tier: .core)
        case .upDown:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: ["UP", "DOWN"],
                            speedMultiplier: 1.0, tier: .undecided)
        case .leftRight:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: ["LEFT", "RIGHT"],
                            speedMultiplier: 1.0, tier: .undecided)
        case .digits:
            return ModeSpec(mode: mode, displayNameEN: mode.displayNameEN,
                            outcomeLabels: (0..<100).map { String(format: "%02d", $0) },
                            speedMultiplier: 1.0, tier: .undecided)
        }
    }
}

enum ModeSelection {
    /// Modes shown in Settings, in definition order.
    static func available() -> [GameMode] {
        GameMode.allCases.filter { Entitlements.isAvailable($0) }
    }

    /// Restore a saved mode raw value; missing, unknown, or
    /// unavailable values fall back to the default (Dice).
    /// The app itself always launches on Dice and does not
    /// pass a saved value at startup.
    static func restore(saved: String?) -> GameMode {
        guard let saved, let mode = GameMode(rawValue: saved),
              Entitlements.isAvailable(mode) else {
            return ModeRegistry.defaultMode
        }
        return mode
    }
}

/// Typed stage (1...3) instead of a bare Int at call sites
/// that want it. ClickEngine keeps its Int stage; this is a
/// lossless wrapper for new code and tests.
enum AccelStage: Int, CaseIterable, Codable {
    case one = 1
    case two = 2
    case three = 3
    var index: Int { rawValue - 1 }
    init(clamping stage: Int) {
        self = AccelStage(rawValue: min(3, max(1, stage))) ?? .one
    }
}
