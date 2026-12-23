import Foundation

// MARK: - RollEngine: click input / roll start

extension RollEngine {
    // MARK: Click input

    /// One left click (or an auto-roll firing). From idle or
    /// settled it starts a roll with a predetermined result;
    /// while rolling it feeds the click chain; while
    /// decelerating it is ignored, lastClickTime untouched.
    /// `resultOverride` exists for tests; the app passes nil
    /// and the result is drawn here, once, before any click
    /// can influence it.
    mutating func click(now wallNow: Double, auto: Bool,
                        requestedMode: GameMode,
                        digitRange: ClosedRange<Int>,
                        resultOverride: RollResult? = nil) -> [RollEngineEvent] {
        // A click arriving right after a long frame freeze
        // (before the timer tick that would pause it) gets
        // the same pause treatment, so the frozen seconds do
        // not count as click interval. The threshold sits
        // above tBreak: with ticks running normally the gap
        // since the last tick is one frame, however long the
        // user waits between clicks.
        if state != .idle, hasTickedSinceRollStart,
           wallNow - lastTick > tuning.tBreak + tuning.dtCap {
            pausedDuration += (wallNow - lastTick) - tuning.dtCap
            lastTick = wallNow
        }
        let now = animationTime(wallNow: wallNow)
        switch state {
        case .idle, .settled:
            if activeMode != requestedMode { activeMode = requestedMode }
            return startRoll(at: now, wallNow: wallNow, auto: auto,
                             digitRange: digitRange,
                             resultOverride: resultOverride)
        case .rolling:
            let previousInterval = lastClickInterval
            lastClickInterval = now - lastClickTime
            lastClickTime = now
            guard var engine = clickEngine else { return [] }
            let event = engine.click(at: now)
            clickEngine = engine
            // Latch the shake level the instant a threshold (20%
            // horizontal, then >70% cardinal) is crossed, in the
            // click handler itself — not only when the next render
            // tick happens to observe it — so a penalty click right
            // after can never un-trigger or downgrade it.
            let reached = StageEffect.shakeLevel(
                stage: engine.stage, count: engine.count,
                tuning: tuning, rolling: true, secondsSinceClick: 0)
            if reached > latchedShakeLevel { latchedShakeLevel = reached }
            if let stageUp = event.stageUp {
                // Stage 2: inversion flashes. Stage 3: inversion holds.
                stageInvertStart = now
                stageInvertContinuous = stageUp >= 3
                blinkStart = nil
            } else if event.penaltyApplied {
                // Judge by the clock, not by whether a render
                // happened to clear the latch: a stage-2 flash
                // that already finished (or a stage-3 hold that
                // already released during the click gap) must
                // not suppress the penalty blink.
                if let start = stageInvertStart {
                    let stillActive: Bool
                    if stageInvertContinuous {
                        let hold = StageEffect.clickHold(
                            lastInterval: previousInterval,
                            baseHold: tuning.flashReleaseHold)
                        stillActive = (lastClickInterval ?? 0) <= hold
                    } else {
                        stillActive = StageInvertEffect.isInverted(
                            elapsed: now - start, continuous: false,
                            tuning: tuning, reduceMotion: false) != nil
                    }
                    if !stillActive {
                        stageInvertStart = nil
                        stageInvertContinuous = false
                    }
                }
                if stageInvertStart == nil { blinkStart = now }
            }
            if event.penaltyDecel { enterDeceleration(at: now, penalty: true) }
            return []
        case .decelerating:
            return [] // ignored, lastClickTime untouched
        }
    }

    private mutating func startRoll(at now: Double, wallNow: Double, auto: Bool,
                                    digitRange: ClosedRange<Int>,
                                    resultOverride: RollResult?) -> [RollEngineEvent] {
        guard Entitlements.isAvailable(mode) else { return [.rollUnavailable] }
        // One tuning snapshot for the whole roll; slider
        // changes from here on apply to the next roll.
        rollTuning = pendingTuning
        isAutoRoll = auto
        result = resultOverride ?? RollResult.draw(mode: mode, digitRange: digitRange,
                                                   randomness: randomness) // predetermined; clicks never change it
        state = .rolling
        rollStartTime = now
        lastClickTime = now
        lastClickInterval = nil
        lastTick = wallNow
        hasTickedSinceRollStart = false
        clickEngine = ClickEngine(tuning: tuning, startTime: now)
        // The FPS/absolute ceiling applies to the actual
        // speed from the first frame, not only to the target.
        currentSpeed = min(tuning.baseSpeed * tuning.modeMultiplier(mode),
                           ClickEngine.speedCap(tuning: tuning,
                                                measuredFPS: measuredFPS))
        blinkStart = nil; stageInvertStart = nil; stageInvertContinuous = false; latchedShakeLevel = .none
        decelBeginAt = nil
        reaction = .none
        lastDisplayAdvance = []
        setupTracks()
        return [.rollStarted]
    }

    private mutating func setupTracks() {
        guard let result else { return }
        // Reel layout (sequences / cells / targets) comes from
        // the pure ReelSetupBuilder; only the random start
        // positions and dice tumbling live here. Dice keeps
        // targetIndex 0 while tumbling and resolves its real
        // settling sequence at deceleration entry.
        let setup = ReelSetupBuilder.setup(for: result)
        sequences = setup.sequences
        if case .dice(let face) = result {
            // Start the 3D roll from the face already on
            // screen (settled result / idle symbol), so the
            // first tumble step is a physical roll from it
            // instead of a jump to a stale orientation.
            if let shown = idleSymbols.first, shown.hasPrefix("D"),
               let shownFace = Int(shown.dropFirst()),
               (1...6).contains(shownFace), shownFace != diceOrientation.top {
                let front = (diceOrientation.front != shownFace
                             && diceOrientation.front != 7 - shownFace)
                    ? diceOrientation.front
                    : (shownFace == 1 || shownFace == 6 ? 2 : 1)
                diceOrientation = DiceOrientation(top: shownFace, front: front)
            }
            diceRoll = DiceRoll(initial: diceOrientation, targetFace: face,
                                directionA: randomness.bool(),
                                leftFirst: randomness.bool())
            diceTumbling = true
            tracks = [Track(cells: setup.cellsPerReel[0],
                            targetIndex: 0, logical: 0)]
        } else {
            diceRoll = nil
            tracks = setup.cellsPerReel.indices.map { i in
                Track(cells: setup.cellsPerReel[i],
                      targetIndex: setup.targetIndices[i],
                      logical: randomness.doubleBelow(Double(setup.cellsPerReel[i])))
            }
        }
        for i in tracks.indices { tracks[i].displayCell = Int(floor(tracks[i].logical)) }
    }
}
