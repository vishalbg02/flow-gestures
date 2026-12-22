import AppKit
import SwiftUI

/// Only the window containing the dashboard may receive the command. In
/// particular, never use NSApp.keyWindow while the menu or picker has focus.
@MainActor final class WindowMode: ObservableObject {
    private(set) weak var window: NSWindow?
    @Published private(set) var full = false

    func attach(_ target: NSWindow?) {
        window = target
        update(target)
    }
    func update(_ target: NSWindow?) {
        guard target === window else { return }
        let next = target?.styleMask.contains(.fullScreen) == true
        if full != next { full = next }
    }
    var title: String { full ? "Exit Full Screen" : "Enter Full Screen" }
    @discardableResult
    func toggle(using perform: @MainActor (NSWindow) -> Void = { $0.toggleFullScreen(nil) }) -> Bool {
        guard let window, window.styleMask.contains(.resizable),
              !window.collectionBehavior.contains(.fullScreenNone),
              window.attachedSheet == nil else { return false }
        perform(window)
        return true
    }
}

struct DashboardWindow: NSViewRepresentable {
    let mode: WindowMode
    final class Probe: NSView {
        weak var mode: WindowMode?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            mode?.attach(window)
        }
    }
    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.mode = mode
        return probe
    }
    func updateNSView(_ view: Probe, context: Context) {}
}

struct WindowModeButton: View {
    @StateObject private var mode = WindowMode()
    var body: some View {
        Button { mode.toggle() } label: {
            Image(systemName:mode.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size:15,weight:.medium)).frame(width:30,height:32).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(mode.title).accessibilityLabel(mode.title)
        .accessibilityIdentifier("flow.window.fullscreen")
        .background(DashboardWindow(mode:mode).allowsHitTesting(false))
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didEnterFullScreenNotification)) {
            mode.update($0.object as? NSWindow)
        }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didExitFullScreenNotification)) {
            mode.update($0.object as? NSWindow)
        }
    }
}
