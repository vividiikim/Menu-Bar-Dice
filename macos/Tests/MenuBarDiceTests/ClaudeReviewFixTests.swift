import XCTest
@testable import MenuBarDice

/// Regression tests for the Claude review findings 7-16
/// (flash boundary timing lives in EngineTests /
/// CoreDepthTests). Baked values are unchanged throughout:
/// Flash 0.070/0.050/0.10, shake 1.4/1.8pt, pulse
/// 0.5/2.30/0.12/0.45, speed defaults 0.80/0.35/0.90.
final class ClaudeReviewFixTests: XCTestCase {
    let tuning = Tuning()

    private func makeEngine(mode: GameMode = .yesNo,
                            randomness: RollRandomness? = nil) -> RollEngine {
        let fixed = randomness ?? RollRandomness(
            bool: { true },
            intInRange: { $0.lowerBound },
            intBelow: { _ in 0 },
            doubleInRange: { $0.lowerBound },
            doubleBelow: { _ in 0 })
        return RollEngine(tuning: tuning, mode: mode, randomness: fixed, now: 0)
    }

    private func runToSettled(_ engine: inout RollEngine,
                              from start: Double,
                              budget: Double = 30) -> Double? {
        var now = start
        while now < start + budget {
            now += 1.0 / 60.0
            if engine.tick(now: now).events.contains(.settled) { return now }
        }
        return nil
    }

    // 8. Exactly 300/700 ms classify on the boundary, even
    // when Double subtraction lands a hair above it.
    func testClickBoundariesExact300And700() {
        var engine = ClickEngine(tuning: tuning, startTime: 1.0)
        // 1.3 - 1.0 == 0.30000000000000004 in Double.
        let fast = engine.click(at: 1.3)
        XCTAssertFalse(fast.penaltyApplied)
        XCTAssertEqual(engine.count, 1) // fast click counted
        XCTAssertTrue(engine.chainActive)
        // Exactly 700 ms later: stumble boundary, penalty.
        let stumble = engine.click(at: 2.0)
        XCTAssertTrue(stumble.penaltyApplied)
        XCTAssertEqual(engine.count, -1) // 1 - penaltyStage1 (2)
        XCTAssertEqual(ClickClassification.kind(
            interval: 1.3 - 1.0, chainActive: true, stage: 1,
            tuning: tuning), .fast)
        XCTAssertEqual(ClickClassification.kind(
            interval: 0.7, chainActive: true, stage: 1,
            tuning: tuning), .stumble)
        XCTAssertEqual(ClickClassification.kind(
            interval: 0.701, chainActive: true, stage: 1,
            tuning: tuning), .broken)
    }

