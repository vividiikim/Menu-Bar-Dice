import Foundation

// MARK: - Dice 3D roll (orientation tracking)
//
// Adapted from the Claude build's DiceRoll: the die's full
// orientation (top/front, opposites summing to 7) is tracked
// through every tumble step, so consecutive faces are always
// physically adjacent — never the same face, never the
// opposite face. While rolling fast the die tumbles in
// random directions; when deceleration begins, `resolve()`
// reverse-plans the settling sequence from the orientation
// on screen at that moment:
//
//  - If the predetermined target face is in the vertical
//    cycle (top/front/bottom/back), settling is a pure
//    vertical roll through that 4-face cycle, in one fixed
//    direction chosen at roll start.
//  - If the target is a side face (left/right), the first
//    settling step rolls sideways so the target comes to
//    the top, then vertical rolling takes over. The
//    sequence is 8 cells ([current top] + vertical cycle +
//    cycle head) so the sideways step is part of the
//    deceleration instead of an instant jump at its start,
//    and the target sits at index 5.
//
// Either way sequence[0] is the face already on screen when
// deceleration begins (no jump), every consecutive pair —
// including the wrap from the last cell back to the first —
// is an adjacent-face roll, and sequence[targetIndex] is
// exactly the predetermined result. The result itself is
// drawn before the roll starts and never changes; this
// type only plans how the die physically arrives at it.

enum DiceMove: CaseIterable {
    case up, down, left, right

    var inverse: DiceMove {
        switch self {
        case .up: return .down
        case .down: return .up
        case .left: return .right
        case .right: return .left
        }
    }
}

extension DiceOrientation {
    /// Orientation after rolling one step in `move` direction.
    func rolled(_ move: DiceMove) -> DiceOrientation {
        var next = self
        switch move {
        case .up: next.rollUp()
        case .down: next.rollDown()
        case .left: next.rollLeft()
        case .right: next.rollRight()
        }
        return next
    }

    /// Faces reachable on top by vertical rolling only.
    func inVerticalCycle(_ face: Int) -> Bool {
        verticalCycle.contains(face)
    }

    /// Top faces while rolling vertically in one fixed
    /// direction: A = up (top -> front -> bottom -> back),
    /// B = down (top -> back -> bottom -> front).
    func verticalSequence(directionA: Bool) -> [Int] {
        directionA ? verticalCycle
                   : [top, back, bottom, front]
    }

    /// The sideways roll that brings `face` (a left/right
    /// face) to the top: rolling right puts the left face
    /// on top, rolling left puts the right face on top.
    func sideMove(toTop face: Int) -> DiceMove? {
        if face == left { return .right }
        if face == right { return .left }
        return nil
    }
}

struct DiceRoll {
    /// Settling plan produced by `resolve()`: the face shown
    /// at each deceleration cell and where the predetermined
    /// target sits in it.
    struct Resolved: Equatable {
        var faces: [Int]
        var targetIndex: Int
        /// Orientation once settled (top == target face), so
        /// the next roll starts from the face on screen.
        var finalOrientation: DiceOrientation
    }

    let targetFace: Int
    /// Vertical settling direction, fixed for the whole roll.
    let directionA: Bool
    /// Tie-break preference from the Claude build; the
    /// sideways direction is normally determined by which
    /// side the target is on, so this only covers the
    /// unreachable fallback in `plan`.
    let leftFirst: Bool
    private(set) var orientation: DiceOrientation
    private(set) var movesApplied = 0
    private(set) var resolved: Resolved?

    init(initial: DiceOrientation, targetFace: Int,
         directionA: Bool, leftFirst: Bool) {
        orientation = initial
        self.targetFace = min(6, max(1, targetFace))
        self.directionA = directionA
        self.leftFirst = leftFirst
    }

    var topFace: Int { orientation.top }

    /// Orientation after actually traversing `steps` cells of
    /// the resolved settling sequence (wrapping around it).
    /// The deceleration plan usually travels several laps
    /// past targetIndex, and a full lap of the 8-cell
    /// side-face sequence is NOT orientation-neutral (the
    /// wrap transition rolls a different way), so the stored
    /// orientation must follow the real step count or the
    /// next roll starts from a front face that was never on
    /// screen. Each transition's move is recovered from the
    /// face pair, which is unique for adjacent faces.
    func orientation(afterSteps steps: Int) -> DiceOrientation {
        guard let resolved, steps > 0, !resolved.faces.isEmpty else {
            return orientation
        }
        var current = orientation
        for step in 0..<steps {
            let nextFace = resolved.faces[(step + 1) % resolved.faces.count]
            for move in DiceMove.allCases where current.rolled(move).top == nextFace {
                current = current.rolled(move)
                break
            }
        }
        return current
    }

    /// One tumble step while rolling fast.
    mutating func roll(_ move: DiceMove) {
        orientation = orientation.rolled(move)
        movesApplied += 1
    }

    /// One random tumble step; `intBelow` is the engine's
    /// injectable uniform draw (0..<4).
    mutating func rollRandom(intBelow: (Int) -> Int) {
        let moves = DiceMove.allCases
        roll(moves[min(moves.count - 1, max(0, intBelow(moves.count)))])
    }

    /// Reverse-plan the settling sequence from the current
    /// orientation. Idempotent: resolving twice returns the
    /// same plan.
    @discardableResult
    mutating func resolve() -> Resolved {
        if let resolved { return resolved }
        let plan = DiceRoll.plan(from: orientation, targetFace: targetFace,
                                 directionA: directionA, leftFirst: leftFirst)
        resolved = plan
        return plan
    }

    /// Pure planning core, exhaustively tested over all
    /// 24 start orientations x 6 target faces.
    static func plan(from start: DiceOrientation, targetFace: Int,
                     directionA: Bool, leftFirst: Bool = true) -> Resolved {
        let target = min(6, max(1, targetFace))
        if start.inVerticalCycle(target) {
            let cycle = start.verticalSequence(directionA: directionA)
            // Roll vertically until the target is on top for
            // the settled orientation.
            var final = start
            let step: DiceMove = directionA ? .up : .down
            while final.top != target { final = final.rolled(step) }
            return Resolved(faces: cycle,
                            targetIndex: cycle.firstIndex(of: target) ?? 0,
                            finalOrientation: final)
        }
        // Target is a side face: first settling step rolls
        // sideways onto it, then vertical rolling continues.
        // Sequence: [current top] + vertical cycle of the
        // post-sideways orientation + its first 3 faces, so
        // the wrap transition is also an adjacent roll and
        // the target lands at index 5.
        let side = start.sideMove(toTop: target) ?? (leftFirst ? .left : .right)
        let post = start.rolled(side)
        let cycle = post.verticalSequence(directionA: directionA)
        let faces = [start.top] + cycle + Array(cycle.prefix(3))
        return Resolved(faces: faces, targetIndex: 5,
                        finalOrientation: post)
    }
}
