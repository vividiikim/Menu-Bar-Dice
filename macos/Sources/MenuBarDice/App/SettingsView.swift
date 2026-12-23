import SwiftUI
import AppKit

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
                    tempSlider("Stage speed", $model.tuning.stageSpeedScale,
                               0.5...1.5, step: 0.01, unit: "x")
                    tempSlider("Click accel", $model.tuning.microAccelMaxRatio,
                               0...1, step: 0.01, unit: "")
                    tempSlider("Accel curve", $model.tuning.accelCurveExponent,
                               0.5...3, step: 0.05, unit: "")
                    Text("Lower curve = sharper, higher = softer.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Stage speed scales stage 2/3 entry (0.80 = 12.8/22.4). Higher accel curve = slower early, faster late.")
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
            // section revealed on every reopen. The tuning
            // sliders start hidden each time Settings opens;
            // 30 rapid clicks reveal them again.
            model.hideTemporaryTuning()
        }
        .onDisappear {
            clearRangeFocus()
            // Note: closing the reused Settings window may not
            // fire onDisappear, so AppController also hides the
            // tuning in windowWillClose. Both paths are safe.
            model.hideTemporaryTuning()
        }
        // Default height 687 is two thirds of the old fixed
        // 1030pt revealed height. The grouped Form scrolls
        // when its content (including all ten easter-egg
        // sliders) is taller than the window, and the
        // min/ideal/max frame lets the user resize the
        // window freely between 360x360 and 640 wide.
        .frame(minWidth: 360, idealWidth: 420, maxWidth: 640,
               minHeight: 360, idealHeight: 687,
               maxHeight: .infinity)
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
