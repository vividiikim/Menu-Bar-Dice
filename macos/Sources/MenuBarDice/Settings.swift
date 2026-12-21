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
        let lo = min(99, max(0, min(digitMin, digitMax)))
        let hi = min(99, max(0, max(digitMin, digitMax)))
        return lo...hi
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
    /// returns all six sliders to exactly these values.
    static let tuningDefaultSettleWait = 0.5
    static let tuningDefaultPulseCurve = 2.30
    static let tuningDefaultPulseDuration = 0.12
    static let tuningDefaultPulseGap = 0.45
    static let tuningDefaultFlashOn = 0.070
    static let tuningDefaultFlashOff = 0.050
    static let tuningDefaultFlashRelease = 0.10

    /// Hide the easter-egg tuning section and forget any
    /// partial 30-click count. Called when Settings closes,
    /// when it (re)opens, and from the "Hide Tuning" button,
    /// so the section never stays revealed across closes.
    func hideTemporaryTuning() {
        followSystemClicks = 0
        lastFollowSystemClick = nil
        if showTemporaryTuning { showTemporaryTuning = false }
    }

    /// Return the six Temporary Tuning values to the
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
    }

    var onModeChange: (() -> Void)?
    var onAutoRollChange: (() -> Void)?
    var onDigitRangeChange: (() -> Void)?
    /// Set by AppController, which owns the Settings window:
    /// SettingsView asks for a content height and the
    /// controller resizes its own window reference directly,
    /// instead of the view searching the window list by title.
    var onRequestSettingsResize: ((CGFloat) -> Void)?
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
        let minutes = min(60, max(1, defaults.object(forKey: "autoRollMinutes") as? Double ?? 10))
        autoRollMinutes = minutes
        intervalDraft = minutes
        // Number range defaults: Min 00, Max 99. The fields use
        // TwoDigitNumberFormat below, so the stored 0 displays
        // as "00" rather than "0".
        digitMin = min(99, max(0, defaults.object(forKey: "digitMin") as? Int ?? 0))
        digitMax = min(99, max(0, defaults.object(forKey: "digitMax") as? Int ?? 99))
        if let data = defaults.data(forKey: "tuning"),
           var decoded = try? JSONDecoder().decode(Tuning.self, from: data) {
            // One-time legacy migration, gated by schemaVersion
            // instead of guessing from values on every launch:
            // Tuning JSON saved before schemaVersion existed
            // decodes as version 0 and gets exactly the old
            // treatment once (old default speed 12 or 6 -> 8,
            // stages then run 8 / 16 / 28; decel floor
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
        if let v = defaults.object(forKey: "tempFinalSymbolHold") as? Double {
            tuning.finalSymbolHold = min(0.6, max(0, v))
        }
        if let v = defaults.object(forKey: "tempReactionCurveExponent") as? Double {
            tuning.reactionCurveExponent = min(4, max(0.5, v))
        }
        if let v = defaults.object(forKey: "tempReactionDuration") as? Double {
            tuning.reactionDuration = min(0.3, max(0.05, v))
        }
        if let v = defaults.object(forKey: "tempReactionPulseGap") as? Double {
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
        if let v = defaults.object(forKey: "tempInvertOnTime") as? Double {
            tuning.invertOnTime = min(0.3, max(0.03, v))
        }
        if let v = defaults.object(forKey: "tempInvertOffTime") as? Double {
            tuning.invertOffTime = min(0.3, max(0.03, v))
        }
        if defaults.integer(forKey: "tempTuningBakedVersion") < 3 {
            tuning.flashReleaseHold = Self.tuningDefaultFlashRelease
            defaults.set(Self.tuningDefaultFlashRelease, forKey: "tempFlashReleaseHold")
            defaults.set(3, forKey: "tempTuningBakedVersion")
        }
        if let v = defaults.object(forKey: "tempFlashReleaseHold") as? Double {
            tuning.flashReleaseHold = min(0.8, max(0.1, v))
        }
        loading = false
    }

    private func save() {
        guard !loading else { return }
        defaults.set(autoRollEnabled, forKey: "autoRollEnabled")
        defaults.set(autoRollMinutes, forKey: "autoRollMinutes")
        defaults.set(digitMin, forKey: "digitMin")
        defaults.set(digitMax, forKey: "digitMax")
        if let data = try? JSONEncoder().encode(tuning) { defaults.set(data, forKey: "tuning") }
        defaults.set(tuning.finalSymbolHold, forKey: "tempFinalSymbolHold")
        defaults.set(tuning.reactionCurveExponent, forKey: "tempReactionCurveExponent")
        defaults.set(tuning.reactionDuration, forKey: "tempReactionDuration")
        defaults.set(tuning.reactionPulseGap, forKey: "tempReactionPulseGap")
        defaults.set(tuning.invertOnTime, forKey: "tempInvertOnTime")
        defaults.set(tuning.invertOffTime, forKey: "tempInvertOffTime")
        defaults.set(tuning.flashReleaseHold, forKey: "tempFlashReleaseHold")
    }
}

