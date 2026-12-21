import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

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

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let model = AppModel()
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?
    private var aboutDiceView: NSImageView?
    private var autoTimer: Timer?
    private var menuOpen = false
    private var screenLocked = false

    private var state: RollState = .idle
    private var tracks: [Track] = []
    private var sequences: [[String]] = [] // per-track symbol by cell index
    private var result: RollResult?
    private var clickEngine: ClickEngine?
    private var rollStartTime: Double = 0
    private var lastClickTime: Double = 0
    private var lastClickInterval: Double? = nil // for the adaptive effect hold
    private var lastTick: Double = CACurrentMediaTime()
    /// Rolling speed only: set at roll start, smoothed in
    /// updateSpeed, read by advanceRolling and captured into
    /// decelEntrySpeed when deceleration begins. Deceleration
    /// itself follows each track's plan, so it never writes
    /// this (a shared write there was dead and misleading
    /// with two Number tracks).
    private var currentSpeed: Double = 0
    private var decelEntrySpeed: Double = 0
    private var decelBeginAt: Double? = nil // penalty-decel min-time wait
    private var measuredFPS: Double = 60
    private var stripesOn = false
    private var blinkStart: Double? = nil
    private var stageInvertStart: Double? = nil // stage 2: flashes; stage 3: repeats continuously
    private var stageInvertContinuous = false
    private var latchedShakeLevel: ShakeLevel = .none // highest shake level reached this roll
    private var settledAt: Double = 0
    private var reaction: Reaction = .none
    /// One short, sharp grow-shrink pulse per count: none 1, light 2,
    /// strong 3. Each pulse is tuning.reactionDuration (0.12s),
    /// with an equal rest gap
    /// (tuning.reactionPulseGap, 0.45s) between consecutive pulses
    /// so repeats read as separate pops. No trailing gap.
    private var reactionDuration: Double {
        ReactionPulse.totalDuration(reaction: reaction, tuning: tuning)
    }
    private var isAutoRoll = false
    private var diceOrientation = DiceOrientation(top: 1, front: 2)
    private var diceTumbling = false
    private var idleSymbols: [String] = ["D5"]
    private var digitRangeWork: DispatchWorkItem?
    private var digitRangeFixPending = false

    private var tuning: Tuning { model.tuning }
    private var activeMode: GameMode = .dice
    private var mode: GameMode { activeMode }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: MenuBarRenderer.imageSize.width)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        activeMode = model.mode
        model.onModeChange = { [weak self] in self?.modeChanged() }
        model.onAutoRollChange = { [weak self] in self?.resetAutoTimer() }
        model.onRequestSettingsResize = { [weak self] height in
            self?.resizeSettingsWindow(contentHeight: height)
        }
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
                if self.state != .idle {
                    self.digitRangeFixPending = true
                    return
                }
                self.fixDigitRangeIfNeeded()
            }
            self.digitRangeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
        }
        observeSystem()
        randomizeIdleSymbol()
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
    private func fixDigitRangeIfNeeded() {
        digitRangeFixPending = false
        guard mode == .digits, state == .idle else { return }
        if let current = Int(idleSymbols.joined()),
           model.digitRange.contains(current) { return }
        randomizeIdleSymbol(); render()
    }

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(slept), name: NSWorkspace.willSleepNotification, object: nil)
        let dist = DistributedNotificationCenter.default()
        dist.addObserver(self, selector: #selector(locked), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        dist.addObserver(self, selector: #selector(unlocked), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
    }
    @objc private func woke() { lastTick = CACurrentMediaTime(); resetAutoTimer() }
    @objc private func slept() { autoTimer?.invalidate() }
    @objc private func locked() { screenLocked = true }
    @objc private func unlocked() { screenLocked = false; lastTick = CACurrentMediaTime(); resetAutoTimer() }

    // MARK: Menu / clicks

    @objc private func statusClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            handleLeftClick(auto: false)
        }
    }

    /// Settings/About are ordinary windows: normal level, so other
    /// windows can cover them and clicking the menu-bar icon to roll
    /// never pulls them back to the front. They must NOT follow the
    /// user across Mission Control desktops, so canJoinAllSpaces /
    /// fullScreenAuxiliary / moveToActiveSpace are explicitly removed
    /// and .managed is set: a window stays on the desktop where it
    /// was opened.
    private func configureAuxWindow(_ window: NSWindow) {
        window.level = .normal
        window.hidesOnDeactivate = false
        window.collectionBehavior.remove([.canJoinAllSpaces,
                                          .fullScreenAuxiliary,
                                          .moveToActiveSpace])
        window.collectionBehavior.insert(.managed)
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.delegate = self
        let appName = NSMenuItem(title: "Menu Bar Dice", action: nil, keyEquivalent: "")
        appName.isEnabled = false
        menu.addItem(appName)
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self; menu.addItem(settings)
        let login = NSMenuItem(title: "Launch at Login",
                               action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        if #available(macOS 13.0, *) {
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        menu.addItem(login)
        let about = NSMenuItem(title: "About", action: #selector(openAbout), keyEquivalent: "")
        about.target = self; menu.addItem(about)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }
    func menuWillOpen(_ menu: NSMenu) { menuOpen = true }
    func menuDidClose(_ menu: NSMenu) { menuOpen = false; lastTick = CACurrentMediaTime() }

    @objc private func toggleLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            let alert = NSAlert(error: error); alert.runModal()
        }
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 530),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Menu Bar Dice Settings"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: SettingsView(model: model))
            window.center()
            settingsWindow = window
        }
        if let settingsWindow { configureAuxWindow(settingsWindow) }
        // The window/model are reused: never reopen with the
        // easter-egg tuning still revealed.
        model.hideTemporaryTuning()
        settingsWindow?.makeFirstResponder(nil)
        resizeSettingsWindow(contentHeight: 530)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Grow/shrink the Settings window to match the form
    /// height when the easter-egg section appears, keeping
    /// the window's top edge in place. Uses this controller's
    /// own settingsWindow reference (the view asks through
    /// model.onRequestSettingsResize); no window-list search
    /// by title, so renaming the window cannot break resizing.
    private func resizeSettingsWindow(contentHeight: CGFloat) {
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.settingsWindow else { return }
            let chrome = window.frame.height - window.contentLayoutRect.height
            let target = contentHeight + chrome
            guard abs(window.frame.height - target) > 0.5 else { return }
            var frame = window.frame
            frame.origin.y += frame.height - target
            frame.size.height = target
            // Growing to 760 must not push the window off the
            // bottom (or top) of the screen it is on.
            if let visible = window.screen?.visibleFrame {
                frame.origin.y = min(max(frame.origin.y, visible.minY),
                                     max(visible.minY, visible.maxY - target))
            }
            window.setFrame(frame, display: true, animate: true)
        }
    }

    /// Closing Settings hides the easter-egg tuning again.
    /// The window is reused (isReleasedWhenClosed = false),
    /// so SwiftUI onDisappear alone is not reliable here;
    /// this AppKit callback fires on every close.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === settingsWindow else { return }
        window.makeFirstResponder(nil)
        model.hideTemporaryTuning()
    }

    @objc private func openAbout() {
        // Big dice in the middle of the window; app name up top with
        // generous space above and below it; small text and buttons
        // pushed down to the bottom. Manual frames (fixed-size
        // window) so the proportions are exact, not stack-stretched.
        let diceSide: CGFloat = 184
        if aboutWindow == nil {
            let size = NSSize(width: 440, height: 500)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "About Menu Bar Dice"
            window.isReleasedWhenClosed = false
            let content = NSView(frame: NSRect(origin: .zero, size: size))

            func centered(_ view: NSView, y: CGFloat) {
                view.frame.origin = NSPoint(x: (size.width - view.frame.width) / 2, y: y)
                content.addSubview(view)
            }

            // Buttons at the very bottom, one close group.
            let donate = NSButton(title: "Support (Buy Me a Coffee)", target: self, action: #selector(openDonate))
            donate.frame = NSRect(x: 0, y: 36, width: 260, height: 28)
            centered(donate, y: 36)
            let home = NSButton(title: "Homepage", target: self, action: #selector(openHomepage))
            home.frame = NSRect(x: 0, y: 72, width: 260, height: 28)
            centered(home, y: 72)

            // Small text low, just above the buttons.
            let smallText = NSStackView()
            smallText.orientation = .vertical
            smallText.alignment = .centerX
            smallText.spacing = 8
            for text in ["VERSION 1.0"] {
                let iv = NSImageView(image: MenuBarRenderer.textImage(text, scale: 1))
                iv.contentTintColor = .labelColor
                smallText.addArrangedSubview(iv)
            }
            let copyright = NSTextField(labelWithString: "© 2026 vividii kim. All rights reserved.")
            copyright.font = .systemFont(ofSize: 11)
            copyright.textColor = .secondaryLabelColor
            copyright.alignment = .center
            smallText.addArrangedSubview(copyright)
            smallText.frame = NSRect(x: 0, y: 108, width: 320, height: 44)
            centered(smallText, y: 108)

            // Large dice, centered horizontally, sitting slightly
            // above the middle band of the window (center y = 280
            // of 500).
            let dice = NSImageView(image: MenuBarRenderer.diceImage(face: Int.random(in: 1...6), side: diceSide))
            dice.contentTintColor = .labelColor
            dice.frame = NSRect(x: 0, y: 280 - diceSide / 2, width: diceSide, height: diceSide)
            aboutDiceView = dice
            centered(dice, y: 280 - diceSide / 2)

            // App name at the top with clear space above it (48pt)
            // and below it (down to the dice).
            let title = NSImageView(image: MenuBarRenderer.textImage("MENU BAR DICE", scale: 3)) // 50% larger
            title.contentTintColor = .labelColor
            title.frame = NSRect(origin: .zero, size: title.image?.size ?? NSSize(width: 154, height: 14))
            centered(title, y: size.height - 48 - title.frame.height)

            window.contentView = content
            window.center()
            aboutWindow = window
        }
        // A fresh random dice face every time About opens.
        aboutDiceView?.image = MenuBarRenderer.diceImage(face: Int.random(in: 1...6), side: diceSide)
        if let aboutWindow { configureAuxWindow(aboutWindow) }
        NSApp.activate(ignoringOtherApps: true)
        aboutWindow?.makeKeyAndOrderFront(nil)
    }
    @objc private func openHomepage() {
        if let url = URL(string: "https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func openDonate() {
        if let url = URL(string: "https://buymeacoffee.com/vividiikim") { NSWorkspace.shared.open(url) }
    }

    // MARK: Roll lifecycle

    private func modeChanged() {
        // Same mode re-set (e.g. by the settings picker) must never clear a
        // settled result back to a random initial symbol.
        guard activeMode != model.mode else { return }
        // Applies immediately, even mid-roll: changing mode cancels the
        // current roll on the spot and shows the new mode right away.
        activeMode = model.mode
        state = .idle
        stopTimer()
        result = nil
        clickEngine = nil
        tracks = []
        sequences = []
        blinkStart = nil
        stageInvertStart = nil
        stageInvertContinuous = false
        latchedShakeLevel = .none
        decelBeginAt = nil
        diceTumbling = false
        // Clear every per-roll leftover so nothing from the cancelled
        // roll can leak into the new mode's idle image or next roll.
        reaction = .none
        stripesOn = false
        currentSpeed = 0
        decelEntrySpeed = 0
        isAutoRoll = false
        lastDisplayAdvance = []
        randomizeIdleSymbol()
        resetAutoTimer()
        render()
    }

    private func randomizeIdleSymbol() {
        switch mode {
        case .yesNo: idleSymbols = [Bool.random() ? "Y" : "N"]
        case .dice: idleSymbols = ["D\(Int.random(in: 1...6))"]
        case .digits: let v = Int.random(in: model.digitRange); idleSymbols = [String(v / 10), String(v % 10)]
        case .ox: idleSymbols = [Bool.random() ? "O" : "X"]
        case .upDown: idleSymbols = [Bool.random() ? "UP" : "DOWN"]
        case .leftRight: idleSymbols = [Bool.random() ? "LEFT" : "RIGHT"]
        }
    }

    private func handleLeftClick(auto: Bool) {
        let now = CACurrentMediaTime()
        switch state {
        case .idle, .settled:
            if activeMode != model.mode { activeMode = model.mode }
            startRoll(at: now, auto: auto)
        case .rolling:
            lastClickInterval = now - lastClickTime
            lastClickTime = now
            guard var engine = clickEngine else { return }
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
                // Stage 2: inversion effect. Stage 3: inversion repeats continuously.
                stageInvertStart = now
                stageInvertContinuous = stageUp >= 3
                blinkStart = nil
            } else if event.penaltyApplied, stageInvertStart == nil { blinkStart = now }
            if event.penaltyDecel { enterDeceleration(at: now, penalty: true) }
        case .decelerating:
            break // ignored, lastClickTime untouched
        }
    }

    private func startRoll(at now: Double, auto: Bool) {
        guard Entitlements.isAvailable(mode) else { resetAutoTimer(); return }
        // A roll in progress must not let the idle auto-roll timer
        // fire mid-roll (it would skip and push the next auto roll
        // a full interval out); enterSettled restarts it.
        autoTimer?.invalidate()
        isAutoRoll = auto
        result = RollResult.draw(mode: mode, digitRange: model.digitRange) // predetermined; clicks never change it
        state = .rolling
        rollStartTime = now
        lastClickTime = now
        lastClickInterval = nil
        lastTick = now
        clickEngine = ClickEngine(tuning: tuning, startTime: now)
        currentSpeed = tuning.baseSpeed * tuning.modeMultiplier(mode)
        stripesOn = false
        blinkStart = nil; stageInvertStart = nil; stageInvertContinuous = false; latchedShakeLevel = .none
        decelBeginAt = nil
        reaction = .none
        lastDisplayAdvance = []
        setupTracks()
        startTimer()
        render()
    }

    private func setupTracks() {
        guard let result else { return }
        switch result {
        case .yesNo(let yes):
            sequences = [["Y", "N"]]
            tracks = [Track(cells: 2, targetIndex: yes ? 0 : 1, logical: Double.random(in: 0..<2))]
        case .dice(let face):
            diceTumbling = true
            sequences = [(1...6).map { "D\($0)" }] // replaced by vertical sequence at decel
            tracks = [Track(cells: 4, targetIndex: 0, logical: 0)]
            _ = face
        case .digits(let value):
            sequences = [(0...9).map(String.init), (0...9).map(String.init)]
            tracks = [Track(cells: 10, targetIndex: value / 10, logical: Double.random(in: 0..<10)),
                      Track(cells: 10, targetIndex: value % 10, logical: Double.random(in: 0..<10))]
        case .ox(let isO):
            sequences = [["O", "X"]]
            tracks = [Track(cells: 2, targetIndex: isO ? 0 : 1, logical: Double.random(in: 0..<2))]
        case .upDown(let up):
            sequences = [["UP", "DOWN"]]
            tracks = [Track(cells: 2, targetIndex: up ? 0 : 1, logical: Double.random(in: 0..<2))]
        case .leftRight(let right):
            sequences = [["LEFT", "RIGHT"]]
            tracks = [Track(cells: 2, targetIndex: right ? 1 : 0, logical: Double.random(in: 0..<2))]
        }
        for i in tracks.indices { tracks[i].displayCell = Int(floor(tracks[i].logical)) }
    }

    private func enterDeceleration(at now: Double, penalty: Bool) {
        state = .decelerating
        decelEntrySpeed = currentSpeed
        if penalty, tuning.penaltyDecelWaitsMinTime, now < rollStartTime + tuning.minRollTime {
            decelBeginAt = rollStartTime + tuning.minRollTime
        } else {
            beginDeceleration(at: now)
        }
    }

    private func beginDeceleration(at now: Double) {
        decelBeginAt = nil
        if mode == .dice, case .dice(let face)? = result {
            diceOrientation.prepareVertical(target: face)
            let cycle = Bool.random()
                ? diceOrientation.verticalCycle
                : [diceOrientation.top, diceOrientation.back, diceOrientation.bottom, diceOrientation.front]
            sequences = [cycle.map { "D\($0)" }]
            tracks[0].cells = 4
            tracks[0].targetIndex = cycle.firstIndex(of: face) ?? 0
            tracks[0].logical = 0
            tracks[0].displayCell = 0
            diceTumbling = false
        }
        let stage = clickEngine?.stage ?? 1
        let factor = tuning.decelStageFactors[min(2, stage - 1)]
        let delayedTrack = mode == .digits ? Int.random(in: 0..<tracks.count) : -1
        for i in tracks.indices {
            // Sorted bounds: Debug tuning could invert min/max, and
            // random(in:) with a reversed range crashes.
            let delayLo = min(tuning.digitStopDelayMin, tuning.digitStopDelayMax)
            let delayHi = max(tuning.digitStopDelayMin, tuning.digitStopDelayMax)
            let delay = i == delayedTrack
                ? Double.random(in: delayLo...delayHi) : 0
            tracks[i].delayUntil = now + delay
            if tracks[i].delayUntil <= now {
                planTrack(i, at: now, stageFactor: factor)
            }
        }
    }

    private func planTrack(_ i: Int, at now: Double, stageFactor: Double) {
        let track = tracks[i]
        let frac = track.logical - floor(track.logical)
        let currentIndex = ((Int(floor(track.logical)) % track.cells) + track.cells) % track.cells
        let delta = (track.targetIndex - currentIndex + track.cells) % track.cells
        var r = Double(delta) - frac
        if r < 0 { r += Double(track.cells) }
        let decelLo = min(tuning.decelTimeMin, tuning.decelTimeMax)
        let decelHi = max(tuning.decelTimeMin, tuning.decelTimeMax)
        let targetTime = Double.random(in: decelLo...decelHi) * stageFactor
        let plan = DecelPlanner.plan(tuning: tuning, v0: decelEntrySpeed, targetTime: targetTime,
                                     cells: track.cells, distanceToTarget: r,
                                     nearMiss: DecelPlanner.pickNearMiss(tuning: tuning))
        tracks[i].plan = plan
        tracks[i].planStartLogical = track.logical
        tracks[i].planStartTime = now
        if !plan.withinTimeRatio {
            #if DEBUG
            NSLog("MenuBarDice decel time ratio out of range: plan=%@", String(describing: plan))
            #endif
        }
    }

    // MARK: Timer / tick

    private func startTimer(interval: Double = 1.0 / 60.0) {
        stopTimer()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        // The 0.12 s reaction pulse is only ~7 frames at 60 fps, so a
        // coalesced/delayed tick eats a visible chunk of it. Keep the
        // tolerance tiny so ticks are not batched late.
        t.tolerance = 0.001
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    private func stopTimer() { timer?.invalidate(); timer = nil }

    private func tick() {
        let now = CACurrentMediaTime()
        let rawDt = now - lastTick
        lastTick = now
        // Only rolling/decelerating ticks (60 Hz) count toward
        // measuredFPS; the settled reaction runs at 120 Hz and
        // would otherwise inflate the next roll's speed cap.
        if (state == .rolling || state == .decelerating),
           rawDt > 0, rawDt < 0.25 {
            measuredFPS = measuredFPS * 0.9 + (1.0 / rawDt) * 0.1
        }
        let dt = min(rawDt, tuning.dtCap)
        guard dt > 0 else { return }

        switch state {
        case .rolling:
            updateSpeed(dt: dt)
            advanceRolling(dt: dt, now: now)
            let decelAt = max(rollStartTime + tuning.minRollTime, lastClickTime + tuning.decelWaitAfterClick)
            let maxed = tuning.maxRollTime > 0 && now >= rollStartTime + tuning.maxRollTime
            if now >= decelAt || maxed { enterDeceleration(at: now, penalty: false) }
        case .decelerating:
            if let begin = decelBeginAt {
                if now >= begin { beginDeceleration(at: now) }
                else { advanceRolling(dt: dt, now: now) }
            } else {
                advanceDecelerating(dt: dt, now: now)
            }
        case .settled:
            if now - settledAt >= reactionDuration {
                // Reaction ends, but the settled result stays on screen:
                // idle renders idleSymbols, which enterSettled fixed to the
                // predetermined result. Never re-randomize here.
                state = .idle
                stopTimer()
                if activeMode != model.mode { modeChanged() }
                else if digitRangeFixPending { fixDigitRangeIfNeeded() }
            }
        case .idle:
            stopTimer()
        }
        updateStripes()
        render(now: now)
    }

    private func updateSpeed(dt: Double) {
        guard let engine = clickEngine else { return }
        let capScale = ClickEngine.capScale(tuning: tuning, measuredFPS: measuredFPS,
                                            modeMultiplier: tuning.modeMultiplier(mode))
        if capScale < 1, tuning.baseSpeed * capScale < tuning.vMin {
            #if DEBUG
            NSLog("MenuBarDice scaled stage-1 speed below v_min")
            #endif
        }
        let target = engine.targetSpeed(capScale: capScale) * tuning.modeMultiplier(mode)
        let tau = target >= currentSpeed ? tuning.speedUpSmoothing : tuning.speedDownSmoothing
        if tau <= 0 { currentSpeed = target }
        else { currentSpeed += (target - currentSpeed) * (1 - exp(-dt / tau)) }
    }

    private func advanceRolling(dt: Double, now: Double) {
        for i in tracks.indices {
            let before = Int(floor(tracks[i].logical))
            tracks[i].logical += currentSpeed * dt
            let crossed = Int(floor(tracks[i].logical)) - before
            if crossed > 0 {
                if mode == .dice, diceTumbling {
                    for _ in 0..<crossed {
                        switch Int.random(in: 0..<4) {
                        case 0: diceOrientation.rollUp()
                        case 1: diceOrientation.rollDown()
                        case 2: diceOrientation.rollLeft()
                        default: diceOrientation.rollRight()
                        }
                    }
                }
            }
            advanceDisplay(i, now: now, finalSegment: false)
        }
    }

    private func advanceDecelerating(dt: Double, now: Double) {
        let stage = clickEngine?.stage ?? 1
        let factor = tuning.decelStageFactors[min(2, stage - 1)]
        for i in tracks.indices where !tracks[i].done {
            if tracks[i].plan == nil {
                if now >= tracks[i].delayUntil {
                    planTrack(i, at: now, stageFactor: factor)
                } else {
                    tracks[i].logical += decelEntrySpeed * dt
                    advanceDisplay(i, now: now, finalSegment: false)
                    continue
                }
            }
            guard let plan = tracks[i].plan else { continue }
            let elapsed = now - tracks[i].planStartTime
            var stepDone = false
            if elapsed < plan.duration {
                let fraction = DecelPlanner.curveFraction(t: elapsed, duration: plan.duration, exponent: plan.exponent)
                tracks[i].logical = tracks[i].planStartLogical + plan.curveDistance * fraction
            } else {
                // Near-miss final step: short = one more click forward, over = step back.
                if tracks[i].curveDoneAt == nil { tracks[i].curveDoneAt = now }
                // Snap to the exact target cell: planStart + distance is a
                // whole cell by construction, but floating point can leave
                // it just below the integer, flooring to the wrong symbol.
                let curveEnd = DecelPlanner.curveEndLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan)
                let final = DecelPlanner.finalLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan)
                // Exact landing has no near-miss step to play, and
                // short/over keep the 0.35 s suspense step. But the
                // final symbol must not pop in and pulse in the
                // same instant: with no hold at all the last change
                // looked sudden and the reaction looked eaten,
                // while the old 0.35 s hold froze dead. So the
                // track only finishes after the final symbol has
                // been on screen for tuning.finalSymbolHold
                // (0.5 s, checked below after advanceDisplay).
                let stepT = plan.nearMiss == .exact
                    ? 1
                    : min(1, (now - (tracks[i].curveDoneAt ?? now)) / max(0.01, tuning.lastCellDelay))
                tracks[i].logical = curveEnd + (final - curveEnd) * stepT
                if stepT >= 1 {
                    tracks[i].logical = final
                    stepDone = true
                }
            }
            let remaining = (tracks[i].planStartLogical + plan.distance) - tracks[i].logical
            advanceDisplay(i, now: now, finalSegment: remaining <= Double(tracks[i].cells))
            if tracks[i].curveDoneAt != nil {
                // Final-step phase (exact, or near-miss step): start
                // the registration beat the first tick the final
                // symbol is actually displayed, finish when it has
                // been shown for finalSymbolHold and the step is
                // complete. Over shows the final symbol early in
                // its step, so its beat is already served by the
                // time the step ends; exact/short show it at the
                // end and get the full 0.5 s.
                let finalCell = Int(DecelPlanner.finalLogical(
                    planStartLogical: tracks[i].planStartLogical, plan: plan))
                if tracks[i].displayCell == finalCell {
                    if tracks[i].finalShownAt == nil { tracks[i].finalShownAt = now }
                    if stepDone,
                       now - (tracks[i].finalShownAt ?? now) >= tuning.finalSymbolHold {
                        tracks[i].done = true
                    }
                } else if stepDone,
                          now - (tracks[i].curveDoneAt ?? now) > tuning.settledMaxWait {
                    // Display never caught up (should not happen at
                    // tail speed): snap to the final symbol and
                    // serve half the beat instead of stalling.
                    tracks[i].displayCell = finalCell
                    if tracks[i].finalShownAt == nil {
                        tracks[i].finalShownAt = now - tuning.finalSymbolHold / 2
                    }
                }
            }
        }
        if tracks.allSatisfy({ $0.done }) { enterSettled(at: now) }
    }

    private var lastDisplayAdvance: [Double] = []
    private func advanceDisplay(_ i: Int, now: Double, finalSegment: Bool) {
        while lastDisplayAdvance.count <= i { lastDisplayAdvance.append(0) }
        let desired = Int(floor(tracks[i].logical))
        guard desired != tracks[i].displayCell else { return }
        if desired < tracks[i].displayCell {
            // Only near-miss overshoot return may move display backward.
            if state == .decelerating { tracks[i].displayCell = desired }
            return
        }
        let gap = desired - tracks[i].displayCell
        if stripesOn || (gap > tuning.displayCarryCap && !finalSegment) {
            tracks[i].displayCell = desired
            return
        }
        if finalSegment, now - lastDisplayAdvance[i] < tuning.minCellDisplayTime { return }
        tracks[i].displayCell += 1
        lastDisplayAdvance[i] = now
    }

    private func enterSettled(at now: Double) {
        state = .settled
        settledAt = now
        // Inversion/blink end here so the settled result is clean.
        stageInvertStart = nil; stageInvertContinuous = false; blinkStart = nil
        // Reaction is always on (no Settings toggle).
        reaction = ReactionPicker.pick(tuning: tuning, stage: clickEngine?.stage ?? 1)
        // Fix the idle display to the predetermined result itself (not the
        // track display cells), so the settled image can never flip back to
        // the pre-roll / initial symbol when the reaction ends.
        switch result {
        case .yesNo(let yes): idleSymbols = [yes ? "Y" : "N"]
        case .dice(let face): idleSymbols = ["D\(face)"]
        case .digits(let value): idleSymbols = [String(value / 10), String(value % 10)]
        case .ox(let isO): idleSymbols = [isO ? "O" : "X"]
        case .upDown(let up): idleSymbols = [up ? "UP" : "DOWN"]
        case .leftRight(let right): idleSymbols = [right ? "RIGHT" : "LEFT"]
        case nil: break
        }
        resetAutoTimer() // every finished roll resets the auto-roll interval
        // Sample the short reaction pulse at 120 Hz (settled only,
        // under a second): at 60 fps a 0.12 s pulse has ~7 samples
        // and one late/coalesced tick visibly eats its start.
        // startRoll/modeChanged/stopTimer restore/stop as before.
        startTimer(interval: 1.0 / 120.0)
        render(now: now)
    }

    private func updateStripes() {
        stripesOn = false // stripes removed: symbols stay clean at max speed
    }

    // MARK: Auto roll (spec §10)

    private func resetAutoTimer() {
        autoTimer?.invalidate()
        guard model.autoRollEnabled else { return }
        let interval = model.autoRollMinutes * 60
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.autoRollFired() }
        RunLoop.main.add(t, forMode: .common)
        autoTimer = t
    }

    private func autoRollFired() {
        let windowOpen = (settingsWindow?.isVisible ?? false) || (aboutWindow?.isVisible ?? false)
        let occluded = !(statusItem.button?.window?.occlusionState.contains(.visible) ?? true)
        if state == .idle, !menuOpen, !windowOpen, !screenLocked, !occluded,
           NSApp.modalWindow == nil {
            handleLeftClick(auto: true)
        } else {
            resetAutoTimer() // skip this cycle
        }
    }

    // MARK: Rendering

    private func render(now: Double = CACurrentMediaTime()) {
        var renderState = RenderState()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        switch state {
        case .idle, .settled:
            // Settled and idle show the exact same fixed result image
            // (idleSymbols, set from the predetermined result in
            // enterSettled). The image never reverts to the initial symbol.
            renderState.symbols = idleSymbols
        case .rolling, .decelerating:
            if mode == .dice, diceTumbling {
                renderState.symbols = ["D\(diceOrientation.top)"]
            } else {
                renderState.symbols = tracks.enumerated().map { i, track in
                    sequences[i][track.displayIndex]
                }
            }
            if mode == .leftRight || mode == .upDown {
                // Left/Right flips around a vertical axis (squashX);
                // Up/Down flips around a horizontal axis (squashY) for
                // the same rotating-card feel, mirrored.
                let frac = (tracks.first?.logical ?? 0).truncatingRemainder(dividingBy: 1)
                let squash = max(0.15, abs(cos(Double.pi * frac)))
                if mode == .leftRight { renderState.squashX = squash }
                else { renderState.squashY = squash }
            }
            renderState.stripes = false // no stripes / weird colors at max speed
            renderState.stripeVertical = mode.isVerticalStripe
            renderState.stripeOffset = tracks.first?.logical ?? 0
        }

        // Stage 2: the inversion effect flashes, then stops.
        // Stage 3: that same inversion repeats inverted <-> normal
        // while the user keeps clicking. The whole tile also shakes:
        // left-right 1.4pt from 20% of stage 2 -> 3, then
        // left-right/up-down 1.8pt past 70%. The level is
        // latched: it persists into stage 3 and until clicking
        // stops, even if a penalty drops the count back under the
        // threshold. Both effects share one short click hold
        // (adaptive, 0.35...0.50 s by click pace): stop clicking and
        // the inversion snaps back to normal and the shake stops at
        // the same moment, well before
        // deceleration formally begins. Deriving them from
        // stage/count guarantees they show even if a stage-up event
        // was missed.
        var inversionActive = false
        let stage = clickEngine?.stage ?? 1
        let secondsSinceClick = now - lastClickTime
        // Flash release slider: visual only. Inversion and
        // shake are one set: both turn off together this long
        // after clicks stop. Game logic (penalty, decel,
        // result) never reads this value.
        let effectHold = StageEffect.clickHold(lastInterval: lastClickInterval, baseHold: tuning.flashReleaseHold)
        let shakeHold = effectHold
        if StageEffect.inversionActive(stage: stage,
                                       rolling: state == .rolling,
                                       secondsSinceClick: secondsSinceClick,
                                       hold: effectHold) {
            if stageInvertStart == nil { stageInvertStart = now }
            stageInvertContinuous = true
            if let inverted = StageInvertEffect.isInverted(
                elapsed: now - (stageInvertStart ?? now), continuous: true,
                tuning: tuning, reduceMotion: reduceMotion) {
                renderState.inverted = inverted
                inversionActive = true
            }
        } else if let start = stageInvertStart {
            // Non-continuous flashes are stage 2 only. At stage 3, once
            // the short click hold has passed (or deceleration has
            // begun) the effect must be off outright — never fall
            // through to the stage-2 flash, which could keep blinking
            // past the cutoff if stageInvertStart was (re)set late.
            // A stage-2 flash already in progress plays to the end
            // even if deceleration begins during it (spec §8-2);
            // only the stage-3 continuous effect cuts off.
            if stage < 3, state == .rolling || state == .decelerating,
               let inverted = StageInvertEffect.isInverted(
                   elapsed: now - start, continuous: false,
                   tuning: tuning, reduceMotion: reduceMotion) {
                renderState.inverted = inverted
                inversionActive = true
            } else {
                stageInvertStart = nil
                stageInvertContinuous = false
            }
        }
        // Whole-tile shake: left-right 1.4pt from 20% of stage
        // 2 -> 3, left-right/up-down 1.8pt past 70%, latched at
        // the highest level reached, persists through stage 3, and ends at
        // the exact same click-stop cutoff as the stage-3
        // inversion. It is NOT suppressed by Reduce Motion: this
        // shake is the explicit, user-requested game effect, and
        // silently disabling it made it look broken. (Penalty
        // blink still honors it.)
        let currentLevel = StageEffect.shakeLevel(
            stage: stage, count: clickEngine?.count ?? 0,
            tuning: tuning, rolling: state == .rolling,
            secondsSinceClick: secondsSinceClick, hold: shakeHold)
        if currentLevel > latchedShakeLevel {
            latchedShakeLevel = currentLevel
        }
        if latchedShakeLevel != .none,
           StageEffect.effectsLive(rolling: state == .rolling,
                                   secondsSinceClick: secondsSinceClick,
                                   hold: shakeHold) {
            let offset = StageEffect.shakeOffset(at: now,
                                                 level: latchedShakeLevel)
            renderState.shakeOffsetX = offset.x
            renderState.shakeOffsetY = offset.y
        }
        if !inversionActive, let start = blinkStart, !reduceMotion {
            let elapsed = now - start
            let total = tuning.blinkCycleTime * Double(tuning.blinkCount)
            if elapsed < total {
                let phase = (elapsed / tuning.blinkCycleTime).truncatingRemainder(dividingBy: 1)
                renderState.alpha = 1 - (1 - tuning.blinkMinAlpha) * sin(Double.pi * phase)
            } else { blinkStart = nil }
        }

        // Reaction: grow-shrink pulses only (none 1x, light 2x, strong 3x).
        // No shaking and no other reaction motion.
        if state == .settled {
            let elapsed = now - settledAt
            if elapsed < reactionDuration {
                // sin^2 shape (ReactionPulse): zero slope at both
                // ends, so the pulse grows out of the settled tile
                // instead of jump-cutting to 57% size on frame one.
                renderState.pulse = ReactionPulse.value(elapsed: elapsed, tuning: tuning)
            }
        }

        // Only touch the button when the image actually changed:
        // cached discrete states return the identical image, and
        // reassigning it would make AppKit redraw for nothing.
        let image = MenuBarRenderer.image(renderState)
        if statusItem.button?.image !== image {
            statusItem.button?.image = image
        }
    }

}

@main
struct MenuBarDiceMain {
    static func main() {
        let app = NSApplication.shared
        let controller = AppController()
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run() // controller stays alive on this stack frame for the app's lifetime
    }
}
