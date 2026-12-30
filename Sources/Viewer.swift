import AppKit
import SwiftUI
import WebKit

/// A standalone window showing one machine's own TailRemote page.
@MainActor
final class Viewer: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private static var open: [URL: Viewer] = [:]

    /// The viewer that should receive captured keys, if any.
    static var focused: Viewer? {
        guard NSApp.isActive else { return nil }
        return open.values.first { $0.web.window?.isKeyWindow == true && $0.stageFocused }
    }

    static func show(_ url: URL, name: String, capture: Capture) {
        let viewer = open[url] ?? Viewer(url, name: name, capture: capture)
        open[url] = viewer
        Sessions.shared.open.insert(url)
        NSApp.activate(ignoringOtherApps: true)
        ensureEditMenu()
        viewer.window.makeKeyAndOrderFront(nil)
    }

    /// Web views only get ⌘C, ⌘X and ⌘V through an Edit menu.
    private static func ensureEditMenu() {
        let main = NSApp.mainMenu ?? NSMenu()
        let paste = #selector(NSText.paste(_:))
        if main.items.contains(where: { $0.submenu?.items.contains { $0.action == paste } == true }) { return }
        if main.items.isEmpty { main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = NSMenu() }
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: paste, keyEquivalent: "v")
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
    }

    let window: NSWindow
    let web: WKWebView
    let name: String
    private var note: NSView?
    private let url: URL
    private weak var capture: Capture?
    private(set) var stageFocused = false
    private var titleWatch: NSKeyValueObservation?

    // Capture only applies to the remote screen, not to text boxes in TailRemote's own panels.
    private static let script = """
    (() => {
      const stage = () => document.getElementById('stage');
      const ready = () => {
        const a = document.activeElement, s = stage();
        return Boolean(s) && (!a || a === document.body || a === s || s.contains(a));
      };
      let last = null;
      const report = () => { const r = ready(); if (r !== last) { last = r; webkit.messageHandlers.stage.postMessage(r); } };
      addEventListener('focusin', report, true);
      addEventListener('focusout', () => setTimeout(report), true);
      report();
      window.__remoteCapture = (down, code, mods, repeat) => stage()?.dispatchEvent(
        new KeyboardEvent(down ? 'keydown' : 'keyup', {
          code, key: code, repeat, bubbles: true, cancelable: true,
          shiftKey: !!(mods & 1), ctrlKey: !!(mods & 2), altKey: !!(mods & 4), metaKey: !!(mods & 8),
          modifierCapsLock: !!(mods & 16),
        }));
    })();
    """

    init(_ url: URL, name: String, capture: Capture) {
        self.url = url
        self.name = name
        self.capture = capture
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        config.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        config.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800), configuration: config)
        window = NSWindow(contentRect: web.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        super.init()
        config.userContentController.add(self, name: "stage")
        web.navigationDelegate = self
        web.uiDelegate = self
        window.title = name
        window.contentView = web
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .fullScreenPrimary
        window.delegate = self
        window.center()
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .trailing
        let toggle = NSHostingView(rootView: TitleBarCapture(capture: capture))
        toggle.frame.size = toggle.fittingSize
        accessory.view = toggle
        window.addTitlebarAccessoryViewController(accessory)
        titleWatch = web.observe(\.title) { [weak self] web, _ in
            MainActor.assumeIsolated { if let t = web.title, !t.isEmpty { self?.window.title = t } }
        }
        web.load(URLRequest(url: url))
    }

    func send(_ key: CGKeyCode, down: Bool, flags: CGEventFlags, repeating: Bool) {
        guard let code = KeyCodes.dom[Int(key)] else { return }
        let mods = (flags.contains(.maskShift) ? 1 : 0) | (flags.contains(.maskControl) ? 2 : 0)
            | (flags.contains(.maskAlternate) ? 4 : 0) | (flags.contains(.maskCommand) ? 8 : 0)
            | (flags.contains(.maskAlphaShift) ? 16 : 0)
        web.evaluateJavaScript("window.__remoteCapture?.(\(down),'\(code)',\(mods),\(repeating)),0")
    }

    /// In full screen the title bar key is hidden, so say how to get out.
    func captureStarted() {
        let fullScreen = web.fullscreenState != .notInFullscreen || web.window?.styleMask.contains(.fullScreen) == true
        guard fullScreen, note == nil else { return }
        let view = NSHostingView(rootView: ReleaseNote())
        view.translatesAutoresizingMaskIntoConstraints = false
        web.addSubview(view)
        NSLayoutConstraint.activate([view.centerXAnchor.constraint(equalTo: web.centerXAnchor),
                                     view.topAnchor.constraint(equalTo: web.topAnchor, constant: 48)])
        note = view
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.note?.removeFromSuperview()
            self?.note = nil
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        stageFocused = message.body as? Bool ?? false
        capture?.refresh()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        window.makeFirstResponder(web)
        capture?.refresh()
    }
    func windowDidResignKey(_ notification: Notification) { capture?.refresh() }

    func windowWillClose(_ notification: Notification) {
        stageFocused = false
        capture?.refresh()
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        web.load(URLRequest(url: URL(string: "about:blank")!))
        Self.open[url] = nil
        Sessions.shared.open.remove(url)
    }

    // MARK: Web page plumbing

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let next = action.request.url, action.targetFrame?.isMainFrame != false else { return .allow }
        if next.scheme == "about" || next.scheme == "blob" || (next.host == url.host && next.port == url.port) { return .allow }
        if ["https", "http"].contains(next.scheme) { NSWorkspace.shared.open(next) }
        return .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        stageFocused = false
        capture?.refresh()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard window.isVisible, (error as NSError).code != NSURLErrorCancelled else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn't connect"
        alert.informativeText = error.localizedDescription
        alert.beginSheetModal(for: window)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        return await panel.beginSheetModal(for: window) == .OK ? panel.urls : nil
    }
}
