import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

/// Sends real mouse events to the menu bar panel, so a control that only looks
/// right cannot pass.
final class MenuClickTests: XCTestCase {
    @MainActor private final class Panel {
        let window: NSPanel, host: NSView
        private(set) var opened = [NSMenu]()
        private var token: NSObjectProtocol?
        init(_ view: some View, width: CGFloat = 366) {
            _ = NSApplication.shared
            let hosting = NSHostingView(rootView:view)
            hosting.frame = NSRect(origin:.zero,size:hosting.fittingSize)
            host = hosting
            window = NSPanel(contentRect:hosting.frame,styleMask:[.titled,.fullSizeContentView,.nonactivatingPanel],backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.setFrameOrigin(NSPoint(x:-3000,y:-3000))
            window.orderFrontRegardless()
            token = NotificationCenter.default.addObserver(forName:NSMenu.didBeginTrackingNotification,object:nil,queue:nil) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let menu = note.object as? NSMenu else { return }
                    self?.opened.append(menu)
                    // Tracking has its own loop, so close the menu from inside it.
                    let timer = Timer(timeInterval:0.02,repeats:false) { _ in MainActor.assumeIsolated { menu.cancelTrackingWithoutAnimation() } }
                    RunLoop.current.add(timer,forMode:.common); RunLoop.current.add(timer,forMode:.eventTracking)
                }
            }
        }
        func settle() async throws { try await Task.sleep(for:.milliseconds(400)); host.layoutSubtreeIfNeeded() }
        /// Distances from the panel's top left.
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            let p = NSPoint(x:x,y:host.bounds.height-y), time = ProcessInfo.processInfo.systemUptime
            func event(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with:type,location:p,modifierFlags:[],timestamp:time,windowNumber:window.windowNumber,context:nil,
                                   eventNumber:1,clickCount:1,pressure:type == .leftMouseDown ? 1:0)!
            }
            NSApp.postEvent(event(.leftMouseUp),atStart:false)
            window.sendEvent(event(.leftMouseDown))
            window.sendEvent(event(.leftMouseUp))
            try await Task.sleep(for:.milliseconds(120))
        }
        func close() { if let token { NotificationCenter.default.removeObserver(token) }; window.close() }
    }

    /// The header holds three 30-point buttons: settings, more options and quit.
    @MainActor func testMoreOptionsOpensAcrossItsWholeButton() async throws {
        let m = Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let panel = Panel(MenuContent(session:m.runtime).environmentObject(m))
        defer { panel.close() }
        try await panel.settle()
        let top = panel.host.safeAreaInsets.top + 14
        for (dx,dy) in [(15.0,15.0),(3,3),(27,3),(3,27),(27,27)] {
            let before = panel.opened.count
            try await panel.click(288+dx,top+dy)
            XCTAssertEqual(panel.opened.count,before+1,"\(dx) \(dy)")
            XCTAssertTrue(panel.opened.last?.items.contains { $0.title == "Refresh devices" } == true)
        }
        // The profile menu fills its row as well.
        let row = panel.opened.count
        var hits = 0
        for y in stride(from:top+90,through:top+190,by:5) {
            let before = panel.opened.count
            try await panel.click(330,y)
            if panel.opened.count > before, panel.opened.last?.items.contains(where:{ $0.title == "Automatic" }) == true { hits += 1 }
        }
        XCTAssertGreaterThanOrEqual(hits,4,"after \(row)")
    }
}
