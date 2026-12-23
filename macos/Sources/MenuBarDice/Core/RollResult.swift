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
        draw(mode: mode, digitRange: digitRange, randomness: .system)
    }

    /// Same uniform draw through the engine's injectable
    /// randomness, so a fixed RollRandomness reproduces the
    /// predetermined result too (not only the presentation).
    static func draw(mode: GameMode, digitRange: ClosedRange<Int> = 0...99,
                     randomness: RollRandomness) -> RollResult {
        switch mode {
        case .yesNo: return .yesNo(randomness.bool())
        case .dice: return .dice(randomness.intInRange(1...6))
        case .digits: return .digits(randomness.intInRange(digitRange))
        case .ox: return .ox(randomness.bool())
        case .upDown: return .upDown(randomness.bool())
        case .leftRight: return .leftRight(randomness.bool())
        }
    }
}
