import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let model = AppModel()
    var statusItem: NSStatusItem!
    var timer: Timer?
    var settingsWindow: NSWindow?
    var aboutWindow: NSWindow?
    var aboutDiceView: NSImageView?
    var autoTimer: Timer?
    var menuOpen = false
    var screenLocked = false

    /// The whole roll state machine (click chain, stages,
    /// deceleration, near-miss, settled reaction, stage
    /// effects) lives in Core. This controller only forwards
    /// input and timer ticks to it and renders what it
    /// reports; see RollEngine.
    var engine = RollEngine()
    var digitRangeWork: DispatchWorkItem?
    var digitRangeFixPending = false

    var tuning: Tuning { model.tuning }
    var mode: GameMode { engine.activeMode }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: MenuBarRenderer.imageSize.width)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        engine.tuning = model.tuning
        engine.activeMode = model.mode
        engine.resetTickClock(now: CACurrentMediaTime())
        model.onModeChange = { [weak self] in self?.modeChanged() }
        model.onAutoRollChange = { [weak self] in self?.resetAutoTimer() }
        model.onRequestClearRangeFocus = { [weak self] in
            self?.settingsWindow?.makeFirstResponder(nil)
        }
        model.onDigitRangeChange = { [weak self] in
            guard let self else { return }
            // Debounce: typing Max 99 -> 45 passes through "4", and the
            // idle number must not be re-randomized by that intermediate
            // value. Wait for typing to settle, then only replace the
            // shown number if it falls outside the new range — a settled
            // result inside the range stays fixed.
            self.digitRangeWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                // If a roll/reaction is running, keep the request
                // pending; tick() re-checks on entering idle so an
                // out-of-range shown number is not left behind.
                if self.engine.state != .idle {
                    self.digitRangeFixPending = true
                    return
                }
                self.fixDigitRangeIfNeeded()
            }
            self.digitRangeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }
        observeSystem()
        engine.randomizeIdleSymbol(digitRange: model.digitRange)
        render()
        if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            let alert = NSAlert()
            alert.messageText = "Menu Bar Dice"
            alert.informativeText = "Click the menu bar icon to roll. Right-click for settings. If the notch or many icons hide it, check its position."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        // Arm auto-roll only after any first-launch modal, so a
        // roll cannot start behind the alert.
        resetAutoTimer()
    }

    /// Replace a shown Number only if it is outside the current
    /// range; an in-range settled result stays fixed.
    func fixDigitRangeIfNeeded() {
        digitRangeFixPending = false
        engine.tuning = model.tuning
        if engine.fixDigitRangeIfNeeded(digitRange: model.digitRange) { render() }
    }

    func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(slept), name: NSWorkspace.willSleepNotification, object: nil)
        let dist = DistributedNotificationCenter.default()
        dist.addObserver(self, selector: #selector(locked), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        dist.addObserver(self, selector: #selector(unlocked), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
    }
    @objc func woke() { engine.resetTickClock(now: CACurrentMediaTime()); resetAutoTimer() }
    @objc func slept() { autoTimer?.invalidate() }
    @objc func locked() { screenLocked = true }
    @objc func unlocked() { screenLocked = false; engine.resetTickClock(now: CACurrentMediaTime()); resetAutoTimer() }
}
