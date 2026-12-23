import AppKit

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
