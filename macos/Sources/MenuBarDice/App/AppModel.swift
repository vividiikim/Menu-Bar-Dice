import SwiftUI
import AppKit

final class AppModel: ObservableObject {
    @Published var mode: GameMode { didSet { save(); if oldValue != mode { onModeChange?() } } }
    @Published var autoRollEnabled: Bool { didSet { save(); onAutoRollChange?() } }
    @Published var autoRollMinutes: Double { didSet { save(); onAutoRollChange?() } }
    /// User-configurable range for the Number mode (within 0...99).
    @Published var digitMin: Int { didSet { save(); onDigitRangeChange?() } }
    @Published var digitMax: Int { didSet { save(); onDigitRangeChange?() } }
    var digitRange: ClosedRange<Int> {
        SettingsClamp.digitRange(min: digitMin, max: digitMax)
    }
    @Published var tuning: Tuning { didSet { save() } }

    // Transient Settings UI state, kept on the model instead
    // of State in the view: this toolchain's Command Line
    // Tools are missing the SwiftUIMacros plugin, so the
    // State macro fails to compile ("external macro
    // implementation type 'SwiftUIMacros.StateMacro' could
    // not be found"). @Published on an ObservableObject needs
    // no macro plugin. None of these are saved (save() does
    // not write them), and changing intervalDraft does not
    // save or restart the auto-roll timer.
    /// Draft for the interval slider: dragging updates only
    /// this; autoRollMinutes is committed once on drag end
    /// or via the stepper, so the slider does not stutter
    /// through a save + timer reset per tick.
    @Published var intervalDraft: Double = 10
    /// Easter egg: 30 rapid clicks on the "Follows system"
    /// row reveal the Temporary Tuning sliders.
    @Published var showTemporaryTuning = false
    var followSystemClicks = 0
    var lastFollowSystemClick: Date?

    /// Baked-in Temporary Tuning defaults (the dialed-in
    /// feel). "Reset to Default" in the easter-egg section
    /// returns all ten sliders to exactly these values.
    static let tuningDefaultSettleWait = 0.5
    static let tuningDefaultPulseCurve = 2.30
    static let tuningDefaultPulseDuration = 0.12
    static let tuningDefaultPulseGap = 0.45
    static let tuningDefaultFlashOn = 0.070
    static let tuningDefaultFlashOff = 0.050
    static let tuningDefaultFlashRelease = 0.10
    static let tuningDefaultStageSpeed = 0.80
    static let tuningDefaultClickAccel = 0.35
    static let tuningDefaultAccelCurve = 0.90

    /// Hide the easter-egg tuning section and forget any
    /// partial 30-click count. Called when Settings closes,
    /// when it (re)opens, and from the "Hide Tuning" button,
    /// so the section never stays revealed across closes.
    func hideTemporaryTuning() {
        followSystemClicks = 0
        lastFollowSystemClick = nil
        if showTemporaryTuning { showTemporaryTuning = false }
    }

    /// Return the ten Temporary Tuning values to the
    /// baked-in defaults. Mutating tuning triggers save(),
    /// so the defaults persist across relaunch.
    func resetTemporaryTuningToDefault() {
        tuning.finalSymbolHold = Self.tuningDefaultSettleWait
        tuning.reactionCurveExponent = Self.tuningDefaultPulseCurve
        tuning.reactionDuration = Self.tuningDefaultPulseDuration
        tuning.reactionPulseGap = Self.tuningDefaultPulseGap
        tuning.invertOnTime = Self.tuningDefaultFlashOn
        tuning.invertOffTime = Self.tuningDefaultFlashOff
        tuning.flashReleaseHold = Self.tuningDefaultFlashRelease
        tuning.stageSpeedScale = Self.tuningDefaultStageSpeed
        tuning.microAccelMaxRatio = Self.tuningDefaultClickAccel
        tuning.accelCurveExponent = Self.tuningDefaultAccelCurve
    }

    var onModeChange: (() -> Void)?
    var onAutoRollChange: (() -> Void)?
    var onDigitRangeChange: (() -> Void)?
    /// Same ownership split for keyboard focus: the view asks,
    /// the controller resigns its own Settings window only.
    var onRequestClearRangeFocus: (() -> Void)?

    private let defaults = UserDefaults.standard
    private var loading = true

