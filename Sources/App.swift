import AppKit
import SwiftUI

@main
struct TailkeyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var capture = Capture()
    @StateObject private var model = Model()
    @StateObject private var host = Host()

    var body: some Scene {
        Window("Tailkey", id: "main") {
            Panel(capture: capture, model: model, host: host, compact: false)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)

        MenuBarExtra {
            Panel(capture: capture, model: model, host: host, compact: true)
        } label: {
            Image(systemName: capture.active ? "keyboard.fill" : capture.enabled ? "keyboard" : "display")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Closing the window leaves the menu bar icon and any remote windows running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
