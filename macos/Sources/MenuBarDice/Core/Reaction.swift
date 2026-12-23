import Foundation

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
        pick(tuning: tuning, stage: stage, randomUnit: Double.random(in: 0..<1))
    }

    /// Same weighted pick with an injectable uniform draw
    /// in 0..<1, so RollEngine tests can force a reaction.
    static func pick(tuning: Tuning, stage: Int, randomUnit x: Double) -> Reaction {
        let p = probabilities(tuning: tuning, stage: stage)
        if x < p.none { return .none }
        if x < p.none + p.light { return .light }
        return .strong
    }
}
