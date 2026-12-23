import Foundation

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
