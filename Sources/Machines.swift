import ServiceManagement
import SwiftUI

@MainActor
final class Model: ObservableObject {
    @Published var peers: [Peer] = []
    @Published var message: String?
    @Published var loading = false
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled

    func setOpensAtLogin(_ on: Bool) {
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { NSSound.beep() }
        opensAtLogin = SMAppService.mainApp.status == .enabled
        if on && SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            peers = try await PeerFinder.find()
            message = peers.isEmpty ? "No machines are sharing. Open TailRemote on the one you want to reach." : nil
        } catch {
            peers = []
            message = error.localizedDescription
        }
    }
}

/// Which machines have a remote window open.
@MainActor
final class Sessions: ObservableObject {
    static let shared = Sessions()
    @Published var open: Set<URL> = []
}

/// Connects the live app state to `MachinesView`.
struct Panel: View {
    @ObservedObject var capture: Capture
    @ObservedObject var model: Model
    @ObservedObject var host: Host
    @ObservedObject var sessions = Sessions.shared
    let compact: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MachinesView(peers: model.peers, open: sessions.open, message: model.message, loading: model.loading,
                     key: KeyState(capture), shortcut: capture.lastShortcut, compact: compact, atLogin: model.opensAtLogin,
                     host: host.status, manageHost: { host.perform($0) },
                     connect: { Viewer.show($0.url, name: $0.name, capture: capture) },
                     refresh: { Task { await model.load() } },
                     toggle: { capture.toggle() },
                     setAtLogin: { model.setOpensAtLogin($0) },
                     openWindow: {
                         openWindow(id: "main")
                         NSApp.activate(ignoringOtherApps: true)
                     })
            .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
            .task { await model.load() }
            .task { await host.watch() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await model.load() }
                Task { await host.refresh() }
            }
    }
}

