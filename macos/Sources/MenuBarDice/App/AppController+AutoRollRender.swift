import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

extension AppController {
// MARK: Auto roll (spec §10)

    func resetAutoTimer() {
        autoTimer?.invalidate()
        guard model.autoRollEnabled else { return }
        let interval = model.autoRollMinutes * 60
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.autoRollFired() }
        RunLoop.main.add(t, forMode: .common)
        autoTimer = t
    }

    func autoRollFired() {
        let windowOpen = (settingsWindow?.isVisible ?? false) || (aboutWindow?.isVisible ?? false)
        let occluded = !(statusItem.button?.window?.occlusionState.contains(.visible) ?? true)
        if engine.state == .idle, !menuOpen, !windowOpen, !screenLocked, !occluded,
           NSApp.modalWindow == nil {
            handleLeftClick(auto: true)
        } else {
            resetAutoTimer() // skip this cycle
        }
    }

    // MARK: Rendering

    func render(now: Double = CACurrentMediaTime()) {
        engine.tuning = model.tuning
        var renderState = RenderState()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // Symbols, stage effects, and the reaction pulse all
        // come from the Core engine; this layer only maps them
        // onto the image. Settled and idle show the exact same
        // fixed result image, never the initial symbol.
        renderState.symbols = engine.displaySymbols
        if engine.state == .rolling || engine.state == .decelerating {
            if mode == .leftRight || mode == .upDown {
                // Left/Right flips around a vertical axis (squashX);
                // Up/Down flips around a horizontal axis (squashY) for
                // the same rotating-card feel, mirrored.
                let frac = engine.firstTrackLogical.truncatingRemainder(dividingBy: 1)
                let squash = max(0.15, abs(cos(Double.pi * frac)))
                if mode == .leftRight { renderState.squashX = squash }
                else { renderState.squashY = squash }
            }
        }

        let effects = engine.effectFrame(now: now, reduceMotion: reduceMotion)
        if let inverted = effects.inverted { renderState.inverted = inverted }
        renderState.shakeOffsetX = effects.shakeOffsetX
        renderState.shakeOffsetY = effects.shakeOffsetY
        if let alpha = effects.blinkAlpha { renderState.alpha = alpha }

        // Reaction: grow-shrink pulses only (none 1x, light 2x, strong 3x).
        // No shaking and no other reaction motion.
        renderState.pulse = engine.reactionPulseValue(now: now)

        // Only touch the button when the image actually changed:
        // cached discrete states return the identical image, and
        // reassigning it would make AppKit redraw for nothing.
        let image = MenuBarRenderer.image(renderState)
        if statusItem.button?.image !== image {
            statusItem.button?.image = image
        }
    }
}
