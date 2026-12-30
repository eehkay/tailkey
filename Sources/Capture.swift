import AppKit
import Carbon.HIToolbox

/// Takes shortcuts away from macOS and hands them to the focused viewer window.
/// The tap exists only while capture is on and a viewer has keyboard focus.
@MainActor
final class Capture: ObservableObject {
    @Published private(set) var active = false
    /// The machine receiving shortcuts right now.
    @Published private(set) var targetName: String?
    /// Shown for a moment as proof it was sent. Never stored or logged.
    @Published private(set) var lastShortcut: String?
    @Published private(set) var trusted = AXIsProcessTrusted()
    /// On at every launch. Turning it off lasts until the app quits.
    @Published var enabled = true {
        didSet {
            if enabled && !AXIsProcessTrusted() {
                let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
            }
            refresh()
        }
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private weak var target: Viewer?
    private var held: Set<CGKeyCode> = []
    private var timer: Timer?

    init() {
        // Notices permission changes and anything the focus callbacks miss.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
                Viewer.endHidden()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func toggle() {
        if trusted { return enabled.toggle() }
        enabled = true
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private var clearShortcut: Task<Void, Never>?

    private func show(_ shortcut: String) {
        clearShortcut?.cancel()
        lastShortcut = shortcut
        clearShortcut = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled { self?.lastShortcut = nil }
        }
    }

    func refresh() {
        let nowTrusted = AXIsProcessTrusted()
        if trusted != nowTrusted { trusted = nowTrusted }
        guard enabled, nowTrusted, let viewer = Viewer.focused else { return stop() }
        if viewer !== target { stop() }
        if tap == nil { start(viewer) }
    }

    private func start(_ viewer: Viewer) {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                let capture = Unmanaged<Capture>.fromOpaque(context!).takeUnretainedValue()
                let swallow = MainActor.assumeIsolated { capture.handle(type, event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        tap = port
        target = viewer
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        active = true
        targetName = viewer.name
        viewer.captureStarted()
    }

    private func stop() {
        guard let tap else { return }
        // Never leave a key stuck down on the remote machine.
        for key in held { target?.send(key, down: false, flags: [], repeating: false) }
        held.removeAll()
        CFMachPortInvalidate(tap)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        self.tap = nil
        source = nil
        target = nil
        active = false
        targetName = nil
        clearShortcut?.cancel()
        lastShortcut = nil
    }

    /// Returns true when macOS must not see the event.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        // Input injected by software, such as someone controlling this Mac, is not ours.
        guard event.getIntegerValueField(.eventSourceUnixProcessID) == 0, let target else { return false }
        let key = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        if type == .keyUp {
            guard held.remove(key) != nil else { return false }
            target.send(key, down: false, flags: event.flags, repeating: false)
            return true
        }
        switch Self.route(key, event.flags) {
        case .release:
            DispatchQueue.main.async { self.enabled = false }
            return true
        case .local:
            return false
        case .remote:
            guard Viewer.focused === target else { return false }
            held.insert(key)
            let repeating = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            target.send(key, down: true, flags: event.flags, repeating: repeating)
            if !repeating, let label = KeyCodes.label(key, event.flags) {
                DispatchQueue.main.async { if self.active { self.show(label) } }
            }
            return true
        }
    }

    enum Route { case release, local, remote }

    nonisolated static func route(_ key: CGKeyCode, _ flags: CGEventFlags) -> Route {
        let mods = flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        if Int(key) == kVK_Escape && mods == [.maskControl, .maskAlternate, .maskCommand] { return .release }
        guard KeyCodes.dom[Int(key)] != nil else { return .local }
        // The viewer syncs the clipboard through the web view's own copy and paste.
        if mods == .maskCommand && [kVK_ANSI_C, kVK_ANSI_X, kVK_ANSI_V].contains(Int(key)) { return .local }
        if !mods.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate]) { return .remote }
        // Bare F-keys can be Mission Control and friends.
        return KeyCodes.functionKeys.contains(Int(key)) ? .remote : .local
    }
}
