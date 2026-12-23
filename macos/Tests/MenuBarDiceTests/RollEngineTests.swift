import XCTest
@testable import MenuBarDice

/// Whole-roll scenarios against the Core RollEngine: click
/// chain, stage transitions, penalty deceleration, exact /
/// near-miss landings, settled reaction, and effect timing.
/// Randomness is injected, so every scenario replays exactly
/// against the baked values (entry speed 8/12.8/22.4,
/// Flash
/// 0.070/0.050/0.10, shake 1.4/1.8pt from count 27/60,
/// pulse settle 0.5 / curve 2.30 / duration 0.12 / gap 0.45).
final class RollEngineTests: XCTestCase {
    let tuning = Tuning()

    /// Deterministic randomness: bools true, ints at the low
    /// end, doubles at the low end (near-miss exact, reaction
    /// none, decel target time = decelTimeMin). Individual
    /// tests override the one draw they exercise.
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

    /// Tick at 60 Hz from `start` until settled or the budget
    /// runs out; returns every event seen and the settle time.
    private func runToSettled(_ engine: inout RollEngine,
                              from start: Double,
                              budget: Double = 30) -> (events: [RollEngineEvent], settledAt: Double?) {
        var events: [RollEngineEvent] = []
        var now = start
        while now < start + budget {
            now += 1.0 / 60.0
            let outcome = engine.tick(now: now)
            events.append(contentsOf: outcome.events)
            if outcome.events.contains(.settled) {
                return (events, now)
            }
        }
        return (events, nil)
    }

    // MARK: Single-click roll lifecycle

    func testSingleClickRollSettlesOnPredeterminedResult() {
        var engine = makeEngine()
        let events = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                                  digitRange: 0...99, resultOverride: .yesNo(true))
        XCTAssertEqual(events, [.rollStarted])
        XCTAssertEqual(engine.state, .rolling)
        XCTAssertEqual(engine.result, .yesNo(true))
        XCTAssertEqual(engine.currentSpeed, 8, accuracy: 1e-9) // stage 1 speed

        let run = runToSettled(&engine, from: 0)
        XCTAssertNotNil(run.settledAt)
        XCTAssertEqual(run.events.filter { $0 == .settled }.count, 1)
        XCTAssertEqual(engine.state, .settled)
        XCTAssertEqual(engine.idleSymbols, ["Y"])
        XCTAssertEqual(engine.displaySymbols, ["Y"])
        XCTAssertEqual(engine.reaction, .none) // injected draw 0
        XCTAssertEqual(engine.reactionDuration, 0.12, accuracy: 1e-9)

