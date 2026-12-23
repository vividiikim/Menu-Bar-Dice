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
