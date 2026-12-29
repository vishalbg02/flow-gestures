import AppKit

/// Asks before FLOW quits, because gestures stop with it. A restart, a shutdown
/// or another app that asks FLOW to quit is never held up.
@MainActor final class QuitGuard: NSObject, NSApplicationDelegate {
    static let askKey = "quit.ask"
    static var live: () -> Bool = { false }
    static var stayed: () -> Void = {}
    var preferences = UserDefaults.standard
    var fromSystem: () -> Bool = { NSAppleEventManager.shared().currentAppleEvent != nil }
    /// Returns whether to quit, and whether to stop asking.
    var ask: (NSAlert) -> (quit: Bool, silent: Bool) = { alert in
        NSApp.activate(ignoringOtherApps:true)
        return (alert.runModal() == .alertSecondButtonReturn,alert.suppressionButton?.state == .on)
    }
    private var asking = false

    static func alert(live: Bool) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Quit FLOW?"
        alert.informativeText = (live ? "Your trackpad gestures stop until you open FLOW again.":"FLOW leaves the menu bar until you open it again.") +
            " To keep it running, close the window instead."
        // Return and Escape both keep FLOW, so a slip can't quit it.
        alert.addButton(withTitle:"Keep Running")
        alert.addButton(withTitle:"Quit FLOW")
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].hasDestructiveAction = true
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don’t ask again"
        return alert
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !fromSystem(), preferences.object(forKey:Self.askKey) as? Bool ?? true else { return .terminateNow }
        guard !asking else { return .terminateCancel }
        asking = true
        defer { asking = false }
        let answer = ask(Self.alert(live:Self.live()))
        guard answer.quit else { Self.stayed(); return .terminateCancel }
        if answer.silent { preferences.set(false,forKey:Self.askKey) }
        return .terminateNow
    }
}