    init() {
        // First screen always starts with Dice selected (the default),
        // regardless of the mode used last time.
        mode = .dice
        // Reaction is always on and there is no sound: drop the
        // obsolete saved toggles so an old "off" can never linger.
        defaults.removeObject(forKey: "reactionEnabled")
        defaults.removeObject(forKey: "soundEnabled")
        defaults.removeObject(forKey: "autoRollSound")
        autoRollEnabled = defaults.object(forKey: "autoRollEnabled") as? Bool ?? false
        // Local first: reading self.autoRollMinutes here is
        // illegal before digitMin/digitMax/tuning exist.
        let minutes = SettingsClamp.autoRollMinutes(defaults.object(forKey: "autoRollMinutes") as? Double ?? AutoRollTuning.defaultMinutes)
        autoRollMinutes = minutes
        intervalDraft = minutes
        // Number range defaults: Min 00, Max 99. The fields use
        // TwoDigitNumberFormat below, so the stored 0 displays
        // as "00" rather than "0".
        digitMin = SettingsClamp.digitBound(defaults.object(forKey: "digitMin") as? Int ?? 0)
        digitMax = SettingsClamp.digitBound(defaults.object(forKey: "digitMax") as? Int ?? 99)
        if let data = defaults.data(forKey: "tuning"),
           var decoded = try? JSONDecoder().decode(Tuning.self, from: data) {
            // One-time legacy migration, gated by schemaVersion
            // instead of guessing from values on every launch:
            // Tuning JSON saved before schemaVersion existed
            // decodes as version 0 and gets exactly the old
            // treatment once (old default speed 12 or 6 -> 8,
            // stages then ran 8 / 16 / 28; decel floor
            // 1.0 -> 0.4), then is stamped current. The stamp
            // persists on the next save(), after which a value
            // the user deliberately sets to 6, 12, or 1.0 in
            // Debug Tuning is kept as-is. Until that first
            // save, each launch re-applies this to the same
            // old JSON, which is the same result as before.
            if decoded.schemaVersion > Tuning.currentSchemaVersion {
                // Saved by a newer build: unknown fields were
                // dropped on decode, so do not keep the future
                // stamp (a later upgrade would skip migration).
                decoded.schemaVersion = Tuning.currentSchemaVersion
            }
            if decoded.schemaVersion < Tuning.currentSchemaVersion {
                if decoded.baseSpeed == 12 || decoded.baseSpeed == 6 {
                    decoded.baseSpeed = 8
                }
                // Reaction pulse: old defaults were 0.6, then 0.36, then
                // 0.18, then 0.09, then 0.15, then 0.11 per pulse.
                // reactionDuration is excluded from Tuning JSON (see
                // CodingKeys), so a decoded Tuning always carries the
                // current 0.12 default and old saved values are dropped
                // on decode; the check below is only a safeguard. A
                // dialed-in Temporary slider value is applied after
                // this block from its own defaults key and wins.
                if abs(decoded.reactionDuration - 0.6) < 0.0001
                    || abs(decoded.reactionDuration - 0.36) < 0.0001
                    || abs(decoded.reactionDuration - 0.18) < 0.0001
                    || abs(decoded.reactionDuration - 0.09) < 0.0001
                    || abs(decoded.reactionDuration - 0.15) < 0.0001
                    || abs(decoded.reactionDuration - 0.11) < 0.0001 {
                    decoded.reactionDuration = 0.12
                }
                if decoded.decelMinDistanceFactor == 1.0 { decoded.decelMinDistanceFactor = 0.4 }
                decoded.schemaVersion = Tuning.currentSchemaVersion
            }
            tuning = decoded
        } else {
            tuning = Tuning()
        }
        // The dialed-in tuning values are baked in (settle
        // wait 0.5, pulse curve 2.30, pulse duration 0.12,
        // pulse gap 0.45) and the sliders are hidden behind an
        // easter egg. One-time migration: force the baked
        // values over any older dialed-in temp keys, so every
        // install starts from the baked feel. After that,
        // easter-egg adjustments persist under their own keys
        // and survive relaunch exactly as shown.
        if defaults.integer(forKey: "tempTuningBakedVersion") < 1 {
            tuning.finalSymbolHold = Self.tuningDefaultSettleWait
            tuning.reactionCurveExponent = Self.tuningDefaultPulseCurve
            tuning.reactionDuration = Self.tuningDefaultPulseDuration
            tuning.reactionPulseGap = Self.tuningDefaultPulseGap
            defaults.set(Self.tuningDefaultSettleWait, forKey: "tempFinalSymbolHold")
            defaults.set(Self.tuningDefaultPulseCurve, forKey: "tempReactionCurveExponent")
            defaults.set(Self.tuningDefaultPulseDuration, forKey: "tempReactionDuration")
            defaults.set(Self.tuningDefaultPulseGap, forKey: "tempReactionPulseGap")
            defaults.set(1, forKey: "tempTuningBakedVersion")
        }
        if let v = defaults.object(forKey: "tempFinalSymbolHold") as? Double, v.isFinite {
            tuning.finalSymbolHold = min(0.6, max(0, v))
        }
        if let v = defaults.object(forKey: "tempReactionCurveExponent") as? Double, v.isFinite {
            tuning.reactionCurveExponent = min(4, max(0.5, v))
        }
        if let v = defaults.object(forKey: "tempReactionDuration") as? Double, v.isFinite {
            tuning.reactionDuration = min(0.3, max(0.05, v))
        }
        if let v = defaults.object(forKey: "tempReactionPulseGap") as? Double, v.isFinite {
            tuning.reactionPulseGap = min(0.6, max(0, v))
        }
        if defaults.integer(forKey: "tempTuningBakedVersion") < 2 {
            // Flash defaults dialed in 2026-12-21: on 0.070,
            // off 0.050. Force once over slider test values.
            tuning.invertOnTime = Self.tuningDefaultFlashOn
            tuning.invertOffTime = Self.tuningDefaultFlashOff
            defaults.set(Self.tuningDefaultFlashOn, forKey: "tempInvertOnTime")
            defaults.set(Self.tuningDefaultFlashOff, forKey: "tempInvertOffTime")
            defaults.set(2, forKey: "tempTuningBakedVersion")
        }
        if let v = defaults.object(forKey: "tempInvertOnTime") as? Double, v.isFinite {
            tuning.invertOnTime = min(0.3, max(0.03, v))
        }
        if let v = defaults.object(forKey: "tempInvertOffTime") as? Double, v.isFinite {
            tuning.invertOffTime = min(0.3, max(0.03, v))
        }
        if defaults.integer(forKey: "tempTuningBakedVersion") < 3 {
            tuning.flashReleaseHold = Self.tuningDefaultFlashRelease
            defaults.set(Self.tuningDefaultFlashRelease, forKey: "tempFlashReleaseHold")
            defaults.set(3, forKey: "tempTuningBakedVersion")
        }
        if let v = defaults.object(forKey: "tempFlashReleaseHold") as? Double, v.isFinite {
            tuning.flashReleaseHold = min(0.8, max(0.1, v))
        }
        if defaults.integer(forKey: "tempTuningBakedVersion") < 4 {
            // Speed sliders added 2026-12-23 (originally Stage
            // speed 1.00, Click accel 0.50, Accel curve 1.00).
            // Writes the current baked defaults; the v5 block
            // below then forces the re-dialed values once.
            tuning.stageSpeedScale = Self.tuningDefaultStageSpeed
            tuning.microAccelMaxRatio = Self.tuningDefaultClickAccel
            tuning.accelCurveExponent = Self.tuningDefaultAccelCurve
            defaults.set(Self.tuningDefaultStageSpeed, forKey: "tempStageSpeedScale")
            defaults.set(Self.tuningDefaultClickAccel, forKey: "tempMicroAccelMaxRatio")
            defaults.set(Self.tuningDefaultAccelCurve, forKey: "tempAccelCurveExponent")
            defaults.set(4, forKey: "tempTuningBakedVersion")
        }
        if let v = defaults.object(forKey: "tempStageSpeedScale") as? Double, v.isFinite {
            tuning.stageSpeedScale = min(1.5, max(0.5, v))
        }
        if let v = defaults.object(forKey: "tempMicroAccelMaxRatio") as? Double, v.isFinite {
            tuning.microAccelMaxRatio = min(1, max(0, v))
        }
        if let v = defaults.object(forKey: "tempAccelCurveExponent") as? Double, v.isFinite {
            tuning.accelCurveExponent = min(3, max(0.5, v))
        }
        if defaults.integer(forKey: "tempTuningBakedVersion") < 5 {
            // Speed defaults re-dialed 2026-12-23: Stage speed
            // 0.80 (stage entry 12.8 / 22.4), Click accel 0.35,
            // Accel curve 0.90. Force once over the v4 defaults
            // or any slider values saved under them, so every
            // existing install starts from the new baked feel;
            // after that, easter-egg adjustments persist.
            tuning.stageSpeedScale = Self.tuningDefaultStageSpeed
            tuning.microAccelMaxRatio = Self.tuningDefaultClickAccel
            tuning.accelCurveExponent = Self.tuningDefaultAccelCurve
            defaults.set(Self.tuningDefaultStageSpeed, forKey: "tempStageSpeedScale")
            defaults.set(Self.tuningDefaultClickAccel, forKey: "tempMicroAccelMaxRatio")
            defaults.set(Self.tuningDefaultAccelCurve, forKey: "tempAccelCurveExponent")
            defaults.set(5, forKey: "tempTuningBakedVersion")
        }
        loading = false
    }

