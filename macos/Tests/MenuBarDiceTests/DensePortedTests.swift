import XCTest
@testable import MenuBarDice

/// Dense port of the Claude build's stage tests (649 static
/// check sites), rewritten against this app's structure and
/// baked values: stage entry speed 8/12.8/22.4 (Stage
/// speed 0.80, Click accel 0.35, Accel curve 0.90),
/// Flash 0.070/0.050/0.10,
/// stage 3 inversion held, shake 1.4/1.8pt from count 27/60,
/// pulse settle 0.5 / curve 2.30 / duration 0.12 / gap 0.45,
/// modes Dice -> O/X -> Y/N -> Up/Down -> Left/Right -> Number,
/// Number seven-segment LED 00...99. Duplicate value-by-value
/// checks are kept dense on purpose, as in the original.
final class DensePortedTests: XCTestCase {
    let tuning = Tuning()

    /// Deterministic generator for seeded distribution checks.
    struct SplitMix64: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    // MARK: Stage 1 - tuning defaults, validation, speeds

    func testAllBakedTuningDefaults() {
        XCTAssertEqual(tuning.schemaVersion, Tuning.currentSchemaVersion)
        XCTAssertEqual(tuning.tFast, 0.300, accuracy: 1e-9)
        XCTAssertEqual(tuning.tBreak, 0.700, accuracy: 1e-9)
        XCTAssertEqual(tuning.clicksStage1to2, 13)
        XCTAssertEqual(tuning.clicksStage2to3, 66)
        XCTAssertEqual(tuning.stage2Threshold, 13)
        XCTAssertEqual(tuning.stage3Threshold, 79)
        XCTAssertEqual(tuning.penaltyStage1, 2)
        XCTAssertEqual(tuning.penaltyStage2, 10)
        XCTAssertEqual(tuning.decelFloorCount, 0)
        XCTAssertEqual(tuning.rollStartBufferCount, 0)
        XCTAssertFalse(tuning.penaltyDecelWaitsMinTime)
        XCTAssertEqual(tuning.decelWaitAfterClick, 1.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.minRollTime, 2.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.maxRollTime, 0, accuracy: 1e-9)
        XCTAssertEqual(tuning.baseSpeed, 8, accuracy: 1e-9)
        XCTAssertEqual(tuning.stage2Multiplier, 2.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.stage3Multiplier, 3.5, accuracy: 1e-9)
        XCTAssertEqual(tuning.microAccelMaxRatio, 0.35, accuracy: 1e-9)
        XCTAssertEqual(tuning.stageSpeedScale, 0.80, accuracy: 1e-9)
        XCTAssertEqual(tuning.accelCurveExponent, 0.90, accuracy: 1e-9)
        XCTAssertTrue(tuning.modeSpeedMultiplier.isEmpty)
        XCTAssertEqual(tuning.absoluteSpeedCap, 50, accuracy: 1e-9)
        XCTAssertTrue(tuning.penaltyDropsSpeed)
        XCTAssertEqual(tuning.speedUpSmoothing, 0.1, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedDownSmoothing, 0.25, accuracy: 1e-9)
        XCTAssertEqual(tuning.vMin, 1.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.displayCarryCap, 3)
        XCTAssertEqual(tuning.minCellDisplayTime, 1.0 / 60.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.settledMaxWait, 0.5, accuracy: 1e-9)
        XCTAssertEqual(tuning.dtCap, 0.1, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelTimeMin, 3.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelTimeMax, 4.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelStageFactors, [1.0, 1.3, 1.6])
        XCTAssertEqual(tuning.pNominal, 2.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.pMin, 1.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.pMax, 4.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelMinDistanceFactor, 0.4, accuracy: 1e-9)
        XCTAssertEqual(tuning.tRatioMin, 0.7, accuracy: 1e-9)
        XCTAssertEqual(tuning.tRatioMax, 1.5, accuracy: 1e-9)
        XCTAssertEqual(tuning.nearMissExact, 0.6, accuracy: 1e-9)
        XCTAssertEqual(tuning.nearMissShort, 0.2, accuracy: 1e-9)
        XCTAssertEqual(tuning.nearMissOver, 0.2, accuracy: 1e-9)
        XCTAssertEqual(tuning.lastCellDelay, 0.35, accuracy: 1e-9)
        XCTAssertEqual(tuning.finalSymbolHold, 0.5, accuracy: 1e-9)
        XCTAssertEqual(tuning.digitStopDelayMin, 0.2, accuracy: 1e-9)
        XCTAssertEqual(tuning.digitStopDelayMax, 0.8, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionNone, 70, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionLight, 25, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionStrong, 5, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionStageMultipliers, [[1, 1], [1.3, 1.5], [1.6, 3.0]])
        XCTAssertEqual(tuning.reactionDuration, 0.12, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionPulseGap, 0.45, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionCurveExponent, 2.30, accuracy: 1e-9)
        XCTAssertEqual(tuning.blinkCount, 3)
        XCTAssertEqual(tuning.blinkCycleTime, 0.05, accuracy: 1e-9)
        XCTAssertEqual(tuning.blinkMinAlpha, 0.3, accuracy: 1e-9)
        XCTAssertEqual(tuning.invertCount, 2)
        XCTAssertEqual(tuning.invertOnTime, 0.070, accuracy: 1e-9)
        XCTAssertEqual(tuning.invertOffTime, 0.050, accuracy: 1e-9)
        XCTAssertEqual(tuning.invertBoxPaddingDots, 1)
        XCTAssertEqual(tuning.flashReleaseHold, 0.10, accuracy: 1e-9)
        XCTAssertEqual(tuning.baseScale, 2)
        XCTAssertEqual(tuning.reactionScale, 3)
        XCTAssertEqual(AutoRollTuning.minMinutes, 1)
        XCTAssertEqual(AutoRollTuning.maxMinutes, 60)
        XCTAssertEqual(AutoRollTuning.defaultMinutes, 10)
        XCTAssertEqual(AppModel.tuningDefaultSettleWait, 0.5, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultPulseCurve, 2.30, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultPulseDuration, 0.12, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultPulseGap, 0.45, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultFlashOn, 0.070, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultFlashOff, 0.050, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultFlashRelease, 0.10, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultStageSpeed, 0.80, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultClickAccel, 0.35, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultAccelCurve, 0.90, accuracy: 1e-9)
    }

    func testGroupedTuningViewsMirrorFlatValues() {
        XCTAssertEqual(tuning.clickGroup.tFast, 0.300, accuracy: 1e-9)
        XCTAssertEqual(tuning.clickGroup.tBreak, 0.700, accuracy: 1e-9)
        XCTAssertEqual(tuning.clickGroup.stage2At, 13)
        XCTAssertEqual(tuning.clickGroup.stage3At, 79)
        XCTAssertEqual(tuning.clickGroup.penalty(in: .one), 2)
        XCTAssertEqual(tuning.clickGroup.penalty(in: .two), 10)
        XCTAssertEqual(tuning.clickGroup.penalty(in: .three), 10)
        XCTAssertEqual(tuning.speedGroup.baseCellsPerSecond, 8, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedGroup.stageMultiplier, [1, 1.6, 2.8])
        XCTAssertEqual(tuning.speedGroup.maxCellsPerSecond, 50, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedGroup.microAccelMaxRatio, 0.35, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelGroup.minRunSeconds, 2.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelGroup.waitAfterLastClickSeconds, 1.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelGroup.durationMinSeconds, 3.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelGroup.durationMaxSeconds, 4.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelGroup.stageFactor, [1.0, 1.3, 1.6])
        XCTAssertEqual(tuning.reactionGroup.baseNone, 70, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.baseLight, 25, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.baseStrong, 5, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.pulseSeconds, 0.12, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.pulseGapSeconds, 0.45, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.curveExponent, 2.30, accuracy: 1e-9)
        XCTAssertEqual(tuning.reactionGroup.settleWaitSeconds, 0.5, accuracy: 1e-9)
    }

    func testValidateReportsEveryContradiction() {
        XCTAssertTrue(tuning.validate().isEmpty, "\(tuning.validate())")
        XCTAssertTrue(tuning.isValid)
        let cases: [(String, (inout Tuning) -> Void)] = [
            ("tFast>tBreak", { $0.tFast = 0.9 }),
            ("stage thresholds", { $0.clicksStage1to2 = 0 }),
            ("penalty negative", { $0.penaltyStage1 = -1 }),
            ("baseSpeed", { $0.baseSpeed = -8 }),
            ("multipliers decrease", { $0.stage3Multiplier = 1.5 }),
            ("decel min>max", { $0.decelTimeMin = 5 }),
            ("p order", { $0.pMin = 3 }),
            ("tRatio order", { $0.tRatioMin = 2 }),
            ("nearMiss zero", { $0.nearMissExact = 0; $0.nearMissShort = 0; $0.nearMissOver = 0 }),
            ("digit delay order", { $0.digitStopDelayMin = 0.9 }),
            ("reaction zero", { $0.reactionNone = 0; $0.reactionLight = 0; $0.reactionStrong = 0 }),
            ("invert on", { $0.invertOnTime = 0 }),
            ("flash release", { $0.flashReleaseHold = 0 }),
            ("pulse duration", { $0.reactionDuration = 0 }),
            ("maxRoll below min", { $0.maxRollTime = 1 }),
            ("scales", { $0.reactionScale = 1 }),
            ("nan speed", { $0.baseSpeed = .nan }),
            ("inf tFast", { $0.tFast = .infinity }),
        ]
        for (name, mutate) in cases {
            var bad = tuning
            mutate(&bad)
            XCTAssertFalse(bad.validate().isEmpty, name)
            XCTAssertFalse(bad.isValid, name)
            // Sanitized repair must come back valid.
            XCTAssertTrue(bad.sanitized().validate().isEmpty,
                          "\(name): \(bad.sanitized().validate())")
        }
    }

