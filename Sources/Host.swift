import AppKit

/// What TailRemote on this Mac reports through `TailRemote status`.
struct HostStatus: Equatable {
    var installed = true
    var running = false
    var busy: String?
    var url: URL?
    var viewers = 0
    var needsScreenRecording = false
    var needsAccessibility = false
    var problem: String?
    var update: String?

    var needsPermission: Bool { running && (needsScreenRecording || needsAccessibility) }

    var detail: String {
        if !installed { return "TailRemote isn't installed" }
        if let busy { return busy }
        if !running { return "Other devices can't connect" }
        if needsPermission { return "Waiting for permissions" }
        if let problem { return problem }
        return viewers == 0 ? "Ready for other devices" : viewers == 1 ? "1 device viewing" : "\(viewers) devices viewing"
    }

    /// What to ask before an action that would disconnect someone. Nil when nobody would be.
    func warning(for action: HostAction) -> (title: String, detail: String, button: String)? {
        guard running, viewers > 0 else { return nil }
        let who = viewers == 1 ? "1 device is" : "\(viewers) devices are"
        switch action {
        case .toggle:
            return ("Stop sharing this Mac?", "\(who) connected and will be disconnected. If you're controlling this Mac "
                + "from somewhere else, you'll need to be at it to turn sharing back on.", "Stop Sharing")
        case .update:
            return ("Update TailRemote now?", "\(who) connected and will be disconnected while TailRemote restarts.", "Update")
        default: return nil
        }
    }

    /// The report is `Key: Value` lines plus indented lists under "Sessions:" and "Action required:".
    static func parse(_ report: String) -> HostStatus? {
        var status = HostStatus(), section = "", known = false
        for line in report.split(separator: "\n").map(String.init) {
            if line.hasPrefix(" ") {
                let item = line.trimmingCharacters(in: CharacterSet(charactersIn: " -"))
                if section == "Sessions" { status.viewers += 1 }
                if section == "Action required" {
                    if item.contains("Enable Screen Recording") { status.needsScreenRecording = true }
                    else if item.contains("Enable Accessibility") { status.needsAccessibility = true }
                    else if status.problem == nil { status.problem = item }
                }
                continue
            }
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let key = parts.first else { continue }
            let value = parts.count > 1 ? parts[1] : ""
            section = key
            switch key {
            case "Status":
                known = true
                status.running = value != "Not running"
            case "URL": status.url = value.hasPrefix("https://") ? URL(string: value) : nil
            case "Sessions": status.viewers = Int(value) ?? 0
            case "Version":
                if let range = value.range(of: #"(?<=\()\S+(?= available)"#, options: .regularExpression) {
                    status.update = String(value[range])
                }
            default: break
            }
        }
        return known ? status : nil
    }
}

enum HostAction { case toggle, grantScreenRecording, grantAccessibility, update, openApp }

/// Runs TailRemote on this Mac through its own command line tool.
@MainActor
final class Host: ObservableObject {
    @Published private(set) var status = HostStatus()
    private static let bundleID = "com.reddawn.tailremote"
    private var checking = false

    private var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) }
    private var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty }

    /// Keeps the card current for as long as it is on screen.
    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(nanoseconds: 4_000_000_000)
        }
    }

    func refresh() async {
        guard !checking, status.busy == nil else { return }
        guard app != nil else { return set(HostStatus(installed: false)) }
        guard isRunning else { return set(HostStatus()) }
        checking = true
        defer { checking = false }
        let report = await run(["status"])
        guard status.busy == nil else { return }
        // A slow or failed report keeps the last known details.
        if let parsed = HostStatus.parse(report) { set(parsed) }
        else if !status.running { set(HostStatus(running: true, problem: "TailRemote isn't responding")) }
    }

    func perform(_ action: HostAction) {
        guard confirmed(action) else {
            objectWillChange.send() // Puts the switch back.
            return
        }
        switch action {
        case .toggle:
            if status.running { work("Stopping…", ["stop"]) } else { work("Starting…", ["start"]) }
        case .update: work("Updating TailRemote…", ["update"])
        case .grantScreenRecording: openSettings("Privacy_ScreenCapture")
        case .grantAccessibility: openSettings("Privacy_Accessibility")
        case .openApp:
            if let app { NSWorkspace.shared.openApplication(at: app, configuration: .init()) }
            else { NSWorkspace.shared.open(URL(string: "https://tailremote.com/download")!) }
        }
    }

    private func confirmed(_ action: HostAction) -> Bool {
        guard status.busy == nil, let warning = status.warning(for: action) else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = warning.title
        alert.informativeText = warning.detail
        // Cancel comes first so Return can't disconnect anyone.
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: warning.button).hasDestructiveAction = action == .toggle
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func set(_ new: HostStatus) { if status != new { status = new } }

    private func work(_ label: String, _ arguments: [String]) {
        guard status.busy == nil else { return }
        status.busy = label
        Task {
            _ = await run(arguments)
            try? await Task.sleep(nanoseconds: 700_000_000)
            status.busy = nil
            await refresh()
        }
    }

    private func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    private func run(_ arguments: [String]) async -> String {
        guard let tool = app?.appendingPathComponent("Contents/MacOS/TailRemote") else { return "" }
        return await Task.detached {
            let process = Process(), pipe = Pipe()
            process.executableURL = tool
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return "" }
            DispatchQueue.global().asyncAfter(deadline: .now() + 40) { if process.isRunning { process.terminate() } }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        }.value
    }
}