    private func save() {
        guard !loading else { return }
        defaults.set(autoRollEnabled, forKey: "autoRollEnabled")
        defaults.set(SettingsClamp.autoRollMinutes(autoRollMinutes), forKey: "autoRollMinutes")
        defaults.set(SettingsClamp.digitBound(digitMin), forKey: "digitMin")
        defaults.set(SettingsClamp.digitBound(digitMax), forKey: "digitMax")
        if let data = try? JSONEncoder().encode(tuning) { defaults.set(data, forKey: "tuning") }
        defaults.set(tuning.finalSymbolHold, forKey: "tempFinalSymbolHold")
        defaults.set(tuning.reactionCurveExponent, forKey: "tempReactionCurveExponent")
        defaults.set(tuning.reactionDuration, forKey: "tempReactionDuration")
        defaults.set(tuning.reactionPulseGap, forKey: "tempReactionPulseGap")
        defaults.set(tuning.invertOnTime, forKey: "tempInvertOnTime")
        defaults.set(tuning.invertOffTime, forKey: "tempInvertOffTime")
        defaults.set(tuning.flashReleaseHold, forKey: "tempFlashReleaseHold")
        defaults.set(tuning.stageSpeedScale, forKey: "tempStageSpeedScale")
        defaults.set(tuning.microAccelMaxRatio, forKey: "tempMicroAccelMaxRatio")
        defaults.set(tuning.accelCurveExponent, forKey: "tempAccelCurveExponent")
    }
}

