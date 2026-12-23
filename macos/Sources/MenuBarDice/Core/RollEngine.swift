import Foundation

// MARK: - Roll state machine (Core)
//
// The whole roll lifecycle lives in Core, screen-free: click
// chain, stage transitions, speed smoothing, deceleration
// planning and landing (including the near-miss step),
// settled reaction, and the stage-effect timing state
// (inversion / shake latch / penalty blink). AppController
// only forwards input (clicks, timer ticks, mode changes)
// and renders what this engine reports, reacting to the
// events below for timer and auto-roll management.
//
// Every formula and timing is the one the app shipped with:
// stage entry speeds 8/12.8/22.4, Flash 0.070 / 0.050 / 0.10
// (stage 3 holds inversion), shake 1.4pt from count 27 and
// 1.8pt from count 60, pulse settle 0.5 / curve 2.30 /
// duration 0.12 / gap 0.45. Extracting the engine changed
// where the code lives, not what it computes, so a new mode
// only needs a GameMode case, a ReelSetupBuilder layout, a
// result draw, and a renderer glyph — the roll flow itself
// is mode-agnostic.

// File layout: this file holds the types and stored state;
// RollEngine+Mode / +Click / +Tick / +Deceleration /
// +Effects hold the methods by responsibility. Stored
// properties are internal (not private(set)) only so those
// same-module extension files can write them, the same
// pattern AppController's extension files use; the App
// layer still only forwards input and reads presentation
// state. Formulas and timings are unchanged by the split.

enum RollState { case idle, rolling, decelerating, settled }

struct Track {
    var cells: Int
    var targetIndex: Int
    var logical: Double = 0
    var displayCell: Int = 0
    var plan: DecelPlan? = nil
    var planStartLogical: Double = 0
    var planStartTime: Double = 0
    var delayUntil: Double = 0
    var curveDoneAt: Double? = nil
    var finalShownAt: Double? = nil // when the final symbol first reached the screen
    var done = false
    var displayIndex: Int { ((displayCell % cells) + cells) % cells }
}

/// Injectable randomness. The system instance calls the same
/// uniform generators in the same places as before; tests
/// substitute deterministic closures so click scenarios and
/// landings can be replayed exactly. The predetermined
/// result itself can also be injected at click time.
struct RollRandomness {
    var bool: () -> Bool
    var intInRange: (ClosedRange<Int>) -> Int
    var intBelow: (Int) -> Int
    var doubleInRange: (ClosedRange<Double>) -> Double
    var doubleBelow: (Double) -> Double

    static var system: RollRandomness {
        RollRandomness(
            bool: { Bool.random() },
            intInRange: { Int.random(in: $0) },
            intBelow: { Int.random(in: 0..<$0) },
            doubleInRange: { Double.random(in: $0) },
            doubleBelow: { Double.random(in: 0..<$0) })
    }
}

/// Side effects the App layer must perform for the engine:
/// timer start/stop/rate and auto-roll timer management.
enum RollEngineEvent: Equatable {
    case rollStarted      // stop auto-roll timer, start 60 Hz tick, render
    case rollUnavailable  // mode not available: re-arm auto-roll timer
    case settled          // re-arm auto-roll timer, tick at 120 Hz
    case becameIdle       // stop tick; App checks mode/range leftovers
    case idleTimerStop    // tick fired while idle: stop it
}

struct RollTickOutcome {
    var events: [RollEngineEvent] = []
    var shouldRender = false
}

/// Stage-effect presentation for one rendered frame,
/// computed (and latched) by the engine.
struct RollEffectFrame {
    var inverted: Bool? = nil
    var shakeOffsetX: Double = 0
    var shakeOffsetY: Double = 0
    var blinkAlpha: Double? = nil
}

