import AppKit
import SwiftUI

/// Only the test window receives events. Intercept requests before AppKit
/// can change Spaces. This fixture never launches the app or touches devices.
@MainActor private final class FixtureWindow: NSWindow {
    var requests = 0
    override func toggleFullScreen(_ sender: Any?) { requests += 1 }
}

@main private enum WindowCheck {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let frame = NSRect(x:0,y:0,width:300,height:90)
        let window = FixtureWindow(contentRect:frame,styleMask:[.titled,.resizable],backing:.buffered,defer:false)
        let host = NSHostingView(rootView:WindowModeButton().frame(width:300,height:90))
        window.contentView = host
        host.frame = frame
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.setFrameOrigin(NSPoint(x:-9000,y:-9000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        RunLoop.current.run(until:Date().addingTimeInterval(0.35))
        host.layoutSubtreeIfNeeded()
        func click(_ location: NSPoint) {
            let now = ProcessInfo.processInfo.systemUptime
            func event(_ kind:NSEvent.EventType,_ stamp:Double) -> NSEvent {
                NSEvent.mouseEvent(with:kind,location:location,modifierFlags:[],timestamp:stamp,
                                   windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            // This process's local queue only. AppKit can consume the release
            // synchronously while dispatching the initial button event.
            NSApp.postEvent(event(.leftMouseUp,now+0.04),atStart:true)
            window.sendEvent(event(.leftMouseDown,now))
            RunLoop.current.run(until:Date().addingTimeInterval(0.15))
            if let up = NSApp.nextEvent(matching:.leftMouseUp,until:Date(),inMode:.default,dequeue:true),
               up.window === window { window.sendEvent(up) }
            RunLoop.current.run(until:Date().addingTimeInterval(0.15))
        }
        let center = NSPoint(x:150,y:45)
        click(NSPoint(x:20,y:45))
        precondition(window.requests == 0,"A click outside the control triggered a request")
        click(center)
        precondition(window.requests == 1,"Expected one full-screen request")
        window.collectionBehavior = [.fullScreenNone]
        click(center)
        precondition(window.requests == 1,"Requested full screen for a disallowed window")
        window.collectionBehavior = [.fullScreenPrimary]
        click(center)
        precondition(window.requests == 2,"Control did not recover")
        print("PASS offscreen full-screen button, outside click, disabled window and recovery")
    }
}