        // Reaction ends -> idle, result stays fixed on screen.
        // Tick through it at 60 Hz: one long jump is paused
        // time now, not skipped animation.
        var after = run.settledAt ?? 0
        var outcome = engine.tick(now: after + 1.0 / 60.0)
        while engine.state == .settled, after < (run.settledAt ?? 0) + 2 {
            after += 1.0 / 60.0
            outcome = engine.tick(now: after)
        }
        XCTAssertEqual(outcome.events, [.becameIdle])
        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.displaySymbols, ["Y"])
    }

    func testDecelerationWaitsForMinRollTime() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(false))
        // No more clicks: entry is max(rollStart + 2.0, lastClick + 1.0).
        var now = 0.0
        while now < 1.9 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
            XCTAssertEqual(engine.state, .rolling)
        }
        while engine.state == .rolling, now < 3 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
        }
        XCTAssertEqual(engine.state, .decelerating)
        XCTAssertGreaterThanOrEqual(now, 2.0)
        XCTAssertLessThan(now, 2.1)
    }

    func testClicksDuringDecelerationAreIgnored() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        while engine.state == .rolling, now < 3 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
        }
        XCTAssertEqual(engine.state, .decelerating)
        let lastClick = engine.lastClickTime
        let events = engine.click(now: now + 0.1, auto: false,
                                  requestedMode: .yesNo, digitRange: 0...99)
        XCTAssertEqual(events, [])
        XCTAssertEqual(engine.lastClickTime, lastClick)
        XCTAssertEqual(engine.state, .decelerating)
    }

    // MARK: Click chain / stages / shake latch

    func testFastClicksReachStage2AndStage3WithShakeLatch() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        // 0.1 s intervals are fast clicks: count +1 each.
        for click in 1...79 {
            now += 0.1
            _ = engine.click(now: now, auto: false,
                             requestedMode: .yesNo, digitRange: 0...99)
            if click == 13 {
                XCTAssertEqual(engine.clickEngine?.stage, 2)
                XCTAssertEqual(engine.clickEngine?.count, 13)
            }
            if click == 26 {
                XCTAssertEqual(engine.latchedShakeLevel, .none)
            }
            if click == 27 {
                XCTAssertEqual(engine.latchedShakeLevel, .horizontal) // 1.4pt
            }
            if click == 59 {
                XCTAssertEqual(engine.latchedShakeLevel, .horizontal)
            }
            if click == 60 {
                XCTAssertEqual(engine.latchedShakeLevel, .cardinal) // 1.8pt
            }
        }
        XCTAssertEqual(engine.clickEngine?.stage, 3)
        XCTAssertEqual(engine.clickEngine?.count, 79)
        XCTAssertEqual(engine.state, .rolling) // clicks alone never settle
    }

    func testStageSpeedsApproach12_8And22_4() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        for _ in 1...13 {
            now += 0.1
            _ = engine.click(now: now, auto: false,
                             requestedMode: .yesNo, digitRange: 0...99)
            _ = engine.tick(now: now)
        }
        XCTAssertEqual(engine.clickEngine?.stage, 2)
        // Speed smooths toward the stage-2 entry speed 12.8.
        for _ in 0..<60 {
            now += 1.0 / 60.0
            _ = engine.tick(now: now)
        }
        XCTAssertGreaterThan(engine.currentSpeed, 12)
        XCTAssertLessThan(engine.currentSpeed, 13.5)
    }

    func testPenaltyClicksDropCountAndForceDeceleration() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        // Build a chain: two fast clicks -> count 2.
        _ = engine.click(now: 0.1, auto: false, requestedMode: .yesNo, digitRange: 0...99)
        _ = engine.click(now: 0.2, auto: false, requestedMode: .yesNo, digitRange: 0...99)
        XCTAssertEqual(engine.clickEngine?.count, 2)
        // Stumble (0.5 s, inside tBreak): stage-1 penalty -2 -> count 0,
        // at the decel floor, so penalty deceleration begins at once.
        _ = engine.click(now: 0.7, auto: false, requestedMode: .yesNo, digitRange: 0...99)
        XCTAssertEqual(engine.clickEngine?.count, 0)
        XCTAssertEqual(engine.state, .decelerating)
        let run = runToSettled(&engine, from: 0.7)
        XCTAssertNotNil(run.settledAt)
        XCTAssertEqual(engine.displaySymbols, ["Y"]) // result never changed
    }

    func testStage3InversionHoldsAndReleasesWithShake() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        for _ in 1...79 {
            now += 0.1
            _ = engine.click(now: now, auto: false,
                             requestedMode: .yesNo, digitRange: 0...99)
        }
        XCTAssertEqual(engine.clickEngine?.stage, 3)
        // While clicking continues: held inversion, cardinal shake.
        let held = engine.effectFrame(now: now + 0.05, reduceMotion: false)
        XCTAssertEqual(held.inverted, true)
        XCTAssertTrue(abs(held.shakeOffsetX) == 0.9 || abs(held.shakeOffsetY) == 0.9)
        // Long after clicks stop (past the 0.10 s release + adaptive
        // extension): inversion and shake are off together.
        let released = engine.effectFrame(now: now + 1.0, reduceMotion: false)
        XCTAssertNil(released.inverted)
        XCTAssertEqual(released.shakeOffsetX, 0)
        XCTAssertEqual(released.shakeOffsetY, 0)
    }

    func testStage2FlashTiming() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        var now = 0.0
        for _ in 1...13 {
            now += 0.1
            _ = engine.click(now: now, auto: false,
                             requestedMode: .yesNo, digitRange: 0...99)
        }
        XCTAssertEqual(engine.clickEngine?.stage, 2)
        // Flash on 0.070 / off 0.050, twice, from the stage-up click.
        XCTAssertEqual(engine.effectFrame(now: now + 0.03, reduceMotion: false).inverted, true)
        XCTAssertEqual(engine.effectFrame(now: now + 0.09, reduceMotion: false).inverted, false)
        XCTAssertEqual(engine.effectFrame(now: now + 0.15, reduceMotion: false).inverted, true)
        XCTAssertNil(engine.effectFrame(now: now + 0.30, reduceMotion: false).inverted)
    }

    // MARK: Landings (exact / near-miss / digits / dice)

    func testNearMissShortAndOverStillLandOnResult() {
        // Weighted pick: exact 0.6, short 0.2, over 0.2 of total 1.0.
        for (draw, label) in [(0.7, "short"), (0.9, "over")] {
            var engine = makeEngine(randomness: RollRandomness(
                bool: { true },
                intInRange: { $0.lowerBound },
                intBelow: { _ in 0 },
                doubleInRange: { $0.lowerBound },
                doubleBelow: { _ in draw }))
            _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                             digitRange: 0...99, resultOverride: .yesNo(false))
            let run = runToSettled(&engine, from: 0)
            XCTAssertNotNil(run.settledAt, label)
            XCTAssertEqual(engine.displaySymbols, ["N"], label)
            XCTAssertEqual(engine.tracks.first?.done, true, label)
        }
    }

    func testDigitsRollLandsOnBothReels() {
        var engine = makeEngine(mode: .digits)
        _ = engine.click(now: 0, auto: false, requestedMode: .digits,
                         digitRange: 0...99, resultOverride: .digits(42))
        XCTAssertEqual(engine.tracks.count, 2)
        let run = runToSettled(&engine, from: 0)
        XCTAssertNotNil(run.settledAt)
        XCTAssertEqual(engine.idleSymbols, ["4", "2"])
        XCTAssertEqual(engine.displaySymbols, ["4", "2"])
        XCTAssertTrue(engine.tracks.allSatisfy { $0.done })
    }

    func testDiceRollTumblesThenLandsOnFace() {
        var engine = makeEngine(mode: .dice)
        _ = engine.click(now: 0, auto: false, requestedMode: .dice,
                         digitRange: 0...99, resultOverride: .dice(6))
        XCTAssertTrue(engine.diceTumbling)
        let run = runToSettled(&engine, from: 0)
        XCTAssertNotNil(run.settledAt)
        XCTAssertFalse(engine.diceTumbling)
        XCTAssertEqual(engine.idleSymbols, ["D6"])
        XCTAssertEqual(engine.displaySymbols, ["D6"])
    }

    func testEveryModeSettlesOnItsResult() {
        let cases: [(GameMode, RollResult, [String])] = [
            (.dice, .dice(3), ["D3"]),
            (.ox, .ox(false), ["X"]),
            (.yesNo, .yesNo(true), ["Y"]),
            (.upDown, .upDown(false), ["DOWN"]),
            (.leftRight, .leftRight(true), ["RIGHT"]),
            (.digits, .digits(7), ["0", "7"]),
        ]
        for (mode, result, symbols) in cases {
            var engine = makeEngine(mode: mode)
            _ = engine.click(now: 0, auto: false, requestedMode: mode,
                             digitRange: 0...99, resultOverride: result)
            let run = runToSettled(&engine, from: 0)
            XCTAssertNotNil(run.settledAt, "\(mode)")
            XCTAssertEqual(engine.displaySymbols, symbols, "\(mode)")
        }
    }

    // MARK: Mode change / digit range / idle tick

    func testModeChangeCancelsRollAndSameModeIsNoOp() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        _ = engine.tick(now: 0.5)
        XCTAssertEqual(engine.state, .rolling)
        XCTAssertFalse(engine.cancelForModeChange(to: .yesNo, digitRange: 0...99))
        XCTAssertEqual(engine.state, .rolling) // untouched
        XCTAssertTrue(engine.cancelForModeChange(to: .dice, digitRange: 0...99))
        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.activeMode, .dice)
        XCTAssertNil(engine.result)
        XCTAssertEqual(engine.displaySymbols, ["D1"]) // injected idle draw
    }

    func testDigitRangeFixOnlyReplacesOutOfRange() {
        var engine = makeEngine(mode: .digits)
        _ = engine.click(now: 0, auto: false, requestedMode: .digits,
                         digitRange: 0...99, resultOverride: .digits(42))
        let run = runToSettled(&engine, from: 0)
        var idleAt = run.settledAt ?? 0
        while engine.state == .settled, idleAt < (run.settledAt ?? 0) + 2 {
            idleAt += 1.0 / 60.0
            _ = engine.tick(now: idleAt)
        }
        XCTAssertEqual(engine.state, .idle)
        XCTAssertFalse(engine.fixDigitRangeIfNeeded(digitRange: 0...99))
        XCTAssertEqual(engine.displaySymbols, ["4", "2"]) // in range: fixed
        XCTAssertTrue(engine.fixDigitRangeIfNeeded(digitRange: 50...99))
        XCTAssertEqual(engine.displaySymbols, ["5", "0"]) // injected low draw
    }

    func testIdleTickAsksToStopTimer() {
        var engine = makeEngine()
        let outcome = engine.tick(now: 1.0)
        XCTAssertEqual(outcome.events, [.idleTimerStop])
        XCTAssertTrue(outcome.shouldRender)
        // A zero/negative dt tick renders nothing, as before.
        let stalled = engine.tick(now: 1.0)
        XCTAssertEqual(stalled.events, [])
        XCTAssertFalse(stalled.shouldRender)
    }

    func testReactionPulseWindow() {
        var engine = makeEngine()
        _ = engine.click(now: 0, auto: false, requestedMode: .yesNo,
                         digitRange: 0...99, resultOverride: .yesNo(true))
        XCTAssertEqual(engine.reactionPulseValue(now: 0.5), 0) // rolling
        _ = runToSettled(&engine, from: 0)
        // Pulse duration 0.12: peak at the midpoint, 0 after.
        XCTAssertEqual(engine.reactionPulseValue(now: engine.settledAt + 0.06),
                       1, accuracy: 1e-9)
        XCTAssertEqual(engine.reactionPulseValue(now: engine.settledAt + 0.20), 0)
    }
}
