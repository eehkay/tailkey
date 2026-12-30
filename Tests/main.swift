import AppKit
import Carbon.HIToolbox

func check(_ ok: Bool, _ name: String) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
var failures = 0
func route(_ key: Int, _ flags: CGEventFlags) -> Capture.Route { Capture.route(CGKeyCode(key), flags) }

check(route(kVK_Space, .maskCommand) == .remote, "cmd-space goes remote")
check(route(kVK_Tab, .maskCommand) == .remote, "cmd-tab goes remote")
check(route(kVK_Tab, [.maskCommand, .maskShift]) == .remote, "cmd-shift-tab goes remote")
check(route(kVK_LeftArrow, [.maskControl, .maskSecondaryFn, .maskNumericPad]) == .remote, "ctrl-left goes remote")
check(route(kVK_ANSI_Q, .maskCommand) == .remote, "cmd-q goes remote")
check(route(kVK_F3, .maskSecondaryFn) == .remote, "F3 goes remote")
check(route(kVK_ANSI_V, .maskCommand) == .local, "cmd-v uses browser paste")
check(route(kVK_ANSI_A, []) == .local, "plain typing untouched")
check(route(kVK_ANSI_A, .maskShift) == .local, "shift typing untouched")
check(route(kVK_Escape, []) == .local, "plain esc untouched")
check(route(kVK_Escape, [.maskControl, .maskAlternate, .maskCommand]) == .release, "release chord")
check(route(kVK_ANSI_1, .maskCommand) == .remote, "cmd-1 goes remote")
check(KeyCodes.dom[kVK_ANSI_1] == "Digit1" && KeyCodes.dom[kVK_ANSI_Q] == "KeyQ" && KeyCodes.dom[kVK_F20] == "F20", "key names")
check(KeyCodes.label(CGKeyCode(kVK_ANSI_1), [.maskCommand, .maskShift]) == "⇧⌘1", "shortcut label")
check(KeyCodes.label(CGKeyCode(kVK_LeftArrow), .maskControl) == "⌃←", "arrow label")
check(KeyCodes.label(CGKeyCode(kVK_ANSI_E), .maskAlternate) == nil, "option typing is never shown")
check(Set(KeyCodes.dom.values).count == KeyCodes.dom.count, "key names are unique")
check(MainActor.assumeIsolated { Capture().enabled }, "capture starts on")
let ready = HostStatus.parse("""
Device:   Mac
Version:  2.5.1 (2.6.0 available; run `tailremote update`)
Status:   Ready
URL:      https://mac.example.ts.net:7443
Direct:   disabled
Displays:
  - Main 1920x1080
Sessions:
  - 1920x1080, 60fps, hevc, direct
Peers:
  - other (linux, online): https://other.example.ts.net:7443
""")
check(ready == HostStatus(running: true, url: URL(string: "https://mac.example.ts.net:7443"), viewers: 1, update: "2.6.0"), "host ready")
let blocked = HostStatus.parse("""
Status:   Action required
URL:      (unavailable)
Sessions: none

Action required:
  - Enable Screen Recording for TailRemote in System Settings -> Privacy & Security -> Screen Recording.
  - Enable Accessibility for TailRemote in System Settings -> Privacy & Security -> Accessibility.
  - Connect to Tailscale.

Help:     https://tailremote.com/SKILL.md
""")
check(blocked == HostStatus(running: true, needsScreenRecording: true, needsAccessibility: true, problem: "Connect to Tailscale."), "host needs permissions")
check(HostStatus.parse("Status:   Not running")?.running == false, "host stopped")
check(HostStatus.parse("") == nil, "empty report is ignored")
check(ready?.warning(for: .toggle)?.button == "Stop Sharing", "asks before disconnecting a viewer")
check(ready?.warning(for: .update)?.button == "Update", "asks before updating with a viewer")
check(ready?.warning(for: .openApp) == nil, "other actions never ask")
check(HostStatus(running: true).warning(for: .toggle) == nil, "no question when nobody is connected")
check(HostStatus().warning(for: .toggle) == nil, "no question when turning sharing on")
if CommandLine.arguments.contains("--live") {
    do { for p in try await PeerFinder.find() { print("host:", p.name, p.os, p.latency ?? -1, "ms") } } catch { print("live error:", error) }
}
exit(failures == 0 ? 0 : 1)
