import SwiftUI
import AppKit

/// Two-digit display/parsing for the Number Min/Max fields:
/// the defaults show as "00" and "99" (and any single-digit
/// value shows with a leading zero, e.g. "05"). Parsing
/// accepts plain integers and clamps into 0...99, matching
/// the bindings; invalid text throws so SwiftUI reverts the
/// field to the current value.
struct TwoDigitNumberFormat: ParseableFormatStyle {
    var parseStrategy = TwoDigitParseStrategy()

    func format(_ value: Int) -> String {
        String(format: "%02d", min(99, max(0, value)))
    }
}

struct TwoDigitParseStrategy: ParseStrategy {
    func parse(_ value: String) throws -> Int {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard let number = Int(trimmed) else {
            throw CocoaError(.formatting)
        }
        return min(99, max(0, number))
    }
}

