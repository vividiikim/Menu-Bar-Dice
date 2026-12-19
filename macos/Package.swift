// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MenuBarDice",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MenuBarDice", path: "Sources/MenuBarDice"),
        .testTarget(name: "MenuBarDiceTests", dependencies: ["MenuBarDice"], path: "Tests/MenuBarDiceTests")
    ]
)
