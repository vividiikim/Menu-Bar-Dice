import AppKit
import SwiftUI
import ServiceManagement
import QuartzCore

extension AppController {
// MARK: Menu / clicks

    @objc func statusClicked() {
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
    func configureAuxWindow(_ window: NSWindow) {
        window.level = .normal
        window.hidesOnDeactivate = false
        window.collectionBehavior.remove([.canJoinAllSpaces,
                                          .fullScreenAuxiliary,
                                          .moveToActiveSpace])
        window.collectionBehavior.insert(.managed)
    }

    func showMenu() {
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
    func menuDidClose(_ menu: NSMenu) { menuOpen = false; engine.resetTickClock(now: CACurrentMediaTime()) }

    @objc func toggleLaunchAtLogin() {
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

    @objc func openSettings() {
        if settingsWindow == nil {
            // Default content height 687 is two thirds of the
            // old fixed 1030pt revealed height; the grouped
            // Form scrolls for the rest, and the window is
            // user-resizable (360x360 minimum, 640 wide max).
            let visibleHeight = NSScreen.main?.visibleFrame.height ?? 900
            let defaultHeight = min(687, max(360, visibleHeight - 80))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: defaultHeight),
                                  styleMask: [.titled, .closable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Menu Bar Dice Settings"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentMinSize = NSSize(width: 360, height: 360)
            window.contentMaxSize = NSSize(width: 640, height: 10000)
            window.contentView = NSHostingView(rootView: SettingsView(model: model))
            // The hosting view's ideal height is 687; re-apply
            // the screen-clamped default so a short display
            // does not get a window taller than its visible area.
            window.setContentSize(NSSize(width: 420, height: defaultHeight))
            window.center()
            settingsWindow = window
        }
        if let settingsWindow { configureAuxWindow(settingsWindow) }
        // The window/model are reused: never reopen with the
        // easter-egg tuning still revealed. The user's chosen
        // window size is kept across reopens.
        model.hideTemporaryTuning()
        settingsWindow?.makeFirstResponder(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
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

    @objc func openAbout() {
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
    @objc func openHomepage() {
        if let url = URL(string: "https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc func openDonate() {
        if let url = URL(string: "https://buymeacoffee.com/vividiikim") { NSWorkspace.shared.open(url) }
    }
}