struct MachinesView: View {
    let peers: [Peer]
    let open: Set<URL>
    let message: String?
    let loading: Bool
    let key: KeyState
    let shortcut: String?
    let compact: Bool
    let atLogin: Bool
    let host: HostStatus
    let manageHost: (HostAction) -> Void
    let connect: (Peer) -> Void
    let refresh: () -> Void
    let toggle: () -> Void
    let setAtLogin: (Bool) -> Void
    let openWindow: () -> Void
    @State private var copied = false
    @State private var selected: Peer.ID?
    @FocusState private var listFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if compact { Text("Tailkey").font(.system(size: 13, weight: .semibold)) }
                    Spacer()
                    StatusBadge(state: key)
                }
                .frame(height: 28)
                section("Keyboard")
                captureCard
                HStack {
                    section("Share This Mac")
                    Spacer()
                    if host.installed {
                        Button("Open TailRemote") { manageHost(.openApp) }
                            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 10)
                hostCard
                HStack {
                    section("My Devices")
                    Spacer()
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary).opacity(loading ? 0.35 : 1)
                            .frame(width: 22, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(loading).keyboardShortcut("r")
                    .help("Refresh").accessibilityLabel("Refresh devices")
                }
                .padding(.top, 10)
                devices
            }
            .padding(.horizontal, 16).padding(.top, compact ? 10 : 8).padding(.bottom, 18)
            Divider()
            footer
        }
        .frame(width: compact ? 360 : 480)
    }

    private func section(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
    }

    private var captureCard: some View {
        let missing = key == .needsAccess
        return Card(tint: missing ? .orange : nil) {
            row(symbol: missing ? "hand.raised.fill" : "keyboard", color: missing ? .orange : .blue) {
                Text(missing ? "Accessibility" : "Capture Input").font(.system(size: 14, weight: .semibold))
                Text(key == .waiting && open.isEmpty ? "Starts when you connect" : key.detail(shortcut)).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            } trailing: {
                if missing {
                    Button("Grant", action: toggle).buttonStyle(FilledButton())
                } else {
                    Toggle("Capture Input", isOn: Binding(get: { key.isOn }, set: { _ in toggle() }))
                        .toggleStyle(.switch).tint(.blue).labelsHidden()
                }
            }
            if key.isOn {
                Divider().padding(.leading, 58)
                HStack {
                    Text("Release your keyboard")
                    Spacer()
                    Text("⌃⌥⌘Esc").fontWeight(.medium)
                }
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .padding(.leading, 58).padding(.trailing, 14).frame(height: 32)
            }
        }
    }

    private var hostCard: some View {
        Card(tint: host.needsPermission ? .orange : nil) {
            row(symbol: "dot.radiowaves.left.and.right", color: .blue) {
                Text("Sharing").font(.system(size: 14, weight: .semibold))
                Text(host.detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
            } trailing: {
                if host.installed {
                    Toggle("Share this Mac", isOn: Binding(get: { host.running || host.busy == "Starting…" },
                                                           set: { _ in manageHost(.toggle) }))
                        .toggleStyle(.switch).tint(.blue).labelsHidden().disabled(host.busy != nil)
                } else {
                    Button("Get TailRemote") { manageHost(.openApp) }.buttonStyle(FilledButton())
                }
            }
            if host.running && host.needsScreenRecording {
                permission("Screen Recording", "View this Mac's screen", "record.circle", .grantScreenRecording)
            }
            if host.running && host.needsAccessibility {
                permission("Accessibility", "Control mouse and keyboard", "cursorarrow.click.2", .grantAccessibility)
            }
            if host.needsPermission {
                Text("Turn on TailRemote in the list that opens. If it isn't there, open TailRemote and click Grant.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 58).padding(.trailing, 14).padding(.bottom, 12)
            }
            if !compact, host.running, let url = host.url {
                Divider().padding(.leading, 58)
                HStack {
                    Text(url.host ?? "").lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button(copied ? "Copied" : "Copy link") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url.absoluteString, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color(nsColor: .systemBlue))
                }
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .padding(.leading, 58).padding(.trailing, 14).frame(height: 34)
            }
            if host.running, host.busy == nil, let version = host.update {
                Divider().padding(.leading, 58)
                HStack {
                    Text("TailRemote \(version) is available")
                    Spacer()
                    Button("Update") { manageHost(.update) }
                        .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color(nsColor: .systemBlue))
                }
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .padding(.leading, 58).padding(.trailing, 14).frame(height: 34)
            }
        }
    }

    private func permission(_ title: String, _ detail: String, _ symbol: String, _ action: HostAction) -> some View {
        VStack(spacing: 0) {
            Divider().padding(.leading, 58)
            row(symbol: symbol, color: .orange) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            } trailing: {
                Button("Grant") { manageHost(action) }.buttonStyle(FilledButton())
                    .accessibilityLabel("Grant \(title) to TailRemote")
            }
        }
    }

    @ViewBuilder private var devices: some View {
        if peers.isEmpty {
            Card {
                Text(message ?? "Looking for devices…").font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading).padding(12)
            }
        } else if peers.count > 6 {
            ScrollView { deviceList }.frame(height: 340)
        } else {
            deviceList
        }
    }

    private var deviceList: some View {
        Card {
            ForEach(peers) { peer in
                let isOpen = open.contains(peer.url)
                if peer.id != peers.first?.id { Divider().padding(.leading, 58) }
                row(symbol: peer.os == "macOS" ? "laptopcomputer" : "display", color: .blue) {
                    Text(peer.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 5) {
                        if let ms = peer.latency { SignalBars(ms: ms); Text("\(ms) ms") }
                        if isOpen { Text(peer.latency == nil ? "Connected" : "· Connected") }
                    }
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                } trailing: {
                    Button(isOpen ? "Show" : "Connect") { connect(peer) }
                        .buttonStyle(FilledButton(prominent: !isOpen, width: 88))
                        .accessibilityLabel("\(isOpen ? "Show" : "Connect to") \(peer.name)")
                }
                .background(Color.primary.opacity(listFocused && selected == peer.id ? 0.08 : 0))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .focusable().focused($listFocused).focusEffectDisabled()
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-1) }
        .onKeyPress(.return) {
            guard let peer = peers.first(where: { $0.id == selected }) else { return .ignored }
            connect(peer)
            return .handled
        }
    }

    private func row(symbol: String, color: Color, @ViewBuilder text: () -> some View,
                     @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) { text() }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 12).frame(height: 54)
    }

    private var footer: some View {
        HStack {
            if compact {
                Button("Open window", action: openWindow)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            } else {
                Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"))
                    .monospacedDigit()
                Spacer()
                Toggle("Launch at login", isOn: Binding(get: { atLogin }, set: setAtLogin)).toggleStyle(.checkbox)
            }
        }
        .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 20).frame(height: 44)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let current = peers.firstIndex { $0.id == selected }
        let next = current.map { min(max($0 + step, 0), peers.count - 1) } ?? (step > 0 ? 0 : peers.count - 1)
        selected = peers[next].id
        return .handled
    }
}
