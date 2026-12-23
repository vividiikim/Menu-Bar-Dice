import XCTest
@testable import MenuBarDice

final class EngineTests: XCTestCase {
    let tuning = Tuning()

    private func run(count: Int, stage: Int, intervalsMs: [Double]) -> (counts: [Int], chains: [Bool], engine: ClickEngine) {
        var engine = ClickEngine(tuning: tuning, count: count, stage: stage, startTime: 0)
        // First interval is measured from a chain-start click: seed chain state by
        // treating the start as that click, except tests that inject count/stage
        // start with chain inactive per spec table.
        var now = 0.0
        var counts: [Int] = []
        var chains: [Bool] = []
        for ms in intervalsMs {
            now += ms / 1000
            _ = engine.click(at: now)
            counts.append(engine.count)
            chains.append(engine.chainActive)
        }
        return (counts, chains, engine)
    }

    func testChainBreakAndReactivate() {
        // Start click at t=0 is chain start; intervals then apply.
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        var counts: [Int] = []
        var chains: [Bool] = []
        for ms in [250.0, 250, 250, 800, 250, 250] {
            now += ms / 1000
            let event = engine.click(at: now)
            XCTAssertFalse(event.penaltyApplied)
            counts.append(engine.count); chains.append(engine.chainActive)
        }
        XCTAssertEqual(counts, [1, 2, 3, 3, 4, 5])
        XCTAssertEqual(chains, [true, true, true, false, true, true])
    }

    func testPenaltyDecel() {
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        var last = ClickEvent()
        for ms in [250.0, 250, 500] {
            now += ms / 1000
            last = engine.click(at: now)
        }
        XCTAssertEqual(engine.count, 0)
        XCTAssertTrue(last.penaltyDecel)
    }

    func testBoundaryValues() {
        let result = run(count: 5, stage: 1, intervalsMs: [300, 300, 301, 700, 701])
        XCTAssertEqual(result.counts, [6, 7, 5, 3, 3])
        XCTAssertEqual(result.chains, [true, true, true, true, false])
    }

    func testDecelAlwaysLandsOnTarget() {
        for n in [2, 4, 10] {
            for v0 in [3.0, 8, 16, 28] {
                for target in 0..<n {
                    for nearMiss in [NearMiss.exact, .short, .over] {
                        let r = Double(target)
                        let plan = DecelPlanner.plan(tuning: tuning, v0: v0, targetTime: 3.5,
                                                     cells: n, distanceToTarget: r, nearMiss: nearMiss)
                        let landed = Int(plan.distance.rounded()) % n
                        XCTAssertEqual(landed, target % n, "n=\(n) v0=\(v0) target=\(target)")
                        XCTAssertGreaterThan(plan.duration, 0)
                    }
                }
            }
        }
    }

    func testDecelLandingSnapsFloatingPointEpsilon() {
        // planStart + distance is a whole target cell by construction,
        // but floating point can leave it just below the integer;
        // floor() would then show the previous symbol and stall settling.
        let plan = DecelPlan(distance: 38.039696096992714,
                             curveDistance: 37.039696096992714,
                             duration: 3.5, exponent: 2, nearMiss: .short,
                             withinTimeRatio: true, candidateExists: true)
        let start = 7.960303903007282
        XCTAssertLessThan(start + plan.distance, 46) // the epsilon case itself
        XCTAssertEqual(DecelPlanner.finalLogical(planStartLogical: start, plan: plan), 46)
        XCTAssertEqual(DecelPlanner.curveEndLogical(planStartLogical: start, plan: plan), 45)
    }

    func testDiceReachability() {
        XCTAssertEqual(DiceOrientation.allOrientations.count, 24)
        for orientation in DiceOrientation.allOrientations {
            for target in 1...6 {
                var dice = orientation
                dice.prepareVertical(target: target)
                XCTAssertTrue(dice.verticalCycle.contains(target),
                              "\(orientation) -> \(target)")
                XCTAssertEqual(dice.top + dice.bottom, 7)
                XCTAssertEqual(dice.front + dice.back, 7)
                XCTAssertEqual(dice.left + dice.right, 7)
            }
        }
    }

