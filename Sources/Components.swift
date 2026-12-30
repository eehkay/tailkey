import SwiftUI

enum KeyState: Equatable {
    case off, needsAccess, waiting
    case live(String)

    @MainActor init(_ capture: Capture) {
        if !capture.trusted { self = .needsAccess }
        else if !capture.enabled { self = .off }
        else if let name = capture.targetName { self = .live(name) }
        else { self = .waiting }
    }

    var isOn: Bool { self != .off && self != .needsAccess }

    var badge: (String, Color) {
        switch self {
        case .off: return ("Capture off", .secondary)
        case .needsAccess: return ("Setup needed", .orange)
        case .waiting: return ("Ready", .blue)
        case .live: return ("Capturing", .green)
        }
    }

    func detail(_ shortcut: String?) -> String {
        switch self {
        case .off: return "Shortcuts stay on this Mac"
        case .needsAccess: return "Needed to send shortcuts"
        case .waiting: return "Click the remote screen to start"
        case .live(let name): return shortcut.map { "Sent \($0)" } ?? "Shortcuts go to \(name)"
        }
    }
}

struct StatusBadge: View {
    let state: KeyState
    var body: some View {
        let (text, color) = state.badge
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
    }
}

struct Card<Content: View>: View {
    var tint: Color?
    @ViewBuilder let content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(spacing: 0) { content }
            .background(tint?.opacity(0.10) ?? Color.primary.opacity(0.055), in: shape)
            .overlay { shape.strokeBorder(tint?.opacity(0.35) ?? Color.primary.opacity(0.12), lineWidth: 1) }
    }
}

struct IconTile: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(color)
            .frame(width: 34, height: 34)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct FilledButton: ButtonStyle {
    var prominent = true
    var width: CGFloat?
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 12).frame(width: width, height: 28)
            .background(prominent ? Color(nsColor: .systemBlue) : Color.primary.opacity(0.12), in: shape)
            .overlay { if !prominent { shape.strokeBorder(Color.primary.opacity(0.15), lineWidth: 1) } }
            .brightness(configuration.isPressed ? -0.12 : 0)
            .contentShape(shape)
    }
}

struct SignalBars: View {
    let ms: Int
    private var level: Int { ms < 60 ? 3 : ms < 150 ? 2 : 1 }
    private var color: Color { level == 3 ? .green : level == 2 ? .yellow : .orange }
    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(1...3, id: \.self) { bar in
                RoundedRectangle(cornerRadius: 1).fill(bar <= level ? color : Color.primary.opacity(0.2))
                    .frame(width: 3, height: CGFloat(2 + bar * 3))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Capture switch in a remote window's title bar.
struct TitleBarCapture: View {
    @ObservedObject var capture: Capture
    @ObservedObject var viewer: Viewer
    var body: some View {
        let state = KeyState(capture)
        HStack(spacing: 7) {
            if viewer.swapsCommand { SwapNote().padding(.trailing, 8) }
            Circle().fill(state.badge.1).frame(width: 7, height: 7)
            Toggle("Capture Input", isOn: Binding(get: { state.isOn }, set: { _ in capture.toggle() }))
                .toggleStyle(.switch).controlSize(.mini).tint(.blue).font(.system(size: 12, weight: .medium))
        }
        .fixedSize().padding(.horizontal, 10).padding(.vertical, 4)
        .help("\(state.detail(nil)). ⌃⌥⌘Esc releases.")
    }
}

/// TailRemote's swap makes ⌘ shortcuts look broken on the remote machine, so say when it's on.
struct SwapNote: View {
    var body: some View {
        Label("Swap Ctrl / Cmd is on, so ⌘ is sent as Ctrl", systemImage: "arrow.left.arrow.right")
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.orange)
            .help("To turn it off, click Stream in TailRemote's toolbar and open Advanced & diagnostics.")
    }
}

/// Shown over a full-screen session, where the title bar is hidden.
struct ReleaseNote: View {
    var swapsCommand = false
    var body: some View {
        VStack(spacing: 5) {
            Text("⌃⌥⌘Esc to release").font(.system(size: 14, weight: .medium))
            if swapsCommand { SwapNote() }
        }
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
    }
}
