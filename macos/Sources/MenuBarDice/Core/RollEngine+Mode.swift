import Foundation

// MARK: - RollEngine: mode change / idle symbol

extension RollEngine {
    // MARK: Mode change / idle symbol

    /// Applies immediately, even mid-roll: changing mode cancels
    /// the current roll on the spot and shows the new mode right
    /// away. Re-setting the same mode never clears a settled
    /// result back to a random initial symbol. Returns whether
    /// the mode actually changed (App then stops the tick timer,
    /// re-arms auto-roll, and renders).
    mutating func cancelForModeChange(to newMode: GameMode,
                                      digitRange: ClosedRange<Int>) -> Bool {
        guard activeMode != newMode else { return false }
        activeMode = newMode
        state = .idle
        rollTuning = nil
        result = nil
        clickEngine = nil
        tracks = []
        sequences = []
        blinkStart = nil
        stageInvertStart = nil
        stageInvertContinuous = false
        latchedShakeLevel = .none
        decelBeginAt = nil
        diceTumbling = false
        diceRoll = nil
        // Clear every per-roll leftover so nothing from the cancelled
        // roll can leak into the new mode's idle image or next roll.
        reaction = .none
        currentSpeed = 0
        decelEntrySpeed = 0
        isAutoRoll = false
        lastDisplayAdvance = []
        randomizeIdleSymbol(digitRange: digitRange)
        return true
    }

    mutating func randomizeIdleSymbol(digitRange: ClosedRange<Int>) {
        switch mode {
        case .yesNo: idleSymbols = [randomness.bool() ? "Y" : "N"]
        case .dice: idleSymbols = ["D\(randomness.intInRange(1...6))"]
        case .digits:
            let v = randomness.intInRange(digitRange)
            idleSymbols = [String(v / 10), String(v % 10)]
        case .ox: idleSymbols = [randomness.bool() ? "O" : "X"]
        case .upDown: idleSymbols = [randomness.bool() ? "UP" : "DOWN"]
        case .leftRight: idleSymbols = [randomness.bool() ? "LEFT" : "RIGHT"]
        }
    }

    /// Replace a shown Number only if it is outside the current
    /// range; an in-range settled result stays fixed. Returns
    /// whether the shown symbol was replaced.
    mutating func fixDigitRangeIfNeeded(digitRange: ClosedRange<Int>) -> Bool {
        guard mode == .digits, state == .idle else { return false }
        if let current = Int(idleSymbols.joined()),
           digitRange.contains(current) { return false }
        randomizeIdleSymbol(digitRange: digitRange)
        return true
    }
}
