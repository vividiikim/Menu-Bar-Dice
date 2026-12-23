import XCTest
@testable import MenuBarDice

/// Dice 3D roll: orientation tracking while tumbling and
/// reverse-planned settling onto the predetermined result.
/// The exhaustive case is all 24 start orientations x all
/// 6 target faces (144 cases, each in both vertical
/// directions): the settling sequence must start on the
/// face already shown, move only between adjacent faces
/// (including the wrap), and land exactly on the target.
final class DiceRollTests: XCTestCase {

    func testResolveExhaustive24OrientationsTimes6Targets() {
        XCTAssertEqual(DiceOrientation.allOrientations.count, 24)
        var cases = 0
        var sideCases = 0
        for start in DiceOrientation.allOrientations {
            for target in 1...6 {
                for directionA in [true, false] {
                    cases += 1
                    let plan = DiceRoll.plan(from: start, targetFace: target,
                                             directionA: directionA)
                    if plan.faces.count == 8 { sideCases += 1 }
                    // No jump at deceleration entry.
                    XCTAssertEqual(plan.faces.first, start.top,
                                   "\(start) -> \(target) A=\(directionA)")
                    // Exact landing on the predetermined result.
                    XCTAssertTrue(plan.faces.indices.contains(plan.targetIndex))
                    XCTAssertEqual(plan.faces[plan.targetIndex], target,
                                   "\(start) -> \(target) A=\(directionA)")
                    XCTAssertEqual(plan.finalOrientation.top, target)
                    // Side targets settle in 8 cells with the
                    // target at index 5; vertical-cycle targets
                    // in the 4-face cycle.
                    if start.inVerticalCycle(target) {
                        XCTAssertEqual(plan.faces.count, 4)
                        XCTAssertEqual(Set(plan.faces), Set(start.verticalCycle))
                    } else {
                        XCTAssertEqual(plan.faces.count, 8)
                        XCTAssertEqual(plan.targetIndex, 5)
                    }
                    // Every step (including wrap) is a physical
                    // roll: adjacent faces only, never the same
                    // face, never the opposite face.
                    for i in plan.faces.indices {
                        let a = plan.faces[i]
                        let b = plan.faces[(i + 1) % plan.faces.count]
                        XCTAssertNotEqual(a, b, "\(plan.faces)")
                        XCTAssertNotEqual(a + b, 7, "\(plan.faces)")
                    }
                }
            }
        }
        XCTAssertEqual(cases, 288) // 144 start x target, both directions
        XCTAssertEqual(sideCases, 96)
    }

    func testTumbleStepsAreAdjacentAndResolveIsIdempotent() {
        var roll = DiceRoll(initial: DiceOrientation(top: 1, front: 2),
                            targetFace: 4, directionA: true, leftFirst: true)
        // Deterministic direction cycle through all 4 moves.
        var draw = 0
        var previous = roll.topFace
        for _ in 0..<200 {
            roll.rollRandom(intBelow: { _ in defer { draw += 1 }; return draw % 4 })
            XCTAssertNotEqual(roll.topFace, previous)
            XCTAssertNotEqual(roll.topFace + previous, 7)
            XCTAssertEqual(roll.orientation.top + roll.orientation.bottom, 7)
            XCTAssertEqual(roll.orientation.front + roll.orientation.back, 7)
            XCTAssertEqual(roll.orientation.left + roll.orientation.right, 7)
            previous = roll.topFace
        }
        XCTAssertEqual(roll.movesApplied, 200)
        let first = roll.resolve()
        XCTAssertEqual(first.faces.first, roll.topFace)
        XCTAssertEqual(first.faces[first.targetIndex], 4)
        XCTAssertEqual(roll.resolve(), first) // idempotent
    }

    func testEngineDiceSettlingSequenceLandsOnPredeterminedFace() {
        // Every target face, through the whole engine: the
        // deceleration sequence's target cell is the result,
        // and the settled display is that face.
        for face in 1...6 {
            let fixed = RollRandomness(
                bool: { true },
                intInRange: { $0.lowerBound },
                intBelow: { _ in 0 },
                doubleInRange: { $0.lowerBound },
                doubleBelow: { _ in 0 })
            var engine = RollEngine(tuning: Tuning(), mode: .dice,
                                    randomness: fixed, now: 0)
            _ = engine.click(now: 0, auto: false, requestedMode: .dice,
                             digitRange: 0...99, resultOverride: .dice(face))
            XCTAssertNotNil(engine.diceRoll)
            XCTAssertEqual(engine.diceRoll?.targetFace, face)
            var now = 0.0
            var sawDeceleration = false
            while now < 30 {
                now += 1.0 / 60.0
                let outcome = engine.tick(now: now)
                if engine.state == .decelerating, !sawDeceleration {
                    sawDeceleration = true
                    guard let plan = engine.diceRoll?.resolved else {
                        XCTFail("no resolved plan, face \(face)")
                        continue
                    }
                    XCTAssertEqual(plan.faces[plan.targetIndex], face)
                    XCTAssertEqual(engine.sequences.first?.count, plan.faces.count)
                    XCTAssertEqual(engine.tracks.first?.targetIndex, plan.targetIndex)
                    XCTAssertEqual(engine.tracks.first?.cells, plan.faces.count)
                }
                if outcome.events.contains(.settled) { break }
            }
            XCTAssertTrue(sawDeceleration, "face \(face)")
            XCTAssertEqual(engine.state, .settled, "face \(face)")
            XCTAssertEqual(engine.displaySymbols, ["D\(face)"])
            XCTAssertEqual(engine.diceOrientation.top, face)
        }
    }
}