struct RollEngine {
    /// Latest tuning from the App layer, refreshed before
    /// every interaction. A roll never reads this directly:
    /// startRoll copies it into `rollTuning` and the whole
    /// roll (click chain, speed cap, deceleration, effects,
    /// settled reaction) runs on that one snapshot, so
    /// changing a slider mid-roll cannot mix two tunings in
    /// one roll. The new values apply from the next roll.
    var pendingTuning: Tuning
    var rollTuning: Tuning? = nil
    var tuning: Tuning {
        get { rollTuning ?? pendingTuning }
        set { pendingTuning = newValue }
    }
    var randomness: RollRandomness
    var activeMode: GameMode
    var mode: GameMode { activeMode }

    var state: RollState = .idle
    var tracks: [Track] = []
    var sequences: [[String]] = [] // per-track symbol by cell index
    var result: RollResult?
    var clickEngine: ClickEngine?
    var rollStartTime: Double = 0
    var lastClickTime: Double = 0
    var lastClickInterval: Double? = nil // for the adaptive effect hold
    /// Wall time of the last tick (the App timer's clock).
    var lastTick: Double
    /// Accumulated paused seconds: wall time that must not
    /// advance the animation. When a frame stalls longer
    /// than dtCap (UI freeze, sleep), the excess is added
    /// here instead of being integrated, so deceleration
    /// and the reaction resume where they left off rather
    /// than skipping to the result. Every internal time
    /// (roll start, clicks, plan starts, settled) is on
    /// this one animation clock: wall - pausedDuration.
    var pausedDuration: Double = 0
    /// Whether the timer has ticked since this roll started.
    /// The click-after-freeze pause only applies then: with
    /// no ticks at all there is no frame clock to freeze.
    var hasTickedSinceRollStart = false
    func animationTime(wallNow: Double) -> Double { wallNow - pausedDuration }
    /// Rolling speed only: set at roll start, smoothed in
    /// updateSpeed, read by advanceRolling and captured into
    /// decelEntrySpeed when deceleration begins. Deceleration
    /// itself follows each track's plan, so it never writes
    /// this (a shared write there was dead and misleading
    /// with two Number tracks).
    var currentSpeed: Double = 0
    var decelEntrySpeed: Double = 0
    var decelBeginAt: Double? = nil // penalty-decel min-time wait
    var measuredFPS: Double = 60
    var blinkStart: Double? = nil
    var stageInvertStart: Double? = nil // stage 2: flashes; stage 3: holds inverted
    var stageInvertContinuous = false
    var latchedShakeLevel: ShakeLevel = .none // highest shake level reached this roll
    var settledAt: Double = 0
    var reaction: Reaction = .none
    /// One short, sharp grow-shrink pulse per count: none 1, light 2,
    /// strong 3. Each pulse is tuning.reactionDuration (0.12s),
    /// with a rest gap (tuning.reactionPulseGap, 0.45s) between
    /// consecutive pulses so repeats read as separate pops.
    /// No trailing gap.
    var reactionDuration: Double {
        ReactionPulse.totalDuration(reaction: reaction, tuning: tuning)
    }
    var isAutoRoll = false
    var diceOrientation = DiceOrientation(top: 1, front: 2)
    var diceTumbling = false
    /// 3D dice roll plan for the current Dice-mode roll:
    /// orientation tracking while tumbling, reverse-planned
    /// settling sequence at deceleration entry. Nil outside
    /// Dice rolls.
    var diceRoll: DiceRoll? = nil
    var idleSymbols: [String] = ["D5"]
    var lastDisplayAdvance: [Double] = []

    init(tuning: Tuning = Tuning(), mode: GameMode = .dice,
         randomness: RollRandomness = .system, now: Double = 0) {
        pendingTuning = tuning
        self.randomness = randomness
        activeMode = mode
        lastTick = now
    }

    /// Wake / unlock / menu close: the time the app was not
    /// ticking is paused time, so the animation clock (and
    /// the next tick's dt) does not integrate it.
    mutating func resetTickClock(now: Double) {
        if state != .idle { pausedDuration += max(0, now - lastTick) }
        lastTick = now
    }
}
