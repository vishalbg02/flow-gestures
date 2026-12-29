import AppKit

/// Holds the pointer in place during a slide without any permission: put it
/// back where the slide began. macOS also ignores movement for a moment after
/// each placement, and that pause ends by itself if FLOW ever stops.
@MainActor final class PointerPin {
    struct Driver {
        var locate: () -> CGPoint?
        var place: (CGPoint) -> Void
        /// End the pause right away, so the pointer moves with the next touch.
        var free: () -> Void
        static let system = Driver(locate:{ CGEvent(source:nil)?.location },place:{ CGWarpMouseCursorPosition($0) },
                                   free:{ CGAssociateMouseAndMouseCursorPosition(1) })
        static let none = Driver(locate:{ nil },place:{ _ in },free:{})
    }
    // Tests must not move the pointer of whoever runs them.
    var driver = NSClassFromString("XCTestCase") == nil ? Driver.system:Driver.none
    private var spot: CGPoint?
    var holding: Bool { spot != nil }

    func hold(button: Bool) {
        guard !button else { release(); return }
        if spot == nil { spot = driver.locate() }
        if let spot { driver.place(spot) }
    }
    func release() {
        guard spot != nil else { return }
        spot = nil
        driver.free()
    }
}
