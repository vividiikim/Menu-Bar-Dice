import Foundation

// MARK: - Reel setup per predetermined result
//
// The Claude build described each mode as reels (count, cells
// per reel, target per reel). This is the same description
// for this app's modes, and RollEngine.setupTracks builds
// its tracks from it. Dice targetIndex here is the face index
// (0...5); the rolling track itself uses the 4-cell vertical
// cycle and resolves its target cell at deceleration entry,
// exactly as before. Number targets are tens then ones,
// drawn once as a single 0...99 value.

struct ReelSetup: Equatable {
    var sequences: [[String]]
    var cellsPerReel: [Int]
    var targetIndices: [Int]
    var reelCount: Int { sequences.count }
}

enum ReelSetupBuilder {
    static func setup(for result: RollResult) -> ReelSetup {
        switch result {
        case .yesNo(let yes):
            return ReelSetup(sequences: [["Y", "N"]],
                             cellsPerReel: [2],
                             targetIndices: [yes ? 0 : 1])
        case .dice(let face):
            return ReelSetup(sequences: [(1...6).map { "D\($0)" }],
                             cellsPerReel: [4],
                             targetIndices: [face - 1])
        case .digits(let value):
            return ReelSetup(sequences: [(0...9).map(String.init),
                                         (0...9).map(String.init)],
                             cellsPerReel: [10, 10],
                             targetIndices: [value / 10, value % 10])
        case .ox(let isO):
            return ReelSetup(sequences: [["O", "X"]],
                             cellsPerReel: [2],
                             targetIndices: [isO ? 0 : 1])
        case .upDown(let up):
            return ReelSetup(sequences: [["UP", "DOWN"]],
                             cellsPerReel: [2],
                             targetIndices: [up ? 0 : 1])
        case .leftRight(let right):
            return ReelSetup(sequences: [["LEFT", "RIGHT"]],
                             cellsPerReel: [2],
                             targetIndices: [right ? 1 : 0])
        }
    }

    /// Sorted digit-reel stop-delay bounds: Debug tuning could
    /// invert min/max, and random(in:) with a reversed range
    /// would crash. Baked bounds are 0.2...0.8 seconds; one
    /// reel stops first, the other waits this delay.
    static func digitDelayBounds(tuning: Tuning) -> ClosedRange<Double> {
        let lo = min(tuning.digitStopDelayMin, tuning.digitStopDelayMax)
        let hi = max(tuning.digitStopDelayMin, tuning.digitStopDelayMax)
        return lo...hi
    }
}