    func testReactionPulseCounts() {
        XCTAssertEqual(Reaction.none.pulseCount, 1)
        XCTAssertEqual(Reaction.light.pulseCount, 2)
        XCTAssertEqual(Reaction.strong.pulseCount, 3)
    }

    func testDigitRangeDraw() {
        for _ in 0..<1000 {
            guard case .digits(let value) = RollResult.draw(mode: .digits, digitRange: 7...13) else {
                XCTFail("expected digits"); return
            }
            XCTAssertTrue((7...13).contains(value))
        }
    }

    func testOXDraw() {
        var sawO = false, sawX = false
        for _ in 0..<200 {
            guard case .ox(let isO) = RollResult.draw(mode: .ox) else {
                XCTFail("expected ox"); return
            }
            if isO { sawO = true } else { sawX = true }
        }
        XCTAssertTrue(sawO && sawX)
    }

    func testStageInvertTiming() {
        // Baked flash values: on 0.070 s, off 0.050 s.
        XCTAssertEqual(tuning.invertOnTime, 0.070, accuracy: 0.0001)
        XCTAssertEqual(tuning.invertOffTime, 0.050, accuracy: 0.0001)
        XCTAssertEqual(tuning.flashReleaseHold, 0.10, accuracy: 0.0001)
        // Stage 2: flashes invertCount (2) times, then finishes.
        // Cycle is 0.12 s: on [0, 0.07), off [0.07, 0.12), repeat.
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0, continuous: false, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.069, continuous: false, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.07, continuous: false, tuning: tuning, reduceMotion: false), false)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.119, continuous: false, tuning: tuning, reduceMotion: false), false)
        // Exact boundaries (0.070+0.050 is not exactly 0.120
        // in Double) plus just before / just after each one.
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.12 - 0.001, continuous: false, tuning: tuning, reduceMotion: false), false)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.12, continuous: false, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.12 + 0.001, continuous: false, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.20, continuous: false, tuning: tuning, reduceMotion: false), false)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.24 - 0.001, continuous: false, tuning: tuning, reduceMotion: false), false)
        XCTAssertNil(StageInvertEffect.isInverted(elapsed: 0.24, continuous: false, tuning: tuning, reduceMotion: false))
        XCTAssertNil(StageInvertEffect.isInverted(elapsed: 0.24 + 0.001, continuous: false, tuning: tuning, reduceMotion: false))
        XCTAssertNil(StageInvertEffect.isInverted(elapsed: 0.5, continuous: false, tuning: tuning, reduceMotion: false))
        // Stage 3: inversion is HELD statically while clicking
        // continues (dialed in 2026-12-21); it never flashes and
        // never finishes on its own. Release is the click-hold
        // cutoff in AppController (Flash release 0.10 s base).
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0, continuous: true, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 10.0, continuous: true, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 10.1, continuous: true, tuning: tuning, reduceMotion: false), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 100, continuous: true, tuning: tuning, reduceMotion: false), true)
        // Reduce Motion does NOT suppress the flash (explicit
        // user-requested game effect, same rule as the shake):
        // stage 2 still flashes twice and stage 3 stays held,
        // so the Flash on/off sliders stay live.
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0, continuous: false, tuning: tuning, reduceMotion: true), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 0.1, continuous: false, tuning: tuning, reduceMotion: true), false)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 100, continuous: true, tuning: tuning, reduceMotion: true), true)
        XCTAssertEqual(StageInvertEffect.isInverted(elapsed: 100.1, continuous: true, tuning: tuning, reduceMotion: true), true)
        // Flash release hold: base 0.10 s, adapts up to +0.15 s
        // with slower click pace, visual only.
        XCTAssertEqual(StageEffect.clickHold(lastInterval: nil, baseHold: 0.10), 0.10, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.05, baseHold: 0.10), 0.10, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.12, baseHold: 0.10), 0.216, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.30, baseHold: 0.10), 0.25, accuracy: 0.001)
    }

    func testStageEffectsVibrationAndFastCutoff() {
        // Shake levels: 20% of stage 2 -> 3 (count 27; 26 is
        // 13/66 = 19.7%) = left-right 1.4pt; past 70% (count 60;
        // 59 is 46/66 = 69.7%) = left-right/up-down 1.8pt.
        XCTAssertEqual(StageEffect.shakeLevel(
            stage: 2, count: 26, tuning: tuning, rolling: true, secondsSinceClick: 0.1), .none)
        XCTAssertEqual(StageEffect.shakeLevel(
            stage: 2, count: 27, tuning: tuning, rolling: true, secondsSinceClick: 0.1), .horizontal)
        XCTAssertEqual(StageEffect.shakeLevel(
            stage: 2, count: 59, tuning: tuning, rolling: true, secondsSinceClick: 0.1), .horizontal)
        XCTAssertEqual(StageEffect.shakeLevel(
            stage: 2, count: 60, tuning: tuning, rolling: true, secondsSinceClick: 0.1), .cardinal)
        XCTAssertTrue(StageEffect.vibrationActive(
            stage: 2, count: 27, tuning: tuning, rolling: true, secondsSinceClick: 0.1))
        XCTAssertFalse(StageEffect.vibrationActive(
            stage: 1, count: 12, tuning: tuning, rolling: true, secondsSinceClick: 0.1))
        // Persists beyond stage 3 while clicks keep coming.
        XCTAssertTrue(StageEffect.vibrationActive(
            stage: 3, count: 79, tuning: tuning, rolling: true, secondsSinceClick: 0.15))
        XCTAssertTrue(StageEffect.inversionActive(
            stage: 3, rolling: true, secondsSinceClick: 0.15))
        // Both vanish together shortly after clicking stops: the
        // hold adapts to click pace (1.8x, clamped 0.35...0.50 s)
        // so the shake never blinks off between clicks at any
        // count-building pace, and neither ever shows in decel.
        XCTAssertEqual(StageEffect.clickHoldTime, 0.35, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: nil), 0.35, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.10), 0.35, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.20), 0.36, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.25), 0.45, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.30), 0.50, accuracy: 0.001)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.90), 0.50, accuracy: 0.001)
        XCTAssertFalse(StageEffect.vibrationActive(
            stage: 3, count: 79, tuning: tuning, rolling: true, secondsSinceClick: 0.36))
        XCTAssertFalse(StageEffect.inversionActive(
            stage: 3, rolling: true, secondsSinceClick: 0.36))
        XCTAssertFalse(StageEffect.vibrationActive(
            stage: 3, count: 79, tuning: tuning, rolling: false, secondsSinceClick: 0))
        XCTAssertFalse(StageEffect.inversionActive(
            stage: 3, rolling: false, secondsSinceClick: 0))
        // Horizontal shake: 1.4pt total left-right travel
        // (+0.7 <-> -0.7, y always 0), square wave 30 steps/sec.
        var hSigns = Set<Double>()
        for t in stride(from: 0.0, through: 2.0, by: 1.0 / 60.0) {
            let offset = StageEffect.shakeOffset(at: t, level: .horizontal)
            XCTAssertEqual(abs(offset.x), 0.7, accuracy: 0.001)
            XCTAssertEqual(offset.y, 0, accuracy: 0.001)
            hSigns.insert(offset.x > 0 ? 1 : -1)
        }
        XCTAssertEqual(hSigns, [1, -1])
        XCTAssertEqual(StageEffect.horizontalTravel, 1.4, accuracy: 0.001)
        // Cardinal shake past 70%: 1.8pt total travel, rapidly
        // alternating left-right and up-down at 30 steps/sec:
        // (+0.9,0), (-0.9,0), (0,+0.9), (0,-0.9). No diagonal
        // step: exactly one axis is nonzero at every sample.
        let a = StageEffect.cardinalAmplitude
        XCTAssertEqual(a, 0.9, accuracy: 0.001)
        XCTAssertEqual(2 * a, 1.8, accuracy: 0.001)
        var directions = Set<String>()
        for t in stride(from: 0.0, through: 2.0, by: 1.0 / 60.0) {
            let offset = StageEffect.shakeOffset(at: t, level: .cardinal)
            XCTAssertTrue((abs(offset.x) == a && offset.y == 0)
                          || (offset.x == 0 && abs(offset.y) == a))
            directions.insert("\(offset.x),\(offset.y)")
        }
        XCTAssertEqual(directions.count, 4) // right, left, up, down
        XCTAssertEqual(StageEffect.cardinalTravel, 1.8, accuracy: 0.001)
        // Exact step order over one 4-step cycle.
        XCTAssertEqual(StageEffect.shakeOffset(at: 0, level: .cardinal).x, a, accuracy: 0.001)
        XCTAssertEqual(StageEffect.shakeOffset(at: 1.0 / 30.0, level: .cardinal).x, -a, accuracy: 0.001)
        XCTAssertEqual(StageEffect.shakeOffset(at: 2.0 / 30.0, level: .cardinal).y, a, accuracy: 0.001)
        XCTAssertEqual(StageEffect.shakeOffset(at: 3.0 / 30.0, level: .cardinal).y, -a, accuracy: 0.001)
    }

    func testInitialSpeed() {
        // Stage 1 starts at 8 cells/sec; ratios 1 : 2 : 3.5
        // with baked Stage speed 0.80 give stage entry speeds
        // of 8 / 12.8 / 22.4 cells/sec.
        XCTAssertEqual(tuning.baseSpeed, 8)
        XCTAssertEqual(tuning.stage2Multiplier, 2.0, accuracy: 0.001)
        XCTAssertEqual(tuning.stage3Multiplier, 3.5, accuracy: 0.001)
        let stage1 = ClickEngine(tuning: tuning, startTime: 0)
        XCTAssertEqual(stage1.targetSpeed(capScale: 1), 8, accuracy: 0.001)
        let stage2 = ClickEngine(tuning: tuning, count: 13, stage: 2, startTime: 0)
        XCTAssertEqual(stage2.targetSpeed(capScale: 1), 12.8, accuracy: 0.001)
        let stage3 = ClickEngine(tuning: tuning, count: 79, stage: 3, startTime: 0)
        XCTAssertEqual(stage3.targetSpeed(capScale: 1), 22.4, accuracy: 0.001)
    }

    func testReactionPulseShort() {
        // Each grow-shrink pulse is 0.12s, with a baked-in
        // 0.45s rest gap between consecutive pulses:
        // none 0.12s, light 0.69s, strong 1.26s total.
        XCTAssertEqual(tuning.reactionDuration, 0.12, accuracy: 0.001)
        XCTAssertEqual(tuning.reactionPulseGap, 0.45, accuracy: 0.001)
        for (count, total) in [(1, 0.12), (2, 0.69), (3, 1.26)] {
            let value = Double(count) * tuning.reactionDuration
                + Double(count - 1) * tuning.reactionPulseGap
            XCTAssertEqual(value, total, accuracy: 0.001)
        }
    }

    func testReactionPulseShapeNoJumpAtEnds() {
        // sin^2 shape: starts/ends at rest with zero slope, so the
        // first 60 fps frame is a small step (old pow(sin,0.65)
        // jumped to 0.57) and the last frame eases back to ~0
        // (old curve dropped from 0.20 straight to 0).
        XCTAssertEqual(ReactionPulse.value(elapsed: 0, tuning: tuning), 0, accuracy: 0.001)
        let firstFrame = ReactionPulse.value(elapsed: 1.0 / 60.0, tuning: tuning)
        XCTAssertGreaterThan(firstFrame, 0)
        XCTAssertLessThan(firstFrame, 0.2)
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: tuning), 1, accuracy: 0.001)
        XCTAssertLessThan(ReactionPulse.value(elapsed: 0.12 - 1.0 / 60.0, tuning: tuning), 0.3)
        // Rest gap between pulses, then the next pulse also eases in.
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.2, tuning: tuning), 0, accuracy: 0.001)
        let secondStart = tuning.reactionDuration + tuning.reactionPulseGap
        XCTAssertLessThan(ReactionPulse.value(elapsed: secondStart + 1.0 / 60.0, tuning: tuning), 0.2)
        // No frame-to-frame jump over 0.45 anywhere at 60 fps.
        var previous = 0.0
        for frame in 1...60 {
            let value = ReactionPulse.value(elapsed: Double(frame) / 60.0, tuning: tuning)
            XCTAssertLessThan(abs(value - previous), 0.45, "frame \(frame)")
            previous = value
        }
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .none, tuning: tuning), 0.12, accuracy: 0.001)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .strong, tuning: tuning), 1.26, accuracy: 0.001)
    }

    func testTemporaryPulseCurveSlider() {
        // Baked-in exponent is 2.30; the hidden easter-egg
        // slider lowers it for a sharper pulse (higher early
        // value) or raises it for softer.
        XCTAssertEqual(tuning.reactionCurveExponent, 2.30, accuracy: 0.001)
        var sharp = tuning; sharp.reactionCurveExponent = 0.5
        var soft = tuning; soft.reactionCurveExponent = 4.0
        let t = 1.0 / 60.0
        XCTAssertGreaterThan(ReactionPulse.value(elapsed: t, tuning: sharp),
                             ReactionPulse.value(elapsed: t, tuning: tuning))
        XCTAssertLessThan(ReactionPulse.value(elapsed: t, tuning: soft),
                          ReactionPulse.value(elapsed: t, tuning: tuning))
        // Peak stays 1.0 whatever the exponent.
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: sharp), 1, accuracy: 0.001)
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: soft), 1, accuracy: 0.001)
    }

    func testFinalSymbolHoldBeat() {
        // The final symbol rests for the baked-in 0.5 s settle
        // wait before the reaction pulse (dialed in on the
        // Temporary Tuning sliders, now hidden behind the
        // easter egg).
        XCTAssertEqual(tuning.finalSymbolHold, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(tuning.finalSymbolHold, 1.0 / 60.0)
    }

    func testSevenSegmentDigits() {
        // Standard seven-segment LED mapping (a-g).
        XCTAssertEqual(SevenSegmentFont.segments["0"], [.a, .b, .c, .d, .e, .f])
        XCTAssertEqual(SevenSegmentFont.segments["1"], [.b, .c])
        XCTAssertEqual(SevenSegmentFont.segments["2"], [.a, .b, .g, .e, .d])
        XCTAssertEqual(SevenSegmentFont.segments["8"], [.a, .b, .c, .d, .e, .f, .g])
        XCTAssertEqual(SevenSegmentFont.segments.count, 10)
    }

    func testReactionProbabilities() {
        let p1 = ReactionPicker.probabilities(tuning: tuning, stage: 1)
        XCTAssertEqual(p1.none, 0.70, accuracy: 0.001)
        let p3 = ReactionPicker.probabilities(tuning: tuning, stage: 3)
        XCTAssertEqual(p3.strong, 0.12, accuracy: 0.01)
    }

    func testDebugTuningZeroWeightsDoNotCrash() {
        var t = Tuning()
        t.nearMissExact = 0; t.nearMissShort = 0; t.nearMissOver = 0
        XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: t), .exact)
        t.reactionNone = 0; t.reactionLight = 0; t.reactionStrong = 0
        XCTAssertEqual(ReactionPicker.probabilities(tuning: t, stage: 1).none, 1)
    }

    func testSettingsModeOrder() {
        // Dice first, O/X second, Number last.
        XCTAssertEqual(GameMode.allCases,
                       [.dice, .ox, .yesNo, .upDown, .leftRight, .digits])
    }

    func testNumberRangeFieldsUseTwoDigitDefaults() throws {
        // Number Min/Max defaults display as 00 and 99, and
        // single-digit values keep the leading zero.
        let format = TwoDigitNumberFormat()
        XCTAssertEqual(format.format(0), "00")
        XCTAssertEqual(format.format(99), "99")
        XCTAssertEqual(format.format(5), "05")
        XCTAssertEqual(try format.parseStrategy.parse("00"), 0)
        XCTAssertEqual(try format.parseStrategy.parse("99"), 99)
        XCTAssertEqual(try format.parseStrategy.parse("7"), 7)
    }

    func testImageCacheReusesDiscreteStatesOnly() {
        // Same discrete state (symbol/inversion/shake) returns the
        // identical cached image instead of redrawing.
        var state = RenderState()
        state.symbols = ["D3"]
        let first = MenuBarRenderer.image(state)
        let second = MenuBarRenderer.image(state)
        XCTAssertTrue(first === second)
        // Same shake offset is the same discrete state (cached);
        // a different shake offset is a different image.
        var moved = state
        moved.shakeOffsetX = 0.7
        XCTAssertTrue(MenuBarRenderer.image(moved) === MenuBarRenderer.image(moved))
        XCTAssertFalse(MenuBarRenderer.image(moved) === first)
        // Different symbol, different image.
        var other = state
        other.symbols = ["D4"]
        XCTAssertFalse(MenuBarRenderer.image(other) === first)
        // Continuous effects (pulse/squash/alpha) draw fresh every
        // frame so they look exactly as before caching.
        var pulsing = state
        pulsing.pulse = 0.5
        XCTAssertFalse(MenuBarRenderer.image(pulsing)
                       === MenuBarRenderer.image(pulsing))
        var squashed = state
        squashed.symbols = ["LEFT"]
        squashed.squashX = 0.5
        XCTAssertFalse(MenuBarRenderer.image(squashed)
                       === MenuBarRenderer.image(squashed))
        var blinked = state
        blinked.alpha = 0.5
        XCTAssertFalse(MenuBarRenderer.image(blinked)
                       === MenuBarRenderer.image(blinked))
    }

    // MARK: - Ported boundary/penalty/decel cases (Claude test
    // suite, adapted to the baked values: entry speed
    // 8/12.8/22.4,
    // Flash 0.070/0.050/0.10, thresholds 13/79, penalties -2/-10)

    func testClickBoundariesExact300And700() {
        // Exactly 300 ms still counts as fast (inclusive);
        // 301 ms is the penalty zone; exactly 700 ms is still
        // penalty; 701 ms breaks the chain with no penalty.
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        func click(_ ms: Double) -> ClickEvent {
            now += ms / 1000
            return engine.click(at: now)
        }
        XCTAssertFalse(click(300).penaltyApplied)
        XCTAssertEqual(engine.count, 1)
        XCTAssertTrue(engine.chainActive)
        XCTAssertFalse(click(300).penaltyApplied)
        XCTAssertEqual(engine.count, 2)
        XCTAssertTrue(click(301).penaltyApplied) // stage-1 penalty -2
        XCTAssertEqual(engine.count, 0)
        XCTAssertTrue(engine.chainActive)
        // Rebuild, then exactly 700 ms: still penalty.
        _ = click(250); _ = click(250)
        XCTAssertEqual(engine.count, 2)
        XCTAssertTrue(click(700).penaltyApplied)
        XCTAssertEqual(engine.count, 0)
        // 701 ms: chain breaks, no penalty, count unchanged.
        _ = click(250); _ = click(250)
        XCTAssertEqual(engine.count, 2)
        XCTAssertFalse(click(701).penaltyApplied)
        XCTAssertEqual(engine.count, 2)
        XCTAssertFalse(engine.chainActive)
    }

    func testPenaltyCountGoesNegativeWithoutCrash() {
        // Stage 1: penalty -2 can drive the count below zero;
        // penalty-decel fires and nothing crashes or clamps.
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        func click(_ ms: Double) -> ClickEvent {
            now += ms / 1000
            return engine.click(at: now)
        }
        _ = click(250); _ = click(250)
        XCTAssertEqual(engine.count, 2)
        let first = click(500)
        XCTAssertEqual(engine.count, 0)
        XCTAssertTrue(first.penaltyDecel)
        let second = click(500)
        XCTAssertEqual(engine.count, -2)
        XCTAssertTrue(second.penaltyApplied)
        XCTAssertTrue(second.penaltyDecel)
        XCTAssertEqual(engine.stage, 1)
        // Stage 2: penalty -10, stage never drops back to 1.
        var stage2 = ClickEngine(tuning: tuning, count: 13, stage: 2, startTime: 0)
        var t2 = 0.0
        t2 += 0.25; _ = stage2.click(at: t2)
        XCTAssertEqual(stage2.count, 14)
        t2 += 0.5; let penalty = stage2.click(at: t2)
        XCTAssertTrue(penalty.penaltyApplied)
        XCTAssertEqual(stage2.count, 4)
        XCTAssertEqual(stage2.stage, 2)
        t2 += 0.5; _ = stage2.click(at: t2)
        XCTAssertEqual(stage2.count, -6)
        XCTAssertEqual(stage2.stage, 2)
    }

    func testStageUpFiresOnceAndNeverReRises() {
        // Reach stage 2 at count 13: stageUp fires exactly once.
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        var stageUps: [Int] = []
        for _ in 0..<13 {
            now += 0.25
            if let up = engine.click(at: now).stageUp { stageUps.append(up) }
        }
        XCTAssertEqual(engine.count, 13)
        XCTAssertEqual(engine.stage, 2)
        XCTAssertEqual(stageUps, [2])
        // Penalty drops the count to 3; stage stays 2.
        now += 0.5
        _ = engine.click(at: now)
        XCTAssertEqual(engine.count, 3)
        XCTAssertEqual(engine.stage, 2)
        // Climb back through 13: no second stageUp event.
        for _ in 0..<10 {
            now += 0.25
            XCTAssertNil(engine.click(at: now).stageUp)
        }
        XCTAssertEqual(engine.count, 13)
        XCTAssertEqual(engine.stage, 2)
        // Stage 3 at count 79 fires once; further clicks in
        // stage 3 change neither count nor stage.
        var stage3 = ClickEngine(tuning: tuning, count: 78, stage: 2, startTime: 0)
        let up = stage3.click(at: 0.25)
        XCTAssertEqual(up.stageUp, 3)
        XCTAssertEqual(stage3.stage, 3)
        XCTAssertEqual(stage3.count, 79)
        let extra = stage3.click(at: 0.5)
        XCTAssertNil(extra.stageUp)
        XCTAssertFalse(extra.penaltyApplied)
        XCTAssertEqual(stage3.count, 79)
        XCTAssertEqual(stage3.stage, 3)
    }

    func testDecelExactLandingAtBakedSpeeds() {
        // At the baked stage entry speeds 8/12.8/22.4, for
        // every mode
        // size and fractional start offset, the plan distance
        // stays congruent to the target cell and the curve end
        // is exactly the near-miss step away.
        for n in [2, 4, 6, 10] {
            for v0 in [8.0, 12.8, 22.4] {
                for r in [0.0, 0.25, 0.5, 0.75, 1.5, 3.25] {
                    for nearMiss in [NearMiss.exact, .short, .over] {
                        let plan = DecelPlanner.plan(
                            tuning: tuning, v0: v0, targetTime: 3.5,
                            cells: n, distanceToTarget: r, nearMiss: nearMiss)
                        let laps = (plan.distance - r) / Double(n)
                        XCTAssertEqual(laps, laps.rounded(), accuracy: 1e-9,
                                       "n=\(n) v0=\(v0) r=\(r)")
                        XCTAssertGreaterThan(plan.duration, 0)
                        XCTAssertEqual(plan.curveDistance,
                                       plan.distance + Double(nearMiss.rawValue),
                                       accuracy: 1e-9)
                        let start = 100.0 - r
                        let final = DecelPlanner.finalLogical(
                            planStartLogical: start, plan: plan)
                        XCTAssertEqual(final, final.rounded(), accuracy: 1e-9)
                        XCTAssertEqual(
                            DecelPlanner.curveEndLogical(
                                planStartLogical: start, plan: plan),
                            final + Double(nearMiss.rawValue), accuracy: 1e-9)
                    }
                }
            }
        }
    }

    func testTuningValidationResetsOnlyOutOfRangeFields() {
        // Baked defaults validate to themselves, untouched.
        XCTAssertEqual(Tuning().sanitized(), Tuning())
        var bad = Tuning()
        bad.tFast = 0.9; bad.tBreak = 0.3        // unordered pair
        bad.baseSpeed = -5                        // out of range
        bad.stage2Multiplier = 3; bad.stage3Multiplier = 2 // decreasing
        bad.decelTimeMin = 5; bad.decelTimeMax = 4
        bad.pMin = 3; bad.pNominal = 2; bad.pMax = 1
        bad.nearMissExact = 0; bad.nearMissShort = 0; bad.nearMissOver = 0
        bad.invertOnTime = 9                      // slider max is 0.3
        bad.flashReleaseHold = 0.01               // slider min is 0.1
        bad.blinkMinAlpha = 2
        bad.reactionNone = 0; bad.reactionLight = 0; bad.reactionStrong = 0
        let clean = bad.sanitized()
        let d = Tuning()
        XCTAssertEqual(clean.tFast, d.tFast)
        XCTAssertEqual(clean.tBreak, d.tBreak)
        XCTAssertEqual(clean.baseSpeed, d.baseSpeed)
        XCTAssertEqual(clean.stage2Multiplier, d.stage2Multiplier)
        XCTAssertEqual(clean.stage3Multiplier, d.stage3Multiplier)
        XCTAssertEqual(clean.decelTimeMin, d.decelTimeMin)
        XCTAssertEqual(clean.decelTimeMax, d.decelTimeMax)
        XCTAssertEqual(clean.pMin, d.pMin)
        XCTAssertEqual(clean.pNominal, d.pNominal)
        XCTAssertEqual(clean.pMax, d.pMax)
        XCTAssertEqual(clean.nearMissExact, d.nearMissExact)
        XCTAssertEqual(clean.invertOnTime, d.invertOnTime)
        XCTAssertEqual(clean.flashReleaseHold, d.flashReleaseHold)
        XCTAssertEqual(clean.blinkMinAlpha, d.blinkMinAlpha)
        XCTAssertEqual(clean.reactionNone, d.reactionNone)
        // In-range custom values pass through untouched.
        var custom = Tuning()
        custom.baseSpeed = 10
        custom.tFast = 0.25
        custom.invertOnTime = 0.09
        XCTAssertEqual(custom.sanitized(), custom)
    }

    func testTuningPerFieldDecodingKeepsValidFields() throws {
        // One corrupt field + one missing field + one removed
        // legacy key must not reset the rest of the tuning.
        var custom = Tuning()
        custom.tFast = 0.25
        custom.baseSpeed = 10
        let data = try JSONEncoder().encode(custom)
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["baseSpeed"] = "not-a-number"  // corrupt type
        json.removeValue(forKey: "decelTimeMin") // missing
        json["stripeEnterSpeed"] = 30       // removed legacy key
        json["invertOnTime"] = 9            // out of range
        let mutated = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(Tuning.self, from: mutated)
        XCTAssertEqual(decoded.tFast, 0.25, accuracy: 0.0001) // kept
        XCTAssertEqual(decoded.baseSpeed, Tuning().baseSpeed) // default
        XCTAssertEqual(decoded.decelTimeMin, Tuning().decelTimeMin)
        XCTAssertEqual(decoded.invertOnTime, Tuning().invertOnTime)
        XCTAssertEqual(decoded.schemaVersion, Tuning.currentSchemaVersion)
    }
}