    func testCellsPerSecondAndDecelRangesDense() {
        XCTAssertEqual(tuning.cellsPerSecond(stage: .one), 8, accuracy: 1e-9)
        XCTAssertEqual(tuning.cellsPerSecond(stage: .two), 12.8, accuracy: 1e-9)
        XCTAssertEqual(tuning.cellsPerSecond(stage: .three), 22.4, accuracy: 1e-9)
        XCTAssertEqual(tuning.cellsPerSecond(stage: .three, modeMultiplier: 2), 44.8, accuracy: 1e-9)
        XCTAssertEqual(tuning.cellsPerSecond(stage: .one, modeMultiplier: 0.5), 4, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .one).lowerBound, 3.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .one).upperBound, 4.0, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .two).lowerBound, 3.9, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .two).upperBound, 5.2, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .three).lowerBound, 4.8, accuracy: 1e-9)
        XCTAssertEqual(tuning.decelDurationRange(stage: .three).upperBound, 6.4, accuracy: 1e-9)
        for stage in AccelStage.allCases {
            XCTAssertEqual(AccelStage(clamping: stage.rawValue), stage)
            XCTAssertEqual(stage.index, stage.rawValue - 1)
        }
        XCTAssertEqual(AccelStage(clamping: 0), .one)
        XCTAssertEqual(AccelStage(clamping: 99), .three)
    }

    func testReactionProbabilitiesExactPerStage() {
        let p1 = tuning.reactionProbabilities(stage: .one)
        XCTAssertEqual(p1.none, 0.70, accuracy: 1e-9)
        XCTAssertEqual(p1.light, 0.25, accuracy: 1e-9)
        XCTAssertEqual(p1.strong, 0.05, accuracy: 1e-9)
        let p2 = tuning.reactionProbabilities(stage: .two)
        XCTAssertEqual(p2.none, 70.0 / 110.0, accuracy: 1e-9)
        XCTAssertEqual(p2.light, 32.5 / 110.0, accuracy: 1e-9)
        XCTAssertEqual(p2.strong, 7.5 / 110.0, accuracy: 1e-9)
        let p3 = tuning.reactionProbabilities(stage: .three)
        XCTAssertEqual(p3.none, 0.56, accuracy: 1e-9)
        XCTAssertEqual(p3.light, 0.32, accuracy: 1e-9)
        XCTAssertEqual(p3.strong, 0.12, accuracy: 1e-9)
        XCTAssertGreaterThan(p1.none, p2.none)
        XCTAssertGreaterThan(p2.none, p3.none)
        XCTAssertLessThan(p1.strong, p2.strong)
        XCTAssertLessThan(p2.strong, p3.strong)
        for stage in [0, 1, 2, 3, 4, 99] {
            let p = ReactionPicker.probabilities(tuning: tuning, stage: stage)
            XCTAssertEqual(p.none + p.light + p.strong, 1, accuracy: 1e-9, "stage \(stage)")
            XCTAssertGreaterThanOrEqual(p.none, 0)
            XCTAssertGreaterThanOrEqual(p.light, 0)
            XCTAssertGreaterThanOrEqual(p.strong, 0)
        }
    }

    func testModeSpecsDense() {
        XCTAssertEqual(GameMode.allCases.count, 6)
        XCTAssertEqual(ModeRegistry.allSpecs.count, 6)
        XCTAssertEqual(ModeRegistry.allSpecs.map { $0.mode },
                       [.dice, .ox, .yesNo, .upDown, .leftRight, .digits])
        XCTAssertEqual(ModeRegistry.defaultMode, .dice)
        XCTAssertNil(GameMode(rawValue: "stock"))
        let expected: [(GameMode, Int, String, String, Int, Int)] = [
            (.dice, 6, "1", "6", 1, 4),
            (.ox, 2, "O", "X", 1, 2),
            (.yesNo, 2, "Y", "N", 1, 2),
            (.upDown, 2, "UP", "DOWN", 1, 2),
            (.leftRight, 2, "LEFT", "RIGHT", 1, 2),
            (.digits, 100, "00", "99", 2, 10),
        ]
        for (mode, count, first, last, reels, cells) in expected {
            let spec = ModeRegistry.spec(for: mode)
            XCTAssertEqual(spec.outcomeCount, count, "\(mode)")
            XCTAssertEqual(spec.outcomeLabels.first, first, "\(mode)")
            XCTAssertEqual(spec.outcomeLabels.last, last, "\(mode)")
            XCTAssertEqual(spec.reelCount, reels, "\(mode)")
            XCTAssertEqual(spec.cellsPerReel, cells, "\(mode)")
            XCTAssertEqual(spec.speedMultiplier, 1.0, accuracy: 1e-9, "\(mode)")
            XCTAssertTrue(spec.isVisible, "\(mode)")
            XCTAssertFalse(spec.isPremium, "\(mode)")
            XCTAssertEqual(spec.outcomeProbability * Double(count), 1, accuracy: 1e-9, "\(mode)")
            XCTAssertEqual(Set(spec.outcomeLabels).count, count, "\(mode) labels distinct")
        }
        XCTAssertEqual(ModeRegistry.spec(for: .digits).outcomeLabels[7], "07")
        XCTAssertEqual(ModeRegistry.spec(for: .digits).outcomeLabels[42], "42")
        XCTAssertEqual(GameMode.dice.displayNameEN, "Dice")
        XCTAssertEqual(GameMode.ox.displayNameEN, "O / X")
        XCTAssertEqual(GameMode.yesNo.displayNameEN, "Y / N")
        XCTAssertEqual(GameMode.upDown.displayNameEN, "Up / Down")
        XCTAssertEqual(GameMode.leftRight.displayNameEN, "Left / Right")
        XCTAssertEqual(GameMode.digits.displayNameEN, "Number")
        XCTAssertEqual(ModeSelection.available(), GameMode.allCases)
        XCTAssertEqual(ModeSelection.restore(saved: nil), .dice)
        XCTAssertEqual(ModeSelection.restore(saved: "dice"), .dice)
        XCTAssertEqual(ModeSelection.restore(saved: "ox"), .ox)
        XCTAssertEqual(ModeSelection.restore(saved: "yesNo"), .yesNo)
        XCTAssertEqual(ModeSelection.restore(saved: "upDown"), .upDown)
        XCTAssertEqual(ModeSelection.restore(saved: "leftRight"), .leftRight)
        XCTAssertEqual(ModeSelection.restore(saved: "digits"), .digits)
        XCTAssertEqual(ModeSelection.restore(saved: "stock"), .dice)
        XCTAssertEqual(ModeSelection.restore(saved: ""), .dice)
        XCTAssertEqual(ModeSelection.restore(saved: "없는모드"), .dice)
        for mode in GameMode.allCases {
            XCTAssertTrue(Entitlements.isUnlocked(mode))
            XCTAssertTrue(Entitlements.isAvailable(mode))
            XCTAssertEqual(Entitlements.resolved(mode), mode)
            XCTAssertEqual(ModeRegistry.entry(mode).mode, mode)
            XCTAssertTrue(ModeRegistry.entry(mode).isVisible)
            XCTAssertFalse(ModeRegistry.entry(mode).isPremium)
        }
    }

    func testSeededOutcomeDistributionDense() {
        var rng = SplitMix64(state: 42)
        var diceCounts = Array(repeating: 0, count: 6)
        for _ in 0..<60000 {
            let i = ModeRegistry.randomOutcomeIndex(for: .dice, using: &rng)
            XCTAssertTrue((0..<6).contains(i))
            diceCounts[i] += 1
        }
        for (face, count) in diceCounts.enumerated() {
            XCTAssertLessThan(abs(count - 10000), 600, "face \(face + 1): \(count)")
        }
        var yn = [0, 0]
        for _ in 0..<20000 {
            yn[ModeRegistry.randomOutcomeIndex(for: .yesNo, using: &rng)] += 1
        }
        XCTAssertLessThan(abs(yn[0] - 10000), 500)
        XCTAssertLessThan(abs(yn[1] - 10000), 500)
        var num = Array(repeating: 0, count: 100)
        for _ in 0..<100000 {
            num[ModeRegistry.randomOutcomeIndex(for: .digits, using: &rng)] += 1
        }
        for (value, count) in num.enumerated() {
            XCTAssertLessThan(abs(count - 1000), 220, "value \(value): \(count)")
        }
        // Same seed, same sequence.
        var a = SplitMix64(state: 7)
        var b = SplitMix64(state: 7)
        for _ in 0..<200 {
            XCTAssertEqual(ModeRegistry.randomOutcomeIndex(for: .digits, using: &a),
                           ModeRegistry.randomOutcomeIndex(for: .digits, using: &b))
        }
        for mode in GameMode.allCases {
            var r = SplitMix64(state: 99)
            for _ in 0..<500 {
                let idle = ModeRegistry.randomIdleSymbolIndex(for: mode, using: &r)
                XCTAssertTrue((0..<ModeRegistry.spec(for: mode).outcomeCount).contains(idle))
            }
        }
    }

    func testSeededRollResultDrawDense() {
        var rng = SplitMix64(state: 1234)
        for _ in 0..<2000 {
            guard case .dice(let face) = RollResult.draw(mode: .dice, using: &rng) else {
                return XCTFail("dice")
            }
            XCTAssertTrue((1...6).contains(face))
            guard case .digits(let value) = RollResult.draw(mode: .digits, using: &rng) else {
                return XCTFail("digits")
            }
            XCTAssertTrue((0...99).contains(value))
        }
        XCTAssertEqual(RollResult.yesNo(true).outcomeIndex, 0)
        XCTAssertEqual(RollResult.yesNo(false).outcomeIndex, 1)
        XCTAssertEqual(RollResult.ox(true).outcomeIndex, 0)
        XCTAssertEqual(RollResult.ox(false).outcomeIndex, 1)
        XCTAssertEqual(RollResult.upDown(true).outcomeIndex, 0)
        XCTAssertEqual(RollResult.upDown(false).outcomeIndex, 1)
        XCTAssertEqual(RollResult.leftRight(false).outcomeIndex, 0)
        XCTAssertEqual(RollResult.leftRight(true).outcomeIndex, 1)
        for face in 1...6 {
            XCTAssertEqual(RollResult.dice(face).outcomeIndex, face - 1)
        }
        for value in [0, 7, 42, 99] {
            XCTAssertEqual(RollResult.digits(value).outcomeIndex, value)
        }
        var single = SplitMix64(state: 5)
        for _ in 0..<100 {
            guard case .digits(let value) =
                RollResult.draw(mode: .digits, digitRange: 7...7, using: &single) else {
                return XCTFail("digits")
            }
            XCTAssertEqual(value, 7)
        }
    }

    // MARK: Stage 2 - glyphs, bitmap, symbols, images

    func testDotGlyphsDense() {
        for (symbol, rows) in DotFont.glyphs {
            XCTAssertEqual(rows.count, 7, symbol)
            for row in rows {
                XCTAssertEqual(row.count, 5, symbol)
                XCTAssertTrue(row.allSatisfy { $0 == "0" || $0 == "1" }, symbol)
            }
            XCTAssertTrue(DotFont.supports(symbol), symbol)
        }
        XCTAssertNotEqual(DotFont.glyph(for: "0"), DotFont.glyph(for: "O"))
        XCTAssertNotEqual(DotFont.glyph(for: "Y"), DotFont.glyph(for: "N"))
        XCTAssertNotEqual(DotFont.glyph(for: "O"), DotFont.glyph(for: "X"))
        XCTAssertTrue(DotFont.glyph(for: " ").allSatisfy { $0 == "00000" })
        XCTAssertEqual(DotFont.glyph(for: "없는심볼"), DotFont.glyph(for: " "))
        XCTAssertFalse(DotFont.supports("없는심볼"))
        for face in 1...6 {
            XCTAssertEqual(DotFont.glyph(for: "D\(face)"), DotFont.diceGlyph(face))
            XCTAssertTrue(DotFont.supports("D\(face)"))
        }
        let letters = "ABCDEFGHIJKLMOPRSTUVWX.-"
        for ch in letters {
            let rows = DotFont.letterGlyph(ch)
            XCTAssertEqual(rows.count, 7, "\(ch)")
            XCTAssertTrue(rows.allSatisfy { $0.count == 5 }, "\(ch)")
            XCTAssertTrue(rows.joined().contains("1"), "\(ch) not blank")
        }
        // Arrow symmetry: DOWN is UP flipped vertically,
        // RIGHT is LEFT flipped horizontally.
        XCTAssertEqual(DotBitmap(rows: DotFont.glyph(for: "UP")).flippedVertically(),
                       DotBitmap(rows: DotFont.glyph(for: "DOWN")))
        XCTAssertEqual(DotBitmap(rows: DotFont.glyph(for: "LEFT")).flippedHorizontally(),
                       DotBitmap(rows: DotFont.glyph(for: "RIGHT")))
        XCTAssertEqual(DotBitmap(rows: DotFont.glyph(for: "UP")).flippedHorizontally(),
                       DotBitmap(rows: DotFont.glyph(for: "UP")))
    }

    func testDotBitmapOperationsDense() {
        var b = DotBitmap(width: 3, height: 2)
        XCTAssertEqual(b.onCount, 0)
        XCTAssertTrue(b.isEmpty)
        b[0, 0] = true
        b[2, 1] = true
        b[99, 99] = true   // ignored
        b[-1, -1] = true   // ignored
        XCTAssertEqual(b.onCount, 2)
        XCTAssertFalse(b[99, 99])
        XCTAssertFalse(b[-5, -5])
        var canvas = DotBitmap(width: 4, height: 4)
        canvas.blit(b, atX: 1, atY: 1)
        XCTAssertEqual(canvas.onCount, 2)
        XCTAssertTrue(canvas[1, 1])
        XCTAssertTrue(canvas[3, 2])
        var edge = DotBitmap(width: 3, height: 3)
        edge.blit(b, atX: 2, atY: 2)
        XCTAssertEqual(edge.onCount, 1)
        XCTAssertTrue(edge[2, 2])
        let big = b.scaled(by: 3)
        XCTAssertEqual(big.width, 9)
        XCTAssertEqual(big.height, 6)
        XCTAssertEqual(big.onCount, b.onCount * 9)
        XCTAssertTrue(big[0, 0] && big[2, 2] && !big[3, 0])
        XCTAssertEqual(b.scaled(by: 1), b)
        XCTAssertEqual(b.scaled(by: 0), b)
        let rotated = b.rotatedClockwise()
        XCTAssertEqual(rotated.width, 2)
        XCTAssertEqual(rotated.height, 3)
        XCTAssertEqual(b.rotatedClockwise().rotatedClockwise()
            .rotatedClockwise().rotatedClockwise(), b)
        XCTAssertEqual(b.flippedVertically().flippedVertically(), b)
        XCTAssertEqual(b.flippedHorizontally().flippedHorizontally(), b)
        XCTAssertEqual(b.inverted().onCount, 3 * 2 - b.onCount)
        XCTAssertEqual(b.inverted().inverted(), b)
        XCTAssertNil(DotBitmap(width: 5, height: 5).boundingBox())
        let box = canvas.boundingBox()
        XCTAssertEqual(box?.x, 1)
        XCTAssertEqual(box?.y, 1)
        XCTAssertEqual(box?.w, 3)
        XCTAssertEqual(box?.h, 2)
        // Alpha inversion punches the glyph out of its box.
        var glyph = DotBitmap(width: 5, height: 5)
        glyph[2, 2] = true
        glyph[3, 2] = true
        XCTAssertEqual(glyph.alphaInverted(padding: 1).onCount, 10)
        XCTAssertEqual(glyph.alphaInverted(padding: 0).onCount, 0)
        let empty = DotBitmap(width: 4, height: 4)
        XCTAssertEqual(empty.alphaInverted(padding: 1), empty)
        var corner = DotBitmap(width: 3, height: 3)
        corner[0, 0] = true
        XCTAssertEqual(corner.alphaInverted(padding: 1).onCount, 3)
    }

    func testDotBitmapTextDense() {
        XCTAssertEqual(DotBitmap.textWidth(""), 0)
        XCTAssertEqual(DotBitmap.textWidth("A"), 5)
        XCTAssertEqual(DotBitmap.textWidth("AB"), 11)
        XCTAssertEqual(DotBitmap.textWidth("ABC"), 17)
        XCTAssertEqual(DotBitmap.textWidth("00", scale: 2), 22)
        XCTAssertEqual(DotBitmap.textWidth("AB", spacing: 2), 12)
        let ab = DotBitmap.text("AB")
        XCTAssertEqual(ab.width, 11)
        XCTAssertEqual(ab.height, 7)
        XCTAssertEqual(ab.onCount,
                       DotFont.bitmap(for: "A").onCount + DotFont.bitmap(for: "B").onCount)
        for y in 0..<7 {
            XCTAssertFalse(ab[5, y], "gap column row \(y)")
        }
        XCTAssertEqual(DotBitmap.text("ab"), DotBitmap.text("AB"))
        XCTAssertEqual(DotBitmap.text("").width, 0)
        XCTAssertEqual(DotBitmap.text("A", scale: 2).width, 10)
        XCTAssertEqual(DotBitmap.text("A", scale: 2).height, 14)
        XCTAssertEqual(DotBitmap.text("A", scale: 2).onCount,
                       DotBitmap.text("A").onCount * 4)
    }

    func testDicePipPositionsDense() {
        let expected: [Int: [(Int, Int)]] = [
            1: [(2, 3)],
            2: [(1, 1), (3, 5)],
            3: [(1, 1), (2, 3), (3, 5)],
            4: [(1, 1), (3, 1), (1, 5), (3, 5)],
            5: [(1, 1), (3, 1), (2, 3), (1, 5), (3, 5)],
            6: [(1, 1), (3, 1), (1, 3), (3, 3), (1, 5), (3, 5)],
        ]
        var seen = Set<[String]>()
        for face in 1...6 {
            let glyph = DotFont.diceGlyph(face)
            seen.insert(glyph)
            let bitmap = DotBitmap(rows: glyph)
            XCTAssertEqual(bitmap.onCount, face, "face \(face)")
            for (x, y) in expected[face] ?? [] {
                XCTAssertTrue(bitmap[x, y], "face \(face) pip (\(x),\(y))")
            }
            XCTAssertFalse(bitmap[0, 0], "face \(face) corner empty")
            XCTAssertFalse(bitmap[4, 6], "face \(face) corner empty")
        }
        XCTAssertEqual(seen.count, 6)
        XCTAssertEqual(DotFont.diceGlyph(0).joined().filter { $0 == "1" }.count, 0)
        XCTAssertEqual(DotFont.diceGlyph(7).joined().filter { $0 == "1" }.count, 0)
    }

    func testSevenSegmentExactDense() {
        let expected: [String: Set<SevenSegmentFont.Segment>] = [
            "0": [.a, .b, .c, .d, .e, .f],
            "1": [.b, .c],
            "2": [.a, .b, .g, .e, .d],
            "3": [.a, .b, .g, .c, .d],
            "4": [.f, .g, .b, .c],
            "5": [.a, .f, .g, .c, .d],
            "6": [.a, .f, .g, .e, .c, .d],
            "7": [.a, .b, .c],
            "8": [.a, .b, .c, .d, .e, .f, .g],
            "9": [.a, .b, .c, .d, .f, .g],
        ]
        XCTAssertEqual(SevenSegmentFont.segments.count, 10)
        for (digit, segments) in expected {
            XCTAssertEqual(SevenSegmentFont.segments[digit], segments, digit)
        }
        XCTAssertEqual(Set(SevenSegmentFont.segments.values).count, 10)
        XCTAssertNil(SevenSegmentFont.segments["A"])
        // Every two-digit pair 00...99 is a distinct segment pair.
        var pairs = Set<String>()
        for value in 0...99 {
            let tens = SevenSegmentFont.segments[String(value / 10)] ?? []
            let ones = SevenSegmentFont.segments[String(value % 10)] ?? []
            pairs.insert("\(tens.sorted { "\($0)" < "\($1)" })|\(ones.sorted { "\($0)" < "\($1)" })")
        }
        XCTAssertEqual(pairs.count, 100)
    }

    func testRendererImagesDense() {
        XCTAssertEqual(MenuBarRenderer.imageSize.width, 24)
        XCTAssertEqual(MenuBarRenderer.imageSize.height, 22)
        XCTAssertEqual(MenuBarRenderer.frameSide, 19)
        let symbols = ["Y", "N", "O", "X", "UP", "DOWN", "LEFT", "RIGHT",
                       "D1", "D2", "D3", "D4", "D5", "D6", " "]
        for symbol in symbols {
            var state = RenderState()
            state.symbols = [symbol]
            let image = MenuBarRenderer.image(state)
            XCTAssertEqual(image.size.width, 24, symbol)
            XCTAssertEqual(image.size.height, 22, symbol)
            XCTAssertTrue(image.isTemplate, symbol)
            // Discrete state is cached: identical object again.
            XCTAssertTrue(MenuBarRenderer.image(state) === image, symbol)
            var inverted = state
            inverted.inverted = true
            XCTAssertFalse(MenuBarRenderer.image(inverted) === image, symbol)
        }
        for tens in 0...9 {
            for ones in 0...9 {
                var state = RenderState()
                state.symbols = [String(tens), String(ones)]
                let image = MenuBarRenderer.image(state)
                XCTAssertEqual(image.size.width, 24)
                XCTAssertTrue(image.isTemplate)
            }
        }
        for face in 1...6 {
            let image = MenuBarRenderer.diceImage(face: face)
            XCTAssertEqual(image.size.width, 96)
            XCTAssertEqual(image.size.height, 96)
            XCTAssertTrue(image.isTemplate)
        }
        XCTAssertEqual(MenuBarRenderer.diceImage(face: 3, side: 48).size.width, 48)
        XCTAssertEqual(MenuBarRenderer.textImage("A").size.width, 10)
        XCTAssertEqual(MenuBarRenderer.textImage("A").size.height, 14)
        XCTAssertEqual(MenuBarRenderer.textImage("AB").size.width, 22)
        XCTAssertEqual(MenuBarRenderer.textImage("").size.width, 2)
        XCTAssertTrue(MenuBarRenderer.textImage("MENU").isTemplate)
    }

    func testRenderStateDefaultsAndHashingDense() {
        let base = RenderState()
        XCTAssertEqual(base.symbols, ["Y"])
        XCTAssertEqual(base.alpha, 1)
        XCTAssertFalse(base.inverted)
        XCTAssertEqual(base.squashX, 1)
        XCTAssertEqual(base.squashY, 1)
        XCTAssertEqual(base.pulse, 0)
        XCTAssertEqual(base.shakeOffsetX, 0)
        XCTAssertEqual(base.shakeOffsetY, 0)
        var variants: [RenderState] = []
        var v = base; v.symbols = ["N"]; variants.append(v)
        v = base; v.alpha = 0.5; variants.append(v)
        v = base; v.inverted = true; variants.append(v)
        v = base; v.squashX = 0.5; variants.append(v)
        v = base; v.squashY = 0.5; variants.append(v)
        v = base; v.pulse = 0.5; variants.append(v)
        v = base; v.shakeOffsetX = 0.7; variants.append(v)
        v = base; v.shakeOffsetY = -0.9; variants.append(v)
        for variant in variants {
            XCTAssertNotEqual(variant, base)
        }
        XCTAssertEqual(Set(variants + [base]).count, variants.count + 1)
    }

    // MARK: Stage 3 - click judgement dense

    func testClickClassificationGridDense() {
        for ms in stride(from: 0.0, through: 1000.0, by: 25.0) {
            let interval = ms / 1000
            let active = ClickClassification.kind(
                interval: interval, chainActive: true, stage: 1, tuning: tuning)
            let expected: ClickKind = ms <= 300 ? .fast : (ms <= 700 ? .stumble : .broken)
            XCTAssertEqual(active, expected, "\(ms)ms active")
            let inactive = ClickClassification.kind(
                interval: interval, chainActive: false, stage: 1, tuning: tuning)
            XCTAssertEqual(inactive, ms <= 300 ? .fast : .broken, "\(ms)ms inactive")
            XCTAssertEqual(ClickClassification.kind(
                interval: interval, chainActive: true, stage: 3, tuning: tuning), .stage3)
        }
        XCTAssertEqual(ClickClassification.penalty(kind: .stumble, stage: 1, tuning: tuning), 2)
        XCTAssertEqual(ClickClassification.penalty(kind: .stumble, stage: 2, tuning: tuning), 10)
        XCTAssertEqual(ClickClassification.penalty(kind: .fast, stage: 1, tuning: tuning), 0)
        XCTAssertEqual(ClickClassification.penalty(kind: .broken, stage: 2, tuning: tuning), 0)
        XCTAssertEqual(ClickClassification.penalty(kind: .stage3, stage: 3, tuning: tuning), 0)
    }

    func testCountClimbEveryStepToStage3() {
        var engine = ClickEngine(tuning: tuning, startTime: 0)
        var now = 0.0
        var stageUps: [Int] = []
        for step in 1...90 {
            now += 0.25
            let event = engine.click(at: now)
            if let up = event.stageUp { stageUps.append(up) }
            XCTAssertFalse(event.penaltyApplied, "step \(step)")
            if step < 13 {
                XCTAssertEqual(engine.stage, 1, "step \(step)")
                XCTAssertEqual(engine.count, step, "step \(step)")
            } else if step < 79 {
                XCTAssertEqual(engine.stage, 2, "step \(step)")
                XCTAssertEqual(engine.count, step, "step \(step)")
            } else {
                XCTAssertEqual(engine.stage, 3, "step \(step)")
                XCTAssertEqual(engine.count, 79, "step \(step) stage 3 frozen")
            }
        }
        XCTAssertEqual(stageUps, [2, 3])
    }

    func testPenaltyGridDense() {
        for startCount in [1, 2, 3, 5, 10, 12] {
            var engine = ClickEngine(tuning: tuning, count: startCount, stage: 1, startTime: 0)
            _ = engine.click(at: 0.25) // activate chain, count +1
            let event = engine.click(at: 0.75)
            XCTAssertTrue(event.penaltyApplied, "start \(startCount)")
            XCTAssertEqual(engine.count, startCount + 1 - 2, "start \(startCount)")
            XCTAssertEqual(engine.stage, 1)
            XCTAssertEqual(event.penaltyDecel, engine.count <= 0, "start \(startCount)")
        }
        for startCount in [13, 20, 30, 50, 78] {
            var engine = ClickEngine(tuning: tuning, count: startCount, stage: 2, startTime: 0)
            _ = engine.click(at: 0.25)
            let event = engine.click(at: 0.75)
            XCTAssertTrue(event.penaltyApplied, "start \(startCount)")
            XCTAssertEqual(engine.count, startCount + 1 - 10, "start \(startCount)")
            XCTAssertEqual(engine.stage, 2, "never demoted")
        }
        // Exactly zero after penalty still triggers penalty decel.
        var zero = ClickEngine(tuning: tuning, startTime: 0)
        _ = zero.click(at: 0.25)
        _ = zero.click(at: 0.5)
        let zeroEvent = zero.click(at: 1.0)
        XCTAssertEqual(zero.count, 0)
        XCTAssertTrue(zeroEvent.penaltyDecel)
    }

    func testDecelEntryTimeDense() {
        XCTAssertEqual(ClickClassification.decelEntryTime(
            rollStart: 100, lastClick: 100, tuning: tuning), 102, accuracy: 1e-9)
        XCTAssertEqual(ClickClassification.decelEntryTime(
            rollStart: 100, lastClick: 101.5, tuning: tuning), 102.5, accuracy: 1e-9)
        XCTAssertEqual(ClickClassification.decelEntryTime(
            rollStart: 0, lastClick: 5, tuning: tuning), 6, accuracy: 1e-9)
        XCTAssertFalse(ClickClassification.shouldEnterDecel(
            now: 101.999, rollStart: 100, lastClick: 100, tuning: tuning))
        XCTAssertTrue(ClickClassification.shouldEnterDecel(
            now: 102, rollStart: 100, lastClick: 100, tuning: tuning))
        var capped = tuning
        capped.maxRollTime = 3
        XCTAssertTrue(ClickClassification.shouldEnterDecel(
            now: 103, rollStart: 100, lastClick: 102.9, tuning: capped))
        XCTAssertEqual(ClickClassification.penaltyDecelBeginTime(
            now: 100.5, rollStart: 100, tuning: tuning), 100.5, accuracy: 1e-9)
        var waits = tuning
        waits.penaltyDecelWaitsMinTime = true
        XCTAssertEqual(ClickClassification.penaltyDecelBeginTime(
            now: 100.5, rollStart: 100, tuning: waits), 102, accuracy: 1e-9)
        XCTAssertEqual(ClickClassification.penaltyDecelBeginTime(
            now: 103, rollStart: 100, tuning: waits), 103, accuracy: 1e-9)
    }

    func testProgressAndTargetSpeedGridDense() {
        for count in stride(from: 0, through: 13, by: 1) {
            let engine = ClickEngine(tuning: tuning, count: count, stage: 1, startTime: 0)
            let progress = Double(count) / 13.0
            XCTAssertEqual(engine.progress, progress, accuracy: 1e-9, "count \(count)")
            XCTAssertEqual(engine.targetSpeed(capScale: 1),
                           8 + (12.8 - 8) * 0.35 * pow(progress, 0.90), accuracy: 1e-9, "count \(count)")
        }
        for count in stride(from: 13, through: 79, by: 6) {
            let engine = ClickEngine(tuning: tuning, count: count, stage: 2, startTime: 0)
            let progress = min(1, Double(count - 13) / 66.0)
            XCTAssertEqual(engine.progress, progress, accuracy: 1e-9, "count \(count)")
            XCTAssertEqual(engine.targetSpeed(capScale: 1),
                           12.8 + (22.4 - 12.8) * 0.35 * pow(progress, 0.90), accuracy: 1e-9, "count \(count)")
        }
        let stage3 = ClickEngine(tuning: tuning, count: 79, stage: 3, startTime: 0)
        XCTAssertEqual(stage3.progress, 0)
        XCTAssertEqual(stage3.targetSpeed(capScale: 1), 22.4, accuracy: 1e-9)
        XCTAssertEqual(stage3.targetSpeed(capScale: 0.5), 11.2, accuracy: 1e-9)
        // Penalty drops speed only when the tuning says so.
        var noDrop = tuning
        noDrop.penaltyDropsSpeed = false
        var engine = ClickEngine(tuning: noDrop, startTime: 0)
        var now = 0.0
        for _ in 0..<10 { now += 0.25; _ = engine.click(at: now) }
        let peak = engine.appliedProgress
        now += 0.5
        _ = engine.click(at: now)
        XCTAssertEqual(engine.appliedProgress, peak, accuracy: 1e-9)
        XCTAssertLessThan(engine.progress, peak)
    }

    func testCapScaleGridDense() {
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 60, modeMultiplier: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 35, modeMultiplier: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 30, modeMultiplier: 1), 1, accuracy: 1e-9)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 10, modeMultiplier: 1), 8.0 / 22.4, accuracy: 1e-9)
        XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: 60, modeMultiplier: 2), 1, accuracy: 1e-9)
        for fps in [0.0, -1, Double.nan, Double.infinity] {
            XCTAssertEqual(ClickEngine.capScale(tuning: tuning, measuredFPS: fps, modeMultiplier: 1), 1, "fps \(fps)")
        }
        for fps in stride(from: 5.0, through: 120.0, by: 5.0) {
            let scale = ClickEngine.capScale(tuning: tuning, measuredFPS: fps, modeMultiplier: 1)
            XCTAssertGreaterThan(scale, 0, "fps \(fps)")
            XCTAssertLessThanOrEqual(scale, 1, "fps \(fps)")
            XCTAssertLessThanOrEqual(22.4 * scale, min(50, fps * 0.8) + 1e-9, "fps \(fps)")
        }
    }

    func testSmoothingAndDtAndCarryDense() {
        XCTAssertEqual(ClickClassification.clampedDt(rawDt: 0.016, tuning: tuning), 0.016, accuracy: 1e-9)
        XCTAssertEqual(ClickClassification.clampedDt(rawDt: 0.5, tuning: tuning), 0.1, accuracy: 1e-9)
        XCTAssertEqual(ClickClassification.clampedDt(rawDt: 0, tuning: tuning), 0, accuracy: 1e-9)
        var speed = 8.0
        var previous = speed
        for _ in 0..<120 {
            speed = ClickClassification.smoothedSpeed(
                current: speed, target: 16, dt: 1.0 / 60.0, tuning: tuning)
            XCTAssertGreaterThanOrEqual(speed, previous)
            XCTAssertLessThanOrEqual(speed, 16)
            previous = speed
        }
        XCTAssertEqual(speed, 16, accuracy: 0.01)
        var falling = 28.0
        for _ in 0..<600 {
            falling = ClickClassification.smoothedSpeed(
                current: falling, target: 16, dt: 1.0 / 60.0, tuning: tuning)
        }
        XCTAssertEqual(falling, 16, accuracy: 0.01)
        var snap = tuning
        snap.speedUpSmoothing = 0
        XCTAssertEqual(ClickClassification.smoothedSpeed(
            current: 8, target: 28, dt: 0.016, tuning: snap), 28, accuracy: 1e-9)
        XCTAssertNil(ClickClassification.displayJumpTarget(
            displayCell: 10, logical: 13.5, tuning: tuning, finalSegment: false))
        XCTAssertEqual(ClickClassification.displayJumpTarget(
            displayCell: 10, logical: 14.0, tuning: tuning, finalSegment: false), 14)
        XCTAssertNil(ClickClassification.displayJumpTarget(
            displayCell: 10, logical: 20.0, tuning: tuning, finalSegment: true))
    }

    // MARK: Stage 5 - deceleration dense

    func testDecelPlanGridDense() {
        var plans = 0
        for n in [2, 4, 6, 10] {
            for v0 in [8.0, 16, 28] {
                for targetTime in [3.0, 3.5, 4.0, 3.9, 5.2, 4.8, 6.4] {
                    for r in [0.0, 0.25, 0.5, 0.75, 1.0, 1.5, 2.5, 3.25, 5.5, 9.75] {
                        for nearMiss in [NearMiss.exact, .short, .over] {
                            let plan = DecelPlanner.plan(
                                tuning: tuning, v0: v0, targetTime: targetTime,
                                cells: n, distanceToTarget: r, nearMiss: nearMiss)
                            plans += 1
                            let laps = (plan.distance - r) / Double(n)
                            XCTAssertEqual(laps, laps.rounded(), accuracy: 1e-9,
                                           "n=\(n) v0=\(v0) T=\(targetTime) r=\(r)")
                            XCTAssertGreaterThan(plan.duration, 0)
                            XCTAssertGreaterThanOrEqual(plan.exponent, tuning.pMin - 1e-9)
                            XCTAssertLessThanOrEqual(plan.exponent, tuning.pMax + 1e-9)
                            XCTAssertEqual(plan.curveDistance,
                                           plan.distance + Double(nearMiss.rawValue),
                                           accuracy: 1e-9)
                            XCTAssertEqual(plan.correctionStep, -nearMiss.rawValue)
                            XCTAssertEqual(plan.curveEndOffset, nearMiss.rawValue)
                            if plan.candidateExists {
                                XCTAssertEqual(plan.duration, targetTime, accuracy: 1e-9)
                            }
                            let start = 200.0 - r
                            let final = DecelPlanner.finalLogical(
                                planStartLogical: start, plan: plan)
                            XCTAssertEqual(final, final.rounded(), accuracy: 1e-9)
                            XCTAssertEqual(DecelPlanner.curveEndLogical(
                                planStartLogical: start, plan: plan),
                                           final + Double(nearMiss.rawValue), accuracy: 1e-9)
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(plans, 2000)
    }

    func testDecelEdgeCasesDense() {
        for v0 in [0.0, 0.1, 0.5, 0.99] {
            for target in 0..<10 {
                let plan = DecelPlanner.plan(
                    tuning: tuning, v0: v0, targetTime: 3.5, cells: 10,
                    distanceToTarget: Double(target), nearMiss: .exact)
                XCTAssertEqual(Int(plan.distance.rounded()) % 10, target)
                XCTAssertGreaterThan(plan.duration, 0)
                XCTAssertEqual(plan.exponent, 0, accuracy: 1e-9)
            }
        }
        for badTime in [0.0, -1, Double.nan, Double.infinity] {
            let plan = DecelPlanner.plan(
                tuning: tuning, v0: 8, targetTime: badTime, cells: 2,
                distanceToTarget: 1, nearMiss: .exact)
            XCTAssertGreaterThan(plan.duration, 0, "targetTime \(badTime)")
            XCTAssertEqual(Int(plan.distance.rounded()) % 2, 1)
        }
        // Near-miss weights: single-weight tunings are deterministic.
        var onlyExact = tuning
        onlyExact.nearMissShort = 0; onlyExact.nearMissOver = 0
        var onlyShort = tuning
        onlyShort.nearMissExact = 0; onlyShort.nearMissOver = 0
        var onlyOver = tuning
        onlyOver.nearMissExact = 0; onlyOver.nearMissShort = 0
        for _ in 0..<100 {
            XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: onlyExact), .exact)
            XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: onlyShort), .short)
            XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: onlyOver), .over)
        }
        var negative = tuning
        negative.nearMissExact = -1; negative.nearMissShort = -1; negative.nearMissOver = -1
        XCTAssertEqual(DecelPlanner.pickNearMiss(tuning: negative), .exact)
        // Distribution roughly 60/20/20.
        var counts: [NearMiss: Int] = [.exact: 0, .short: 0, .over: 0]
        for _ in 0..<20000 {
            counts[DecelPlanner.pickNearMiss(tuning: tuning), default: 0] += 1
        }
        XCTAssertLessThan(abs(Double(counts[.exact] ?? 0) / 20000 - 0.6), 0.03)
        XCTAssertLessThan(abs(Double(counts[.short] ?? 0) / 20000 - 0.2), 0.03)
        XCTAssertLessThan(abs(Double(counts[.over] ?? 0) / 20000 - 0.2), 0.03)
    }

    func testCurveFractionGridDense() {
        for p in [0.0, 0.5, 1.0, 2.0, 3.0, 4.0] {
            XCTAssertEqual(DecelPlanner.curveFraction(t: 0, duration: 3.5, exponent: p), 0, accuracy: 1e-9)
            XCTAssertEqual(DecelPlanner.curveFraction(t: 3.5, duration: 3.5, exponent: p), 1, accuracy: 1e-9)
            XCTAssertEqual(DecelPlanner.curveFraction(t: -1, duration: 3.5, exponent: p), 0, accuracy: 1e-9)
            XCTAssertEqual(DecelPlanner.curveFraction(t: 99, duration: 3.5, exponent: p), 1, accuracy: 1e-9)
            var previous = -1.0
            for i in 0...70 {
                let f = DecelPlanner.curveFraction(
                    t: Double(i) / 70 * 3.5, duration: 3.5, exponent: p)
                XCTAssertGreaterThanOrEqual(f, previous, "p=\(p) i=\(i)")
                XCTAssertTrue((0...1).contains(f))
                previous = f
            }
        }
        XCTAssertEqual(DecelPlanner.curveFraction(t: 1.75, duration: 3.5, exponent: 0), 0.5, accuracy: 1e-9)
        XCTAssertEqual(DecelPlanner.curveFraction(t: 1, duration: 0, exponent: 2), 1, accuracy: 1e-9)
    }

    // MARK: Stage 6/8 - effects dense

    func testFlashGridDense() {
        for step in 0...60 {
            let t = Double(step) * 0.005
            let value = StageInvertEffect.isInverted(
                elapsed: t, continuous: false, tuning: tuning, reduceMotion: false)
            let phase = t.truncatingRemainder(dividingBy: 0.12)
            if t > 0.245 {
                XCTAssertNil(value, "t=\(t)")
            } else if t < 0.235 && abs(phase - 0.070) > 0.002 {
                // Away from the on/off boundary (floating point
                // makes the exact boundary instant unreliable).
                XCTAssertEqual(value, phase < 0.070, "t=\(t) phase=\(phase)")
            }
            // Reduce Motion never changes the flash.
            XCTAssertEqual(StageInvertEffect.isInverted(
                elapsed: t, continuous: false, tuning: tuning, reduceMotion: true), value)
            // Stage 3 holds inversion at every instant.
            XCTAssertEqual(StageInvertEffect.isInverted(
                elapsed: t, continuous: true, tuning: tuning, reduceMotion: false), true)
            XCTAssertEqual(StageInvertEffect.isInverted(
                elapsed: t, continuous: true, tuning: tuning, reduceMotion: true), true)
        }
        XCTAssertNil(StageInvertEffect.isInverted(
            elapsed: -0.001, continuous: false, tuning: tuning, reduceMotion: false))
        XCTAssertNil(StageInvertEffect.isInverted(
            elapsed: -1, continuous: true, tuning: tuning, reduceMotion: false))
    }

    func testShakeLevelsEveryCountDense() {
        for count in 0...90 {
            let level = StageEffect.shakeLevel(
                stage: 2, count: count, tuning: tuning,
                rolling: true, secondsSinceClick: 0, hold: 0.10)
            let expected: ShakeLevel = count >= 60 ? .cardinal
                : (count >= 27 ? .horizontal : .none)
            XCTAssertEqual(level, expected, "count \(count)")
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 1, count: count, tuning: tuning,
                rolling: true, secondsSinceClick: 0, hold: 0.10), .none, "stage1 \(count)")
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 3, count: count, tuning: tuning,
                rolling: true, secondsSinceClick: 0, hold: 0.10), .cardinal, "stage3 \(count)")
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 2, count: count, tuning: tuning,
                rolling: false, secondsSinceClick: 0, hold: 0.10), .none, "not rolling \(count)")
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 2, count: count, tuning: tuning,
                rolling: true, secondsSinceClick: 0.11, hold: 0.10), .none, "hold expired \(count)")
        }
        XCTAssertEqual(StageEffect.horizontalStartProgress, 0.2, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.cardinalStartProgress, 0.7, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.horizontalTravel, 1.4, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.cardinalTravel, 1.8, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.horizontalAmplitude, 0.7, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.cardinalAmplitude, 0.9, accuracy: 1e-9)
        XCTAssertTrue(ShakeLevel.none < ShakeLevel.horizontal)
        XCTAssertTrue(ShakeLevel.horizontal < ShakeLevel.cardinal)
    }

    func testShakeOffsetsDense() {
        var cardinalSeen = Set<String>()
        for step in 0..<240 {
            let t = Double(step) / 30.0
            let h = StageEffect.shakeOffset(at: t, level: .horizontal)
            XCTAssertEqual(abs(h.x), 0.7, accuracy: 1e-9, "step \(step)")
            XCTAssertEqual(h.y, 0, accuracy: 1e-9)
            XCTAssertEqual(h.x > 0, step % 2 == 0, "step \(step)")
            let c = StageEffect.shakeOffset(at: t, level: .cardinal)
            XCTAssertTrue(c.x == 0 || c.y == 0, "never diagonal step \(step)")
            XCTAssertEqual(max(abs(c.x), abs(c.y)), 0.9, accuracy: 1e-9)
            cardinalSeen.insert("\(c.x),\(c.y)")
            let none = StageEffect.shakeOffset(at: t, level: .none)
            XCTAssertEqual(none.x, 0)
            XCTAssertEqual(none.y, 0)
        }
        XCTAssertEqual(cardinalSeen.count, 4)
    }

    func testClickHoldAndEffectsLiveDense() {
        for base in [0.10, 0.2, 0.35, 0.8] {
            XCTAssertEqual(StageEffect.clickHold(lastInterval: nil, baseHold: base),
                           base, accuracy: 1e-9)
            for interval in [0.0, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.5, 1.0] {
                let hold = StageEffect.clickHold(lastInterval: interval, baseHold: base)
                XCTAssertGreaterThanOrEqual(hold, base, "base \(base) interval \(interval)")
                XCTAssertLessThanOrEqual(hold, base + 0.15 + 1e-9)
            }
        }
        XCTAssertEqual(StageEffect.clickHold(lastInterval: nil, baseHold: 0.01), 0.1, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: nil, baseHold: 5), 0.8, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.12, baseHold: 0.10), 0.216, accuracy: 1e-9)
        for since in [0.0, 0.05, 0.10, 0.11, 0.5] {
            XCTAssertEqual(StageEffect.effectsLive(
                rolling: true, secondsSinceClick: since, hold: 0.10), since <= 0.10)
            XCTAssertFalse(StageEffect.effectsLive(
                rolling: false, secondsSinceClick: since, hold: 0.10))
            XCTAssertEqual(StageEffect.inversionActive(
                stage: 3, rolling: true, secondsSinceClick: since, hold: 0.10), since <= 0.10)
            XCTAssertFalse(StageEffect.inversionActive(
                stage: 2, rolling: true, secondsSinceClick: since, hold: 0.10))
        }
    }

    func testReactionPulseGridDense() {
        XCTAssertEqual(Reaction.none.pulseCount, 1)
        XCTAssertEqual(Reaction.light.pulseCount, 2)
        XCTAssertEqual(Reaction.strong.pulseCount, 3)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .none, tuning: tuning), 0.12, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .light, tuning: tuning), 0.69, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.totalDuration(reaction: .strong, tuning: tuning), 1.26, accuracy: 1e-9)
        // Each pulse peaks at its midpoint and rests in the gap.
        for pulse in 0..<3 {
            let start = Double(pulse) * (0.12 + 0.45)
            XCTAssertEqual(ReactionPulse.value(elapsed: start, tuning: tuning), 0, accuracy: 1e-9)
            XCTAssertEqual(ReactionPulse.value(elapsed: start + 0.06, tuning: tuning), 1, accuracy: 1e-9)
            XCTAssertEqual(ReactionPulse.value(elapsed: start + 0.12, tuning: tuning), 0, accuracy: 0.01)
            XCTAssertEqual(ReactionPulse.value(elapsed: start + 0.30, tuning: tuning), 0, accuracy: 1e-9)
        }
        for step in 0...252 {
            let t = Double(step) * 0.005
            let value = ReactionPulse.value(elapsed: t, tuning: tuning)
            XCTAssertTrue((0...1).contains(value), "t=\(t)")
        }
        XCTAssertEqual(ReactionPulse.value(elapsed: -1, tuning: tuning), 0)
        var zeroDuration = tuning
        zeroDuration.reactionDuration = 0
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: zeroDuration), 0)
        // Curve exponent: sharper rises faster, peak unchanged.
        var sharp = tuning; sharp.reactionCurveExponent = 0.5
        var soft = tuning; soft.reactionCurveExponent = 4.0
        XCTAssertGreaterThan(ReactionPulse.value(elapsed: 0.02, tuning: sharp),
                             ReactionPulse.value(elapsed: 0.02, tuning: tuning))
        XCTAssertLessThan(ReactionPulse.value(elapsed: 0.02, tuning: soft),
                          ReactionPulse.value(elapsed: 0.02, tuning: tuning))
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: sharp), 1, accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.06, tuning: soft), 1, accuracy: 1e-9)
    }

    // MARK: Stage 7 - dice orientation dense

    func testDiceOrientationDense() {
        XCTAssertEqual(DiceOrientation.allOrientations.count, 24)
        XCTAssertEqual(Set(DiceOrientation.allOrientations.map { "\($0.top),\($0.front)" }).count, 24)
        for start in DiceOrientation.allOrientations {
            XCTAssertEqual(start.top + start.bottom, 7)
            XCTAssertEqual(start.front + start.back, 7)
            XCTAssertEqual(start.left + start.right, 7)
            XCTAssertEqual(Set([start.top, start.front, start.bottom,
                                start.back, start.left, start.right]),
                           Set(1...6))
            XCTAssertEqual(start.verticalCycle,
                           [start.top, start.front, start.bottom, start.back])
            XCTAssertEqual(Set(start.verticalCycle).count, 4)
            var up = start
            up.rollUp()
            XCTAssertNotEqual(up.top, start.top)
            XCTAssertNotEqual(up.top, start.bottom)
            var backDown = up
            backDown.rollDown()
            XCTAssertEqual(backDown, start)
            var down = start
            down.rollDown()
            var backUp = down
            backUp.rollUp()
            XCTAssertEqual(backUp, start)
            for target in 1...6 {
                var prepared = start
                prepared.prepareVertical(target: target)
                XCTAssertTrue(prepared.verticalCycle.contains(target),
                              "\(start) -> \(target)")
            }
            var cycle = start
            for _ in 0..<4 { cycle.rollUp() }
            XCTAssertEqual(cycle, start)
            cycle = start
            for _ in 0..<4 { cycle.rollDown() }
            XCTAssertEqual(cycle, start)
        }
    }

    // MARK: Settings clamps / persistence dense

    func testSettingsClampsDense() {
        for minutes in [-10.0, 0, 0.5, 1, 10, 30, 60, 61, 600] {
            XCTAssertEqual(SettingsClamp.autoRollMinutes(minutes),
                           min(60, max(1, minutes)), accuracy: 1e-9, "\(minutes)")
        }
        XCTAssertEqual(SettingsClamp.autoRollMinutes(.nan), 10, accuracy: 1e-9)
        XCTAssertEqual(SettingsClamp.autoRollMinutes(.infinity), 10, accuracy: 1e-9)
        for value in [-99, -1, 0, 7, 42, 99, 100, 999] {
            XCTAssertEqual(SettingsClamp.digitBound(value), min(99, max(0, value)))
        }
        XCTAssertEqual(SettingsClamp.digitRange(min: 0, max: 99), 0...99)
        XCTAssertEqual(SettingsClamp.digitRange(min: 99, max: 0), 0...99)
        XCTAssertEqual(SettingsClamp.digitRange(min: 7, max: 13), 7...13)
        XCTAssertEqual(SettingsClamp.digitRange(min: -5, max: 150), 0...99)
        XCTAssertEqual(SettingsClamp.digitRange(min: 50, max: 50), 50...50)
    }

    func testNumberFormatAllValuesDense() throws {
        let format = TwoDigitNumberFormat()
        for value in 0...99 {
            let text = format.format(value)
            XCTAssertEqual(text.count, 2, "\(value)")
            XCTAssertEqual(try format.parseStrategy.parse(text), value)
            XCTAssertEqual(try format.parseStrategy.parse(String(value)), value)
        }
        XCTAssertEqual(format.format(-5), "00")
        XCTAssertEqual(format.format(150), "99")
        XCTAssertEqual(try format.parseStrategy.parse(" 7 "), 7)
        XCTAssertEqual(try format.parseStrategy.parse("-3"), 0)
        XCTAssertEqual(try format.parseStrategy.parse("150"), 99)
        XCTAssertThrowsError(try format.parseStrategy.parse("abc"))
        XCTAssertThrowsError(try format.parseStrategy.parse(""))
    }

    func testTuningJSONPerFieldDense() throws {
        var custom = tuning
        custom.tFast = 0.25
        custom.baseSpeed = 10
        custom.invertOnTime = 0.09
        let data = try JSONEncoder().encode(custom)
        let roundTrip = try JSONDecoder().decode(Tuning.self, from: data)
        XCTAssertEqual(roundTrip.tFast, 0.25, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.baseSpeed, 10, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.invertOnTime, 0.09, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.schemaVersion, Tuning.currentSchemaVersion)
        // Easter-egg fields keep baked defaults after decode.
        XCTAssertEqual(roundTrip.finalSymbolHold, 0.5, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.reactionDuration, 0.12, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.reactionPulseGap, 0.45, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.reactionCurveExponent, 2.30, accuracy: 1e-9)
        XCTAssertEqual(roundTrip.flashReleaseHold, 0.10, accuracy: 1e-9)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any])
        // Corrupting any single field falls back for that field
        // only; the rest of the tuning survives.
        for key in object.keys {
            var mutated = object
            mutated[key] = "corrupt"
            let mutatedData = try JSONSerialization.data(withJSONObject: mutated)
            let decoded = try JSONDecoder().decode(Tuning.self, from: mutatedData)
            XCTAssertTrue(decoded.validate().isEmpty, "corrupt \(key)")
            if key != "tFast" {
                XCTAssertEqual(decoded.tFast, 0.25, accuracy: 1e-9, "corrupt \(key) keeps tFast")
            }
        }
        // Removing any single field likewise.
        for key in object.keys {
            var mutated = object
            mutated.removeValue(forKey: key)
            let mutatedData = try JSONSerialization.data(withJSONObject: mutated)
            let decoded = try JSONDecoder().decode(Tuning.self, from: mutatedData)
            XCTAssertTrue(decoded.validate().isEmpty, "missing \(key)")
            if key == "schemaVersion" {
                XCTAssertEqual(decoded.schemaVersion, 0)
            }
        }
        // Unknown legacy keys are ignored.
        var legacy = object
        legacy["stripeEnterSpeed"] = 30
        legacy["soundEnabled"] = true
        let legacyData = try JSONSerialization.data(withJSONObject: legacy)
        let legacyDecoded = try JSONDecoder().decode(Tuning.self, from: legacyData)
        XCTAssertEqual(legacyDecoded.tFast, 0.25, accuracy: 1e-9)
        XCTAssertTrue(tuning.swiftSource.contains("8"))
        XCTAssertEqual(tuning.modeMultiplier(.dice), 1, accuracy: 1e-9)
        var withMultiplier = tuning
        withMultiplier.modeSpeedMultiplier["dice"] = 1.5
        XCTAssertEqual(withMultiplier.modeMultiplier(.dice), 1.5, accuracy: 1e-9)
        XCTAssertEqual(withMultiplier.modeMultiplier(.ox), 1, accuracy: 1e-9)
    }

    func testTrackDisplayIndexDense() {
        for cells in [2, 4, 6, 10] {
            for displayCell in stride(from: -25, through: 25, by: 1) {
                let track = Track(cells: cells, targetIndex: 0,
                                  displayCell: displayCell)
                XCTAssertTrue((0..<cells).contains(track.displayIndex),
                              "cells \(cells) display \(displayCell)")
                XCTAssertEqual(track.displayIndex,
                               ((displayCell % cells) + cells) % cells)
            }
        }
        let fresh = Track(cells: 2, targetIndex: 1)
        XCTAssertEqual(fresh.logical, 0)
        XCTAssertEqual(fresh.displayCell, 0)
        XCTAssertNil(fresh.plan)
        XCTAssertFalse(fresh.done)
    }

    func testReelSetupDense() {
        XCTAssertEqual(ReelSetupBuilder.setup(for: .yesNo(true)).targetIndices, [0])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .yesNo(false)).targetIndices, [1])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .ox(true)).sequences, [["O", "X"]])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .ox(false)).targetIndices, [1])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .upDown(true)).sequences, [["UP", "DOWN"]])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .leftRight(true)).targetIndices, [1])
        XCTAssertEqual(ReelSetupBuilder.setup(for: .leftRight(false)).targetIndices, [0])
        for face in 1...6 {
            let setup = ReelSetupBuilder.setup(for: .dice(face))
            XCTAssertEqual(setup.reelCount, 1)
            XCTAssertEqual(setup.cellsPerReel, [4])
            XCTAssertEqual(setup.targetIndices, [face - 1])
            XCTAssertEqual(setup.sequences, [["D1", "D2", "D3", "D4", "D5", "D6"]])
        }
        for value in 0...99 {
            let setup = ReelSetupBuilder.setup(for: .digits(value))
            XCTAssertEqual(setup.reelCount, 2, "\(value)")
            XCTAssertEqual(setup.cellsPerReel, [10, 10], "\(value)")
            XCTAssertEqual(setup.targetIndices, [value / 10, value % 10], "\(value)")
            XCTAssertEqual(setup.sequences[0], (0...9).map(String.init))
            XCTAssertEqual(setup.sequences[1], (0...9).map(String.init))
        }
        XCTAssertEqual(ReelSetupBuilder.digitDelayBounds(tuning: tuning), 0.2...0.8)
        var inverted = tuning
        inverted.digitStopDelayMin = 0.8
        inverted.digitStopDelayMax = 0.2
        XCTAssertEqual(ReelSetupBuilder.digitDelayBounds(tuning: inverted), 0.2...0.8)
    }

    func testPulseCurveExactValuesAndEffectSetRelease() {
        // Curve exponent 2.30 pinned by exact values, not only
        // monotonic comparison: quarter point is sin(pi/4)^2.30.
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.03, tuning: tuning),
                       pow(sin(Double.pi / 4), 2.30), accuracy: 1e-9)
        XCTAssertEqual(ReactionPulse.value(elapsed: 0.09, tuning: tuning),
                       pow(sin(3 * Double.pi / 4), 2.30), accuracy: 1e-9)
        // Flash release lower bound: fast clicking releases at
        // the baked 0.10s base, not the adaptive extension.
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.01, baseHold: 0.10),
                       0.10, accuracy: 1e-9)
        XCTAssertEqual(StageEffect.clickHold(lastInterval: 0.05, baseHold: 0.10),
                       0.10, accuracy: 1e-9)
        // Inversion and shake are one set: both live inside the
        // hold and both gone just past it, at the same instant.
        let hold = StageEffect.clickHold(lastInterval: 0.05, baseHold: 0.10)
        for since in [0.0, 0.05, 0.10] {
            XCTAssertTrue(StageEffect.inversionActive(
                stage: 3, rolling: true, secondsSinceClick: since, hold: hold))
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 3, count: 79, tuning: tuning, rolling: true,
                secondsSinceClick: since, hold: hold), .cardinal)
        }
        for since in [0.11, 0.2, 0.5] {
            XCTAssertFalse(StageEffect.inversionActive(
                stage: 3, rolling: true, secondsSinceClick: since, hold: hold))
            XCTAssertEqual(StageEffect.shakeLevel(
                stage: 3, count: 79, tuning: tuning, rolling: true,
                secondsSinceClick: since, hold: hold), .none)
        }
        // Stage 3 shake amplitude is the full 1.8pt cardinal.
        XCTAssertEqual(StageEffect.cardinalAmplitude * 2, 1.8, accuracy: 1e-9)
    }

    func testSpeedSlidersDefaultsAndEffect() {
        // Baked defaults re-dialed 2026-12-23: Stage speed
        // 0.80 (stage entry 12.8 / 22.4), Click accel 0.35,
        // Accel curve 0.90.
        XCTAssertEqual(tuning.stageSpeedScale, 0.80, accuracy: 1e-9)
        XCTAssertEqual(tuning.microAccelMaxRatio, 0.35, accuracy: 1e-9)
        XCTAssertEqual(tuning.accelCurveExponent, 0.90, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultStageSpeed, 0.80, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultClickAccel, 0.35, accuracy: 1e-9)
        XCTAssertEqual(AppModel.tuningDefaultAccelCurve, 0.90, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedGroup.stageSpeedScale, 0.80, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedGroup.microAccelMaxRatio, 0.35, accuracy: 1e-9)
        XCTAssertEqual(tuning.speedGroup.accelCurveExponent, 0.90, accuracy: 1e-9)
        let stage2Entry = ClickEngine(tuning: tuning, count: 13, stage: 2, startTime: 0)
        let stage3Entry = ClickEngine(tuning: tuning, count: 79, stage: 3, startTime: 0)
        XCTAssertEqual(stage2Entry.targetSpeed(capScale: 1), 12.8, accuracy: 1e-9)
        XCTAssertEqual(stage3Entry.targetSpeed(capScale: 1), 22.4, accuracy: 1e-9)
        let stage2Late = ClickEngine(tuning: tuning, count: 78, stage: 2, startTime: 0)
        XCTAssertEqual(stage2Late.targetSpeed(capScale: 1),
                       12.8 + (22.4 - 12.8) * 0.35 * pow(65.0 / 66.0, 0.90),
                       accuracy: 1e-9)
        // Effect checks below isolate one slider at a time
        // from the old neutral baseline (1.00 / 0.50 / 1.00).
        var neutral = tuning
        neutral.stageSpeedScale = 1.0
        neutral.microAccelMaxRatio = 0.5
        neutral.accelCurveExponent = 1.0
        // Stage click thresholds never move with the sliders.
        XCTAssertEqual(tuning.stage2Threshold, 13)
        XCTAssertEqual(tuning.stage3Threshold, 79)

        // Stage speed scale moves BOTH entry speeds together:
        // 0.8125 takes stage 2 entry 16 -> 13, stage 3 28 -> 22.75.
        var scaled = neutral
        scaled.stageSpeedScale = 0.8125
        let scaled2 = ClickEngine(tuning: scaled, count: 13, stage: 2, startTime: 0)
        let scaled3 = ClickEngine(tuning: scaled, count: 79, stage: 3, startTime: 0)
        XCTAssertEqual(scaled2.targetSpeed(capScale: 1), 13, accuracy: 1e-9)
        XCTAssertEqual(scaled3.targetSpeed(capScale: 1), 22.75, accuracy: 1e-9)
        XCTAssertEqual(scaled.cellsPerSecond(stage: .two), 13, accuracy: 1e-9)
        XCTAssertEqual(scaled.cellsPerSecond(stage: .three), 22.75, accuracy: 1e-9)
        XCTAssertEqual(scaled.cellsPerSecond(stage: .one), 8, accuracy: 1e-9)
        XCTAssertEqual(ClickEngine.capScale(tuning: scaled, measuredFPS: 30,
                                            modeMultiplier: 1), 1, accuracy: 1e-9)

        // Click accel ratio: 0 = flat within the stage,
        // 1 = full rise to the next stage speed at progress 1.
        var flat = neutral
        flat.microAccelMaxRatio = 0
        let flatMid = ClickEngine(tuning: flat, count: 46, stage: 2, startTime: 0)
        XCTAssertEqual(flatMid.targetSpeed(capScale: 1), 16, accuracy: 1e-9)
        var full = neutral
        full.microAccelMaxRatio = 1
        let fullMid = ClickEngine(tuning: full, count: 46, stage: 2, startTime: 0)
        XCTAssertEqual(fullMid.targetSpeed(capScale: 1), 22, accuracy: 1e-9)

        // Accel curve: exponent 2 at progress 0.5 applies 0.25
        // (slower early); exponent 0.5 applies sqrt(0.5).
        var curved = neutral
        curved.accelCurveExponent = 2
        let curvedMid = ClickEngine(tuning: curved, count: 46, stage: 2, startTime: 0)
        XCTAssertEqual(curvedMid.targetSpeed(capScale: 1), 17.5, accuracy: 1e-9)
        curved.accelCurveExponent = 0.5
        let curvedMid2 = ClickEngine(tuning: curved, count: 46, stage: 2, startTime: 0)
        XCTAssertEqual(curvedMid2.targetSpeed(capScale: 1),
                       16 + 6 * sqrt(0.5), accuracy: 1e-9)
        // Curve endpoints are pinned: progress 0 and 1 are
        // unchanged by any exponent.
        curved.accelCurveExponent = 3
        let curvedStart = ClickEngine(tuning: curved, count: 13, stage: 2, startTime: 0)
        XCTAssertEqual(curvedStart.targetSpeed(capScale: 1), 16, accuracy: 1e-9)
    }

    func testSpeedSliderRangesSanitizedAndValidated() {
        var bad = tuning
        bad.stageSpeedScale = 99
        bad.accelCurveExponent = .nan
        bad.microAccelMaxRatio = 2
        XCTAssertFalse(bad.validate().isEmpty)
        let clean = bad.sanitized()
        XCTAssertEqual(clean.stageSpeedScale, 0.80, accuracy: 1e-9)
        XCTAssertEqual(clean.accelCurveExponent, 0.90, accuracy: 1e-9)
        XCTAssertEqual(clean.microAccelMaxRatio, 0.35, accuracy: 1e-9)
        XCTAssertTrue(clean.validate().isEmpty, "\(clean.validate())")
        // Slider-range extremes pass through untouched.
        var edge = tuning
        edge.stageSpeedScale = 0.5
        edge.accelCurveExponent = 3
        edge.microAccelMaxRatio = 0
        XCTAssertEqual(edge.sanitized(), edge)
        XCTAssertTrue(edge.validate().isEmpty, "\(edge.validate())")
    }
}