    // 9. A 4 s frame freeze during deceleration pauses the
    // animation instead of skipping to the result.
    func testFrameStallPausesDeceleration() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        while engine.state == .rolling, now < 3 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
        }
        XCTAssertEqual(engine.state, .decelerating)
        let logicalBefore = engine.tracks[0].logical
        now += 4.0 // UI freeze: one tick 4 s later
        let outcome = engine.tick(now: now)
        XCTAssertEqual(engine.state, .decelerating) // not skipped
        XCTAssertFalse(outcome.events.contains(.settled))
        XCTAssertEqual(engine.pausedDuration, 3.9, accuracy: 1e-9)
        // Only dtCap (0.1 s) of animation advanced.
        XCTAssertLessThan(engine.tracks[0].logical - logicalBefore, 1.0)
        // Resuming ticks settle on the predetermined result.
        XCTAssertNotNil(runToSettled(&engine, from: now))
        XCTAssertEqual(engine.displaySymbols, ["Y"])
    }

    // 10. The FPS ceiling binds the actual speed from roll
    // start and every frame; long frames lower measuredFPS.
    func testSpeedCapAppliesToActualSpeedAndLongFramesCount() {
        var slow = tuning
        slow.baseSpeed = 30
        var engine = RollEngine(tuning: slow, mode: .yesNo, now: 0)
        engine.measuredFPS = 10 // cap = 8 cells/sec
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        XCTAssertEqual(engine.currentSpeed, 8, accuracy: 1e-9)
        // A 250 ms frame is a low-FPS sample, not excluded.
        let fpsBefore = engine.measuredFPS
        _ = engine.tick(now: 0.25)
        XCTAssertLessThan(engine.measuredFPS, fpsBefore)
        XCTAssertLessThanOrEqual(
            engine.currentSpeed,
            ClickEngine.speedCap(tuning: engine.tuning,
                                 measuredFPS: engine.measuredFPS) + 1e-9)
        // Sustained 250 ms frames drive the estimate to ~4.
        var now = 0.25
        for _ in 0..<60 {
            now += 0.25
            _ = engine.tick(now: now)
            XCTAssertLessThanOrEqual(
                engine.currentSpeed,
                ClickEngine.speedCap(tuning: engine.tuning,
                                     measuredFPS: engine.measuredFPS) + 1e-9)
        }
        XCTAssertLessThan(engine.measuredFPS, 5)
    }

    // 11. Mid-roll slider changes do not mix into the roll;
    // they apply from the next roll.
    func testMidRollTuningChangeUsesSnapshot() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        XCTAssertEqual(engine.currentSpeed, 8, accuracy: 1e-9)
        var changed = tuning
        changed.baseSpeed = 30
        engine.tuning = changed // App refresh during the roll
        XCTAssertEqual(engine.pendingTuning.baseSpeed, 30)
        XCTAssertEqual(engine.tuning.baseSpeed, 8) // snapshot
        XCTAssertEqual(engine.clickEngine?.tuning.baseSpeed, 8)
        var now = 0.0
        for _ in 0..<30 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
        }
        XCTAssertLessThan(engine.currentSpeed, 9) // still stage-1 ~8
        let settledAt = runToSettled(&engine, from: now)
        XCTAssertNotNil(settledAt)
        // Through the settled reaction the snapshot holds;
        // after idle the new tuning is live.
        var t = settledAt ?? now
        while engine.state == .settled, t < (settledAt ?? now) + 2 {
            t += 1.0 / 60.0
            _ = engine.tick(now: t)
        }
        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.tuning.baseSpeed, 30)
        _ = engine.click(now: t + 0.1, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        XCTAssertEqual(engine.currentSpeed, 30, accuracy: 1e-9)
    }

    // 12. Stored dice orientation follows the laps actually
    // travelled, including the side-face sequence wrap.
    func testDiceOrientationAfterActualSteps() {
        var roll = DiceRoll(initial: DiceOrientation(top: 1, front: 2),
                            targetFace: 4, directionA: true, leftFirst: true)
        let plan = roll.resolve()
        XCTAssertEqual(plan.faces, [1, 4, 2, 3, 5, 4, 2, 3])
        XCTAssertEqual(roll.orientation(afterSteps: 0),
                       DiceOrientation(top: 1, front: 2))
        XCTAssertEqual(roll.orientation(afterSteps: 5),
                       DiceOrientation(top: 4, front: 2))
        // 13 steps (5 + one lap): front is 5, not the stored 2.
        XCTAssertEqual(roll.orientation(afterSteps: 13),
                       DiceOrientation(top: 4, front: 5))
        // Exhaustive: top always matches the sequence cell.
        for start in DiceOrientation.allOrientations {
            for target in 1...6 {
                for directionA in [true, false] {
                    var r = DiceRoll(initial: start, targetFace: target,
                                     directionA: directionA, leftFirst: true)
                    let p = r.resolve()
                    for steps in 0...40 {
                        XCTAssertEqual(
                            r.orientation(afterSteps: steps).top,
                            p.faces[steps % p.faces.count],
                            "start \(start) target \(target) steps \(steps)")
                    }
                }
            }
        }
    }

    // 13. A finished stage-2 flash that no render cleared
    // must not suppress the penalty blink.
    func testPenaltyBlinkAfterFinishedFlashWithoutRender() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        for _ in 1...13 { // stage 2 at count 13, flash starts
            now += 0.1
            _ = engine.click(now: now, auto: false,
                             requestedMode: .yesNo, digitRange: 0...99)
        }
        XCTAssertEqual(engine.clickEngine?.stage, 2)
        XCTAssertNotNil(engine.stageInvertStart)
        // No effectFrame/render in between: the 0.24 s flash
        // finishes unobserved, then a stumble (0.5 s) lands.
        now += 0.5
        _ = engine.click(now: now, auto: false,
                         requestedMode: .yesNo, digitRange: 0...99)
        XCTAssertEqual(engine.clickEngine?.count, 3) // 13 - 10
        XCTAssertNil(engine.stageInvertStart)
        XCTAssertEqual(engine.blinkStart, now)
    }

    // 14. A display jump records its time, so the next
    // final-segment cell still gets its minimum display time.
    func testDisplayJumpRecordsAdvanceTime() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        engine.tracks[0].logical = 10
        engine.tracks[0].displayCell = 0
        engine.advanceDisplay(0, now: 5, finalSegment: false)
        XCTAssertEqual(engine.tracks[0].displayCell, 10) // jumped
        XCTAssertEqual(engine.lastDisplayAdvance[0], 5, accuracy: 1e-9)
        engine.tracks[0].logical = 11
        engine.advanceDisplay(0, now: 5.01, finalSegment: true)
        XCTAssertEqual(engine.tracks[0].displayCell, 10) // too soon
        engine.advanceDisplay(0, now: 5.02, finalSegment: true)
        XCTAssertEqual(engine.tracks[0].displayCell, 11)
    }

    // 15. Low-speed plans report the real time ratio and
    // distinguish fallback success from a general candidate.
    func testLowSpeedPlanReportsRealRatio() {
        let plan = DecelPlanner.plan(tuning: tuning, v0: 0.5,
                                     targetTime: 3.5, cells: 10,
                                     distanceToTarget: 5, nearMiss: .exact)
        XCTAssertEqual(plan.duration, 1.75, accuracy: 1e-9)
        XCTAssertEqual(plan.timeRatio, 0.5, accuracy: 1e-9)
        XCTAssertFalse(plan.withinTimeRatio) // 0.5 < tRatioMin 0.7
        XCTAssertFalse(plan.candidateExists)
        XCTAssertTrue(plan.usedLowSpeedFallback)
        let inRange = DecelPlanner.plan(tuning: tuning, v0: 0.5,
                                        targetTime: 3.5, cells: 10,
                                        distanceToTarget: 9, nearMiss: .exact)
        XCTAssertEqual(inRange.timeRatio, 0.9, accuracy: 1e-9)
        XCTAssertTrue(inRange.withinTimeRatio)
        XCTAssertFalse(inRange.candidateExists)
        XCTAssertTrue(inRange.usedLowSpeedFallback)
    }

    // 16. Fixed injected randomness reproduces the result
    // draw itself, without resultOverride.
    func testInjectedRandomnessDrawsResult() {
        let fixed = RollRandomness(
            bool: { false },
            intInRange: { $0.upperBound },
            intBelow: { _ in 0 },
            doubleInRange: { $0.lowerBound },
            doubleBelow: { _ in 0 })
        var dice = makeEngine(mode: .dice, randomness: fixed)
        _ = dice.click(now: 0, auto: false, requestedMode: .dice,
                       digitRange: 0...99)
        XCTAssertEqual(dice.result, .dice(6))
        var digits = makeEngine(mode: .digits, randomness: fixed)
        _ = digits.click(now: 0, auto: false, requestedMode: .digits,
                         digitRange: 0...99)
        XCTAssertEqual(digits.result, .digits(99))
        var yesNo = makeEngine(mode: .yesNo, randomness: fixed)
        _ = yesNo.click(now: 0, auto: false, requestedMode: .yesNo,
                        digitRange: 0...99)
        XCTAssertEqual(yesNo.result, .yesNo(false))
    }
}
