// Draws every interface state, light and dark, to build/, plus the README screenshot.
import AppKit
import SwiftUI
_ = NSApplication.shared
let tower = Peer(id: "1", name: "studio-linux", os: "linux", host: "a.test", latency: 25)
let mini = Peer(id: "2", name: "studio-mac-mini", os: "macOS", host: "b.test", latency: 82)
func view(_ peers: [Peer], _ key: KeyState, _ shortcut: String? = nil, open: Set<URL> = [], message: String? = nil, compact: Bool = false, host: HostStatus = HostStatus()) -> some View {
    MachinesView(peers: peers, open: open, message: message, loading: false, key: key, shortcut: shortcut, compact: compact, atLogin: true, host: host, manageHost: { _ in },
                 connect: { _ in }, refresh: {}, toggle: {}, setAtLogin: { _ in }, openWindow: {}).background(Color(nsColor: .windowBackgroundColor))
}
let bar = MainActor.assumeIsolated { TitleBarCapture(capture: Capture(), viewer: Viewer(URL(string: "about:blank")!, name: "", capture: Capture())) }
let sharing = HostStatus(running: true, url: URL(string: "https://this-mac.example.ts.net:7443"), viewers: 1, update: "2.6.0")
let blocked = HostStatus(running: true, needsScreenRecording: true, needsAccessibility: true)
let empty = "No machines are sharing. Open TailRemote on the one you want to reach."
let sheet = HStack(alignment: .top, spacing: 16) {
    VStack(spacing: 16) { view([tower], .waiting, host: blocked); view([tower, mini], .waiting, open: [tower.url]); view([], .needsAccess, message: empty, host: HostStatus(installed: false)) }
    VStack(spacing: 16) { view([tower, mini], .live("studio-linux"), open: [tower.url], host: sharing); view([tower], .live("studio-linux"), "⌘1", open: [tower.url]); ReleaseNote(swapsCommand: true); SwapNote() }
    VStack(spacing: 16) { view([tower, mini], .off, compact: true); view([tower], .live("studio-linux"), "⇧⌘Space", open: [tower.url], compact: true); view([], .needsAccess, message: empty, compact: true, host: blocked)
        bar }
}.padding(16)
@MainActor func draw(_ content: some View, _ look: NSAppearance.Name, to path: String) {
    let host = NSHostingView(rootView: content.environment(\.controlActiveState, .key))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: look); window.contentView = host
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
MainActor.assumeIsolated {
    draw(sheet.background(Color(white: 0.8)), .aqua, to: "build/states-light.png")
    draw(sheet.background(Color(white: 0.25)), .darkAqua, to: "build/states-dark.png")
    draw(view([tower, mini], .live("studio-linux"), open: [tower.url]), .darkAqua, to: "docs/screenshot.png")
}
