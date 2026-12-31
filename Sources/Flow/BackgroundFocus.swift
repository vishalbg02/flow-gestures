import AppKit
import SwiftUI
import FlowCore

/// macOS keeps FLOW in front after its last window closes. The next gesture
/// would then belong to an app with nothing on screen, so give the front back.
@MainActor enum BackgroundFocus {
    /// Menus, level displays and the menu bar panel do not count.
    static func hasWindow(_ windows: [NSWindow]? = nil) -> Bool {
        (windows ?? NSApp?.windows ?? []).contains { $0.isVisible && !$0.isMiniaturized && $0.styleMask.contains(.titled) && !$0.styleMask.contains(.nonactivatingPanel) }
    }
    /// The app to return to. After a lock the last one can be the login window.
    static func behind(_ last: String, own: String?) -> String {
        last.isEmpty || last == own || last == "com.apple.loginwindow" ? "com.apple.finder":last
    }
    static func isPicker(_ window: NSWindow?) -> Bool { window?.identifier?.rawValue.contains("picker") == true }
}

extension LiveTarget {
    /// With every FLOW window closed, the app used before it is the real target.
    @MainActor static func current(front: String?, own: String?, last: String, dashboard: Bool, windowOpen: Bool, shown: String) -> Self? {
        guard front == own, !windowOpen else {
            return Self(foreground:front,ownID:own,dashboard:dashboard,shown:shown)
        }
        return Self(foreground:BackgroundFocus.behind(last,own:own),ownID:own,dashboard:false,shown:"")
    }
}

extension Workspace {
    /// Quick Tools opens other apps itself, so it is left alone.
    func watchWindows() {
        QuitGuard.live = { [weak self] in self?.live == true }
        QuitGuard.stayed = { [weak self] in self?.returnFocus() }
        QuitGuard.reopened = { [weak self] in self?.openedAgain() }
        if QuitGuard.openedByHand { greet(after:.milliseconds(900)) }
        NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:nil,queue:.main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let window = note.object as? NSWindow, window.styleMask.contains(.titled), !BackgroundFocus.isPicker(window) else { return }
                self?.returnFocus()
            }
        }
        NotificationCenter.default.addObserver(forName:NSWindow.didMiniaturizeNotification,object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.returnFocus() }
        }
    }

    /// Opening FLOW while it runs starts gestures instead of showing a window.
    func openedAgain() {
        if startedBefore && !live && pendingResume == nil { startAgain() }
        returnFocus()
        greet(after:.zero)
    }
    /// Without a window, say that FLOW is running and where to find it.
    func greet(after delay: Duration) {
        Task { @MainActor [weak self] in
            do { try await Task.sleep(for:delay) } catch { return }
            guard let self, !BackgroundFocus.hasWindow(), !self.menuPresented else { return }
            let on = self.live || self.pendingResume != nil
            self.feedback.show(on ? "FLOW is on":"Gestures are off",icon:on ? "hand.draw":"hand.raised.slash",
                               still:self.reduce,style:self.config.hudStyle)
        }
    }

    /// Wait for the closing window to leave the screen first.
    func returnFocus() {
        Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.milliseconds(120)) } catch { return }
            guard let self, NSApp.isActive, !BackgroundFocus.hasWindow(), !self.menuPresented, self.picker == nil else { return }
            // A practice page nobody can see must not hold gestures back.
            if self.page.isPracticePage { self.page = .controls }
            let next = [BackgroundFocus.behind(self.lastApp,own:Bundle.main.bundleIdentifier),"com.apple.finder"].lazy.compactMap { id in
                NSRunningApplication.runningApplications(withBundleIdentifier:id).first { !$0.isTerminated }
            }.first
            guard let next else { return }
            NSApp.yieldActivation(to:next)
            next.activate()
        }
    }

    // MARK: Accessibility

    /// macOS announces a changed permission, but not to whom it belongs.
    func watchAccess() {
        accessLater = preferences?.bool(forKey:SystemAccess.laterKey) == true
        refreshAccess()
        DistributedNotificationCenter.default().addObserver(forName:Notification.Name("com.apple.accessibility.api"),object:nil,queue:.main) { [weak self] _ in
            // The new answer arrives shortly after the message.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for:.milliseconds(600))
                self?.refreshAccess()
            }
        }
        NotificationCenter.default.addObserver(forName:NSApplication.didBecomeActiveNotification,object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAccess() }
        }
    }

    func refreshAccess() {
        let allowed = SystemAccess.trusted()
        guard allowed != accessAllowed else { return }
        accessAllowed = allowed
        // Start holding the pointer right away instead of after the next restart.
        if allowed && live && keepsPointerStill && !stabilize { reconnectLive() }
    }

    /// Everything except these gestures works without permission.
    var accessWanted: Bool { !accessAllowed && !accessLater && config.needsAccess }
    func skipAccess() { accessLater = true; preferences?.set(true,forKey:SystemAccess.laterKey) }

    /// Only from a click. Never touches a permission that works.
    @discardableResult func requestAccess() -> Task<Void,Never>? {
        guard !askingAccess else { return nil }
        guard !SystemAccess.trusted() else { refreshAccess(); return nil }
        askingAccess = true
        return Task { @MainActor [weak self] in
            await SystemAccess.clearStale()
            guard let self else { return }
            if !SystemAccess.request() { _ = self.openDestination(SystemAccess.settings) }
            self.askingAccess = false
            self.refreshAccess()
        }
    }

    /// Restart the helper with the same setup. Never leaves gestures off.
    func reconnectLive() {
        guard live else { return }
        let saved = LiveResume(sound:sound.enabled,stabilize:stabilize)
        endLive("Reconnecting…",forget:false)
        pendingResume = saved
        if !resumeLive() { scheduleResume() }
    }
}

/// Shown only while a chosen gesture needs permission, and never again after Not now.
struct AccessCard: View {
    @EnvironmentObject private var m: Workspace
    @Environment(\.colorScheme) private var scheme
    var compact = false
    var body: some View {
        if m.accessWanted {
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:12) {
                    Image(systemName:"hand.raised.fill").font(.system(size:15,weight:.bold)).foregroundStyle(Ink.accent(scheme)).accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:2) {
                        Text(compact ? "Allow FLOW":"Allow FLOW to control your Mac").font(.system(size:14,weight:.bold))
                        Text(compact ? "Optional. For gestures that press keys or move windows.":
                                "Optional. You chose a gesture that presses keys, zooms, moves windows, switches desktops or locks the screen. Everything else works without this. Click Allow, then in System Settings:")
                            .font(.system(size:12)).foregroundStyle(Ink.soft).fixedSize(horizontal:false,vertical:true)
                        if !compact { steps }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    VStack(spacing:6) {
                    Button("Allow…") { m.requestAccess() }.buttonStyle(PrimaryButton()).disabled(m.askingAccess)
                        .help("Open " + AccessPane.current.path + ". " + AccessPane.current.short)
                    Button("Not now") { m.skipAccess() }.buttonStyle(.quietSmall).help("Hide this. You can allow FLOW later from the gesture’s settings.")
                    }
                }
                if compact { steps }
            }.padding(.horizontal,14).padding(.vertical,10).background(FlowSurface(radius:12))
        }
    }
    private var steps: some View {
        VStack(alignment:.leading,spacing:3) {
            ForEach(Array(AccessPane.current.steps.enumerated()),id:\.offset) { index,step in
                Text("\(index + 1). " + step).font(.system(size:12,weight:.medium)).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(.top,2)
    }
}
