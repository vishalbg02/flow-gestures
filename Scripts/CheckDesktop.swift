import SwiftUI
import FlowCore

// Standalone diagnostic. No production launch, global event posting, gesture
// service, saved profile, hotkey reservation or accessibility permission.
@main private struct DesktopApp: App {
    @StateObject private var model = Workspace(file: FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString).appendingPathComponent("settings.json"), appearance:true)

    var body: some Scene {
        Window("FLOW desktop check", id:"main") {
            Dashboard().environmentObject(model).preferredColorScheme(.dark)
                .task {
                    model.simulatedFront = "com.apple.finder"
                    model.reduce = true
                    model.page = .controls
                    model.light = ScreenLevel(display:0,value:0.54)
                    await DesktopCheck().run(model)
                }
        }.windowStyle(.hiddenTitleBar).restorationBehavior(.disabled)
            .defaultSize(width:1112,height:758)
    }
}

@MainActor private final class DesktopCheck {
    var entered = 0, exited = 0
    func pause(_ ms: Int) async { try? await Task.sleep(for:.milliseconds(ms)) }
    func wait(_ check: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline && !Task.isCancelled {
            if check() { return true }
            await pause(80)
        }
        return check()
    }
    func fail(_ reason:String) -> Never {
        print("FAIL \(reason)")
        exit(1)
    }
    func probe(_ view:NSView) -> DashboardWindow.Probe? {
        if let p = view as? DashboardWindow.Probe { return p }
        for child in view.subviews {
            if let p = probe(child) { return p }
        }
        return nil
    }

    // Target the center of the actual SwiftUI button inside this window.
    func click(_ p:DashboardWindow.Probe, in window:NSWindow) {
        guard p.window === window, !p.bounds.isEmpty, window.isKeyWindow else { fail("Missing button or focus") }
        let point = p.convert(NSPoint(x:p.bounds.midX,y:p.bounds.midY),to:nil)
        let now = ProcessInfo.processInfo.systemUptime
        func event(_ type:NSEvent.EventType,_ time:Double) -> NSEvent {
            NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:time,
                               windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
        }
        NSApp.postEvent(event(.leftMouseUp,now+0.04),atStart:true)
        window.sendEvent(event(.leftMouseDown,now))
    }

    func run(_ model:Workspace) async {
        await pause(500)
        guard let window = NSApp.windows.first(where:{$0.isVisible && $0.contentView.flatMap(probe) != nil}),
              let host = window.contentView, let button = probe(host), let mode = button.mode else { fail("No dashboard") }
        window.ignoresMouseEvents = true
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        guard await wait({ window.isKeyWindow }) else { fail("Window inactive") }
        await pause(350)
        let original = window.frame
        guard mode.window === window, mode.title == "Enter Full Screen",
              !window.styleMask.contains(.fullScreen) else { fail("Unexpected initial state") }
        guard CommandLine.arguments.last == "--full-screen" else { fail("Pass a check name") }
        let center = NotificationCenter.default
        let enter = center.addObserver(forName:NSWindow.didEnterFullScreenNotification,object:window,queue:.main) { _ in
            MainActor.assumeIsolated { self.entered += 1 }
        }
        let leave = center.addObserver(forName:NSWindow.didExitFullScreenNotification,object:window,queue:.main) { _ in
            MainActor.assumeIsolated { self.exited += 1 }
        }
        print("Initial \(original)")
        click(button,in:window)
        guard await wait({ self.entered == 1 && mode.full }) else { fail("Entry timed out") }
        await pause(350)
        print("Observed \(window.frame), \(mode.title)")
        // The camera housing can reserve a strip across the top in full screen.
        guard window.styleMask.contains(.fullScreen), let screen = window.screen,
              screen.frame.contains(window.frame), window.frame.width == screen.frame.width,
              window.frame.minY == screen.frame.minY, window.frame.height >= screen.visibleFrame.height,
              mode.window === window, mode.title == "Exit Full Screen" else { fail("Incorrect full-screen state") }
        print("PASS full screen \(window.frame), \(mode.title)")
        if let image = host.bitmapImageRepForCachingDisplay(in:host.bounds) {
            host.cacheDisplay(in:host.bounds,to:image)
            let path = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("controls.png")
            try? image.representation(using:.png,properties:[:])?.write(to:path)
        }
        model.page = .gestures
        await pause(450)
        guard mode.full, let exitButton = probe(host), exitButton.mode === mode else { fail("Lost window on navigation") }
        click(exitButton,in:window)
        guard await wait({ self.exited == 1 && !mode.full }) else { fail("Exit timed out") }
        await pause(350)
        center.removeObserver(enter)
        center.removeObserver(leave)
        guard entered == 1, exited == 1, !window.styleMask.contains(.fullScreen),
              original == window.frame, mode.window === window, mode.title == "Enter Full Screen",
              !model.live, !model.runtime.running else { fail("Restoration failed \(window.frame)") }
        print("PASS restored \(window.frame), \(mode.title), one entry and one exit")
        exit(0)
    }

}
