import XCTest
@testable import MenuBarDice

/// Deeper Core coverage in the spirit of the Claude build's
/// stage tests, rewritten against this app's baked values:
/// entry speed 8/12.8/22.4, Flash 0.070/0.050/0.10,
/// shake 1.4/1.8pt,
/// pulse settle 0.5 / curve 2.30 / duration 0.12 / gap 0.45.
final class CoreDepthTests: XCTestCase {
    let tuning = Tuning()

    func testModeOrderAndEntitlements() {
        XCTAssertEqual(GameMode.allCases, [.dice, .ox, .yesNo, .upDown, .leftRight, .digits])
        for mode in GameMode.allCases {
            XCTAssertTrue(Entitlements.isAvailable(mode))
            XCTAssertEqual(Entitlements.resolved(mode), mode)
        }
    }

    func testBakedFeelValues() {
        XCTAssertEqual(tuning.baseSpeed, 8)
        XCTAssertEqual(tuning.stage2Multiplier, 2.0)
        XCTAssertEqual(tuning.stage3Multiplier, 3.5)
        XCTAssertEqual(tuning.invertOnTime, 0.070, accuracy: 1e-9)
        XCTAssertEqual(tuning.invertOffTime, 0.050, accuracy: 1e-9)
        XCTAssertEqual(tuning.flashReleaseHold, 0.10, accuracy: 1e-9)
        XCTAssertEqual(tuning.finalSymbolHold, 0.5, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionCurveExponent, 2.30, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionDuration, 0.12, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionPulseGap, 0.45, accuracy: 1e-9)
        XCTAssertEqual(tuning.stage2Threshold, 13)
        XCTAssertEqual(tuning.stage3Threshold, 79)
    }

    func testStageSpeedsAre8_12_8_22_4() {
        let s1 = ClickEngine(tuning: tuning, count: 0, stage: 1, startTime: 0)
        let s2 = ClickEngine(tuning: tuning, count: 13, stage: 2, startTime: 0)
        let s3 = ClickEngine(tuning: tuning, count: 79, stage: 3, startTime: 0)
        XCTAssertEqual(s1.targetSpeed(capScale: 1), 8, accuracy: 1e-9)
        XCTAssertEqual(s2.targetSpeed(capScale: 1), 12.8, accuracy: 1e-9)
        XCTAssertEqual(s3.targetSpeed(capScale: 1), 22.4, accuracy: 1e-9)
    }

