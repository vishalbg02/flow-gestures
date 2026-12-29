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
        private var token: NSObjectProtocol?, ending: NSObjectProtocol?
        private var tracking = 0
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
                    self?.opened.append(menu); self?.tracking += 1
                    // Tracking has its own loop, so close the menu from inside it.
                    let timer = Timer(timeInterval:0.02,repeats:false) { _ in MainActor.assumeIsolated { menu.cancelTrackingWithoutAnimation() } }
                    RunLoop.current.add(timer,forMode:.common); RunLoop.current.add(timer,forMode:.eventTracking)
                }
            }
            ending = NotificationCenter.default.addObserver(forName:NSMenu.didEndTrackingNotification,object:nil,queue:nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.tracking -= 1 }
            }
        }
        func settle() async throws { try await Task.sleep(for:.milliseconds(400)); host.layoutSubtreeIfNeeded() }
        /// Distances from the panel's top left.
        /// A busy Mac can open or close a menu late, so wait for both.
        func click(_ x: CGFloat, _ y: CGFloat, menu: Bool = false) async throws {
            let before = opened.count
            let p = NSPoint(x:x,y:host.bounds.height-y), time = ProcessInfo.processInfo.systemUptime
            func event(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with:type,location:p,modifierFlags:[],timestamp:time,windowNumber:window.windowNumber,context:nil,
                                   eventNumber:1,clickCount:1,pressure:type == .leftMouseDown ? 1:0)!
            }
            NSApp.postEvent(event(.leftMouseUp),atStart:false)
            window.sendEvent(event(.leftMouseDown))
            window.sendEvent(event(.leftMouseUp))
            let limit = Date().addingTimeInterval(menu ? 2:0.12)
            while Date() < limit, !menu || opened.count == before { try await Task.sleep(for:.milliseconds(20)) }
            let closed = Date().addingTimeInterval(2)
            while Date() < closed, tracking > 0 { try await Task.sleep(for:.milliseconds(20)) }
            while NSApp.nextEvent(matching:[.leftMouseUp],until:nil,inMode:.default,dequeue:true) != nil {}
            try await Task.sleep(for:.milliseconds(60))
        }
        func close() { for item in [token,ending].compactMap({ $0 }) { NotificationCenter.default.removeObserver(item) }; window.close() }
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
            try await panel.click(288+dx,top+dy,menu:true)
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