/// Two-digit display/parsing for the Number Min/Max fields:
/// the defaults show as "00" and "99" (and any single-digit
/// value shows with a leading zero, e.g. "05"). Parsing
/// accepts plain integers and clamps into 0...99, matching
/// the bindings; invalid text throws so SwiftUI reverts the
/// field to the current value.
struct TwoDigitNumberFormat: ParseableFormatStyle {
    var parseStrategy = TwoDigitParseStrategy()

    func format(_ value: Int) -> String {
        String(format: "%02d", min(99, max(0, value)))
    }
}

struct TwoDigitParseStrategy: ParseStrategy {
    func parse(_ value: String) throws -> Int {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard let number = Int(trimmed) else {
            throw CocoaError(.formatting)
        }
        return min(99, max(0, number))
    }
}

/// Square white-bordered mode toggle box. Selection is shown
/// ONLY by the white border getting thicker — no color
/// inversion, no shading: the box stays black with white text
/// either way. A thin dark outer edge keeps the white border
/// visible on a light background. The border is an overlay, so
/// thickening it never shifts the layout.
private struct ModeToggleBox: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .background(Color.black)
            .overlay(
                Rectangle()
                    .strokeBorder(Color.white,
                                  lineWidth: selected ? 5 : 2)
                    .padding(1)
            )
            .overlay(
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.55), lineWidth: 1)
            )
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel

    /// Which Number range field (if any) currently has keyboard
    /// focus. Selecting any other mode clears this (see the
    /// onChange on model.mode below), so the Min/Max cursor
    /// stops blinking instead of staying focused invisibly.
    private enum RangeField: Hashable { case min, max }
    @FocusState private var focusedRangeField: RangeField?

    // Interval draft + easter-egg state live on AppModel
    // (model.intervalDraft / model.showTemporaryTuning /
    // model.followSystemClicks / model.lastFollowSystemClick),
    // NOT State: the State macro plugin is missing from
    // this machine's Command Line Tools and breaks the build.

    private func commitInterval(_ value: Double) {
        let clamped = min(60, max(1, value.rounded()))
        model.intervalDraft = clamped
        if model.autoRollMinutes != clamped {
            model.autoRollMinutes = clamped
        }
    }

    private var intervalStepperBinding: Binding<Double> {
        Binding(get: { model.intervalDraft },
                set: { commitInterval($0) })
    }

    private func followSystemTapped() {
        // Clicking here is leaving the Number fields too: drop
        // their focus so the Min/Max cursor stops blinking.
        clearRangeFocus()
        let now = Date()
        if let last = model.lastFollowSystemClick,
           now.timeIntervalSince(last) > 1.0 {
            model.followSystemClicks = 0
        }
        model.lastFollowSystemClick = now
        model.followSystemClicks += 1
        if model.followSystemClicks >= 30 {
            model.followSystemClicks = 0
            model.showTemporaryTuning = true
        }
    }

    /// Clamped 0...99 bindings. Deliberately do NOT pull the other bound
    /// along while typing: changing Max 99 -> 45 passes through "4" first,
    /// and pulling Min down to 4 would silently destroy the user's Min.
    /// `digitRange` already sorts lo/hi, so a temporarily crossed pair
    /// still draws from a valid range.
    private var digitMinBinding: Binding<Int> {
        Binding(get: { model.digitMin },
                set: { model.digitMin = min(99, max(0, $0)) })
    }
    private var digitMaxBinding: Binding<Int> {
        Binding(get: { model.digitMax },
                set: { model.digitMax = min(99, max(0, $0)) })
    }

    /// Drop Min/Max keyboard focus completely: clearing the
    /// FocusState alone can leave the AppKit field editor as
    /// first responder with the cursor still blinking, so also
    /// resign the window's first responder. Every mode-box tap
    /// (other modes, and the Number name/labels/empty areas)
    /// goes through here.
    private func clearRangeFocus() {
        focusedRangeField = nil
        model.onRequestClearRangeFocus?()
    }

    /// On submit, tidy a crossed Min/Max pair into sorted order.
    private func normalizeDigitRange() {
        let lo = min(model.digitMin, model.digitMax)
        let hi = max(model.digitMin, model.digitMax)
        model.digitMin = lo
        model.digitMax = hi
    }

    /// One mode as a square-cornered toggle box: no checkbox, the
    /// whole box is the tap target. Black box, white text either
    /// way; selection only thickens the white border
    /// (see ModeToggleBox). No color inversion, no shading.
    @ViewBuilder
    private func modeToggle(_ mode: GameMode) -> some View {
        let selected = model.mode == mode
        Button {
            clearRangeFocus()
            model.mode = mode
        } label: {
            Text(mode.displayNameEN)
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(ModeToggleBox(selected: selected))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    /// Number box: a double-height (two-row) white-bordered
    /// square toggle box, listed last. Top line is the Number
    /// name, bottom line is Min/Max, both centered. Tapping
    /// the name, the Min/Max labels, or any empty area selects
    /// Number; only the fields themselves are excluded, so
    /// clicking a field focuses it for keyboard entry without
    /// selecting the mode. Selection only thickens the white
    /// border (no color inversion). One Min and one Max label
    /// only (the fields hide their own titles).
    private var numberToggle: some View {
        let selected = model.mode == .digits
        return VStack(spacing: 0) {
            // Top line: Number name, full-width tap target.
            Button { clearRangeFocus(); model.mode = .digits } label: {
                Text(GameMode.digits.displayNameEN)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Bottom line: Min/Max, centered as a group with
            // flexible tap areas on both sides.
            HStack(spacing: 8) {
                Button { clearRangeFocus(); model.mode = .digits } label: {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { clearRangeFocus(); model.mode = .digits } label: { Text("Min") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.white)
                TextField("", value: digitMinBinding, format: TwoDigitNumberFormat())
                    .labelsHidden()
                    .accessibilityLabel("Min")
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 44)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedRangeField, equals: .min)
                    .onSubmit { normalizeDigitRange() }
                Button { clearRangeFocus(); model.mode = .digits } label: { Text("Max") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.white)
                TextField("", value: digitMaxBinding, format: TwoDigitNumberFormat())
                    .labelsHidden()
                    .accessibilityLabel("Max")
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 44)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedRangeField, equals: .max)
                    .onSubmit { normalizeDigitRange() }
                Button { clearRangeFocus(); model.mode = .digits } label: {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(height: 34)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 68) // double height: two 34pt rows
        .padding(.horizontal, 12)
        .modifier(ModeToggleBox(selected: selected))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    var body: some View {
        Form {
            Section("Mode") {
                // All modes are listed as white-bordered square
                // toggle boxes (no checkboxes) in GameMode order:
                // Dice, O/X second, Y/N, Up/Down, Left/Right, and
                // Number last as a double-height two-line box
                // (Number on top, Min/Max below). Tap to select;
                // selection thickens the white border only.
                ForEach(GameMode.allCases.filter { Entitlements.isAvailable($0) }, id: \.self) { mode in
                    if mode == .digits {
                        numberToggle
                    } else {
                        modeToggle(mode)
                    }
                }
            }
            Section("Auto Roll") {
                Toggle("Auto roll while idle", isOn: $model.autoRollEnabled)
                HStack {
                    Text("Interval")
                    Slider(value: $model.intervalDraft, in: 1...60, step: 1) { editing in
                        if !editing { commitInterval(model.intervalDraft) }
                    }
                    Text("\(Int(model.intervalDraft.rounded())) min").monospacedDigit()
                    Stepper("", value: intervalStepperBinding, in: 1...60, step: 1)
                        .labelsHidden()
                        .controlSize(.large)
                }
            }
            Section("Color") {
                // Easter egg target: 30 rapid clicks here reveal
                // the hidden Temporary Tuning section below.
                // Deliberately NOT a Button: a Button shows a
                // pressed/highlight reaction on every click,
                // which would give the easter egg away. A plain
                // Text with a tap gesture looks completely
                // inert while still counting the 30 clicks.
                Text("Follows system (template icon)")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { followSystemTapped() }
            }
            if model.showTemporaryTuning {
                Section("Temporary Tuning") {
                    // Hidden easter-egg sliders (30 rapid clicks
                    // on "Follows system" above). Values are
                    // baked in at settle 0.5 / curve 2.30 /
                    // duration 0.12 / gap 0.45; adjustments here
                    // persist across relaunch.
                    tempSlider("Settle wait", $model.tuning.finalSymbolHold,
                               0...0.6, step: 0.01, unit: "s")
                    tempSlider("Pulse curve", $model.tuning.reactionCurveExponent,
                               0.5...4, step: 0.05, unit: "")
                    tempSlider("Pulse duration", $model.tuning.reactionDuration,
                               0.05...0.3, step: 0.01, unit: "s")
                    tempSlider("Pulse gap", $model.tuning.reactionPulseGap,
                               0...0.6, step: 0.01, unit: "s")
                    tempSlider("Flash on", $model.tuning.invertOnTime,
                               0.03...0.3, step: 0.005, unit: "s", decimals: 3)
                    tempSlider("Flash off", $model.tuning.invertOffTime,
                               0.03...0.3, step: 0.005, unit: "s", decimals: 3)
                    tempSlider("Flash release", $model.tuning.flashReleaseHold,
                               0.1...0.8, step: 0.01, unit: "s")
                    Text("Lower curve = sharper, higher = softer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Reset to Default") {
                            model.resetTemporaryTuningToDefault()
                        }
                        Spacer()
                        Button("Hide Tuning") {
                            model.hideTemporaryTuning()
                        }
                    }
                }
            }
            #if DEBUG
            debugSection
            #endif
        }
        .formStyle(.grouped)
        .onAppear {
            clearRangeFocus()
            model.intervalDraft = min(60, max(1, model.autoRollMinutes))
            // The Settings window (and model) is reused, so
            // this state would otherwise keep the easter-egg
            // section revealed
            // (and the window at 760) on every reopen. The
            // tuning sliders start hidden each time Settings
            // opens; 30 rapid clicks reveal them again.
            model.hideTemporaryTuning()
        }
        .onDisappear {
            clearRangeFocus()
            // Note: closing the reused Settings window may not
            // fire onDisappear, so AppController also hides the
            // tuning in windowWillClose. Both paths are safe.
            model.hideTemporaryTuning()
        }
        .onChange(of: model.showTemporaryTuning) { shown in
            // AppController owns the window and resizes its
            // own reference; no title search from the view.
            model.onRequestSettingsResize?(shown ? 900 : 530)
        }
        .frame(width: 420, height: model.showTemporaryTuning ? 900 : 530)
        .onChange(of: model.mode) { newMode in
            // Leaving Number for any other mode must drop the
            // Min/Max keyboard focus, or the text cursor keeps
            // blinking in the field while another mode is
            // selected. Clearing FocusState plus resigning the
            // window's first responder covers both the SwiftUI
            // focus system and the underlying AppKit field editor.
            if newMode != .digits {
                clearRangeFocus()
            }
        }
    }

    /// One easter-egg tuning slider with its numeric value, so
    /// the exact dialed-in number can be read off.
    private func tempSlider(_ label: String, _ value: Binding<Double>,
                            _ range: ClosedRange<Double>, step: Double,
                            unit: String, decimals: Int = 2) -> some View {
        HStack {
            Text(label).frame(width: 110, alignment: .leading)
            Slider(value: value, in: range, step: step)
            Text(String(format: "%.*f%@", decimals, value.wrappedValue, unit))
                .monospacedDigit()
                .frame(width: 58, alignment: .trailing)
        }
    }

    #if DEBUG
    private var debugSection: some View {
        Section("Debug Tuning") {
            slider("Stage 1 base speed", $model.tuning.baseSpeed, 4...30)
            slider("Stage 2 multiplier", $model.tuning.stage2Multiplier, 1...4)
            slider("Stage 3 multiplier", $model.tuning.stage3Multiplier, 1...6)
            slider("Micro-accel max ratio", $model.tuning.microAccelMaxRatio, 0...1)
            slider("Decel time min", $model.tuning.decelTimeMin, 0.5...8)
            slider("Decel time max", $model.tuning.decelTimeMax, 0.5...8)
            slider("p nominal", $model.tuning.pNominal, 0.5...5)
            slider("p min", $model.tuning.pMin, 0.1...4)
            slider("p max", $model.tuning.pMax, 1...8)
            slider("Near-miss exact", $model.tuning.nearMissExact, 0...1)
            slider("Near-miss short", $model.tuning.nearMissShort, 0...1)
            slider("Near-miss over", $model.tuning.nearMissOver, 0...1)
            slider("T_fast (s)", $model.tuning.tFast, 0.1...0.8)
            slider("T_break (s)", $model.tuning.tBreak, 0.3...1.5)
            Toggle("Penalty drops speed", isOn: $model.tuning.penaltyDropsSpeed)
            Toggle("Penalty decel waits min time", isOn: $model.tuning.penaltyDecelWaitsMinTime)
            HStack {
                Button("Copy constants") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.tuning.swiftSource, forType: .string)
                }
                Button("Reset defaults") { model.tuning = Tuning() }
            }
        }
    }

    private func slider(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).frame(width: 150, alignment: .leading)
            Slider(value: value, in: range)
            Text(String(format: "%.2f", value.wrappedValue)).monospacedDigit().frame(width: 52)
        }
    }
    #endif
}