    func testCapScaleGuards() {
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 0, modeMultiplier: 1), 1)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: .nan, modeMultiplier: 1), 1)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 60, modeMultiplier: 1), 1)
        XCTAssertLessThan(ClickEngine.capScale(tuning: tuning, measuredFPS: 20, modeMultiplier: 1), 1)
    }

    func testStage2PenaltyIsMinus10() {
        var engine = ClickEngine(tuning: tuning, count: 30, stage: 2, startTime: 0)
        _ = engine.click(at: 0.25)          // activate chain
        let event = engine.click(at: 0.75)  // 500ms: penalty zone
        XCTAssertTrue(event.penaltyApplied)
        XCTAssertEqual(engine.count, 21)    // 30 + 1 - 10
        XCTAssertEqual(engine.stage, 2)     // stage never decreases
    }

    func testProgressClamps() {
        let over = ClickEngine(tuning: tuning, count: 500, stage: 2, startTime: 0)
        XCTAssertEqual(over.progress, 1)
        let under = ClickEngine(tuning: tuning, count: -5, stage: 1, startTime: 0)
        XCTAssertEqual(under.progress, 0)
    }

    func testShakeThresholdCounts27And60() {
        func level(_ count: Int) -> ShakeLevel {
            StageEffect.shakeLevel(stage: 2, count: count, tuning: tuning,
                                   rolling: true, secondsSinceClick: 0, hold: 0.10)
        }
        XCTAssertEqual(level(26), .none)
        XCTAssertEqual(level(27), .horizontal)
        XCTAssertEqual(level(59), .horizontal)
        XCTAssertEqual(level(60), .cardinal)
        XCTAssertEqual(StageEffect.horizontalTravel, 1.4, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.cardinalTravel, 1.8, accuracy: 1e-9)
    }

    func testShakeOffsetsNeverDiagonal() {
        for step in 0..<40 {
            let t = Double(step) / 30.0
            let h = StageEffect.shakeOffset(at: t, level: .horizontal)
            XCTAssertEqual(abs(h.x), 0.7, accuracy: 1e-9)
            XCTAssertEqual(h.y, 0)
            let c = StageEffect.shakeOffset(at: t, level: .cardinal)
            XCTAssertTrue(c.x == 0 || c.y == 0)
            XCTAssertEqual(max(abs(c.x), abs(c.y)), 0.9, accuracy: 1e-9)
        }
        let none = StageEffect.shakeOffset(at: 1, level: .none)
        XCTAssertEqual(none.x, 0); XCTAssertEqual(none.y, 0)
    }

    func testFlashTimingStage2AndStage3Hold() {
        func inv(_ t: Double, continuous: Bool = false, rm: Bool = false) -> Bool? {
            StageInvertEffect.isInverted(elapsed: t, continuous: continuous,
                                         tuning: tuning, reduceMotion: rm)
        }
        XCTAssertEqual(inv(0), true)
        XCTAssertEqual(inv(0.069), true)
        XCTAssertEqual(inv(0.070), false)
        XCTAssertEqual(inv(0.119), false)  // just before 2nd flash
        XCTAssertEqual(inv(0.120), true)   // second flash (exact boundary)
        XCTAssertEqual(inv(0.121), true)   // just after
        XCTAssertEqual(inv(0.190), false)
        XCTAssertEqual(inv(0.239), false)  // just before finish
        XCTAssertNil(inv(0.240))           // (0.070+0.050)*2 finished
        XCTAssertNil(inv(0.241))           // just after finish
        XCTAssertEqual(inv(5, continuous: true), true)  // stage 3 holds
        XCTAssertEqual(inv(0, rm: true), true)          // Reduce Motion keeps flash
        XCTAssertNil(inv(-1))
    }

    func testFlashReleaseHoldAdaptation() {
        XCTAssertEqual(StageEffect.clickHold(lastInterval: nil, baseHold: 0.10), 0.10, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.05, baseHold: 0.10), 0.10, accuracy: 1e-9)
        let slow = StageEffect.clickHold(lastInterval: 0.30, baseHold: 0.10)
        XCTAssertGreaterThan(slow, 0.10)
        XCTAssertLessThanOrEqual(slow, 0.25)  // base + 0.15 cap
    }

    func testReactionTotalsAndProbabilities() {
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .none, tuning: tuning), 0.12, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .light, tuning: tuning), 0.69, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .strong, tuning: tuning), 1.26, accuracy: 1e-9)
        for stage in 1...3 {
            let p = ReactionPicker.probabilities(tuning: tuning, stage: stage)
            XCTAssertEqual(p.none + p.light + p.strong, 1, accuracy: 1e-9)
        }
        let s3 = ReactionPicker.probabilities(tuning: tuning, stage: 3)
        let s1 = ReactionPicker.probabilities(tuning: tuning, stage: 1)
        XCTAssertGreaterThan(s3.strong, s1.strong)
    }

    func testPulsePeakAndGap() {
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: tuning), 1, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.30, tuning: tuning), 0)  // rest gap
        XCTAssertEqual(ReactionPulse.value(elapsed: -1, tuning: tuning), 0)
    }

    func testDecelCurveFractionMonotonic() {
        var previous = -1.0
        for i in 0...20 {
            let f = DecelPlanner.curveFraction(t: Double(i) / 20 * 3.5, duration: 3.5, exponent: 2)
            XCTAssertGreaterThanOrEqual(f, previous)
            previous = f
        }
        XCTAssertEqual(DecelPlanner.curveFraction(t: 0, duration: 3.5, exponent: 2), 0)
        XCTAssertEqual(DecelPlanner.curveFraction(t: 3.5, duration: 3.5, exponent: 2), 1)
        XCTAssertEqual(DecelPlanner.curveFraction(t: 99, duration: 3.5, exponent: 2), 1)
    }

    func testNearMissZeroWeightsFallsBackExact() {
        var t = tuning
        t.nearMissExact = 0; t.nearMissShort = 0; t.nearMissOver = 0
        XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: t), .exact)
    }

    func testDecelLowSpeedStillLands() {
        for target in 0..<6 {
            let plan = DecelPlanner.plan(tuning: tuning, v0: 0.5, targetTime: 3.5,
                                         cells: 6, distanceToTarget: Double(target),
                                         nearMiss: .exact)
            XCTAssertEqual(Int(plan.distance.rounded()) % 6, target)
            XCTAssertGreaterThan(plan.duration, 0)
        }
    }

    func testDiceRollCyclesReturnAfterFour() {
        for start in DiceOrientation.allOrientations {
            var d = start
            for _ in 0..<4 { d.rollUp() }
            XCTAssertEqual(d, start)
            var e = start
            for _ in 0..<4 { e.rollDown() }
            XCTAssertEqual(e, start)
        }
    }

    func testDrawRangesAllModes() {
        for _ in 0..<500 {
            guard case .dice(let face) = RollResult.draw(mode: .dice) else { return XCTFail() }
            XCTAssertTrue((1...6).contains(face))
            guard case .digits(let value) = RollResult.draw(mode: .digits) else { return XCTFail() }
            XCTAssertTrue((0...99).contains(value))
        }
    }

    func testSevenSegmentSegmentCounts() {
        let expected = ["0": 6, "1": 2, "2": 5, "3": 5, "4": 4,
                        "5": 5, "6": 6, "7": 3, "8": 7, "9": 6]
        for (digit, count) in expected {
            XCTAssertEqual(SevenSegmentFont.segments[digit]?.count, count, digit)
        }
    }

    func testDicePipCounts() {
        for face in 1...6 {
            let pips = DotFont.diceGlyph(face).joined().filter { $0 == "1" }.count
            XCTAssertEqual(pips, face)
        }
    }

    func testTuningSanitizedFixesContradictionsOnly() {
        var t = tuning
        t.tFast = 0.9; t.tBreak = 0.1       // inverted pair
        t.baseSpeed = -3                     // out of range
        t.invertOnTime = 0.070               // baked value must pass through
        let s = t.sanitized()
        XCTAssertEqual(s.tFast, 0.300, accuracy: 1e-9)
        XCTAssertEqual(s.tBreak, 0.700, accuracy: 1e-9)
        XCTAssertEqual(s.baseSpeed, 8, accuracy: 1e-9)
        XCTAssertEqual(s.invertOnTime, 0.070, accuracy: 1e-9)
    }

    func testTuningRoundTripKeepsSchemaAndBakedFlash() throws {
        let data = try JSONEncoder().encode(tuning)
        let decoded = try JSONDecoder().decode(Tuning.self, from: data)
        XCTAssertEqual(decoded.schemaVersion, Tuning.currentSchemaVersion)
        XCTAssertEqual(decoded.invertOnTime, 0.070, accuracy: 1e-9)
        XCTAssertEqual(decoded.flashReleaseHold, 0.10, accuracy: 1e-9)
        XCTAssertEqual(decoded.baseSpeed, 8, accuracy: 1e-9)
    }

    func testRenderStateHashingForCache() {
        var a = RenderState(); a.symbols = ["D6"]
        var b = RenderState(); b.symbols = ["D6"]
        var c = RenderState(); c.symbols = ["D6"]; c.inverted = true
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}
