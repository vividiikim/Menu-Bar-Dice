import Foundation

// MARK: - Dice orientation (spec §2)

struct DiceOrientation: Equatable {
    var top: Int
    var front: Int
    var bottom: Int { 7 - top }
    var back: Int { 7 - front }
    var right: Int { DiceOrientation.rightFace(top: top, front: front) }
    var left: Int { 7 - right }

    static func rightFace(top: Int, front: Int) -> Int {
        // Cross product on cube axes: assign each face a unit vector for a canonical die
        // (1 top, 2 front, 3 right; opposites sum to 7), then rotate.
        func vec(_ face: Int) -> (Int, Int, Int) {
            switch face {
            case 1: return (0, 1, 0); case 6: return (0, -1, 0)
            case 2: return (0, 0, 1); case 5: return (0, 0, -1)
            case 3: return (1, 0, 0); default: return (-1, 0, 0) // 4
            }
        }
        func face(_ v: (Int, Int, Int)) -> Int {
            for f in 1...6 where vec(f) == v { return f }
            return 1
        }
        let t = vec(top), f = vec(front)
        // right = front × top (right-handed: x = z × y ... verified on canonical die:
        // front (0,0,1) × top (0,1,0) = (-1,0,0) is left, so right = top × front)
        let r = (t.1 * f.2 - t.2 * f.1, t.2 * f.0 - t.0 * f.2, t.0 * f.1 - t.1 * f.0)
        return face(r)
    }

    mutating func rollUp() { let t = top; top = front; front = 7 - t }       // toward viewer-top
    mutating func rollDown() { let t = top; top = 7 - front; front = t }
    mutating func rollRight() { top = left }
    mutating func rollLeft() { top = right }

    /// Faces cycled by vertical rolling, in rollUp order starting at top.
    var verticalCycle: [Int] { [top, front, bottom, back] }

    /// Ensure target is in the vertical cycle; rotate once sideways if needed (spec §2).
    mutating func prepareVertical(target: Int) {
        if !verticalCycle.contains(target) { rollRight() }
    }

    static var allOrientations: [DiceOrientation] {
        var out: [DiceOrientation] = []
        for top in 1...6 {
            for front in 1...6 where front != top && front != 7 - top {
                out.append(DiceOrientation(top: top, front: front))
            }
        }
        return out
    }
}
