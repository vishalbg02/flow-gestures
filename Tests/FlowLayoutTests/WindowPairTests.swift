import XCTest
@testable import Flow

@MainActor private final class FakeWindow: PairWindow {
    let pid: Int32
    var name: String { "Test \(pid)" }
    let original: CGRect
    var frame: CGRect
    var writes = 0
    var blocked = false
    var refusal: ((FakeWindow) throws -> Void)?

    init(_ pid: Int32) {
        self.pid = pid
        original = CGRect(x:100 * Int(pid),y:50,width:300,height:400)
        frame = original
    }
    func checkedFrame() throws -> CGRect {
        guard !blocked else { throw PairFailure("Unavailable or not resizable") }
        return frame
    }
    func setSize(_ size: CGSize) throws {
        writes += 1
        frame.size = size
        try refusal?(self)
    }
    func setPosition(_ point: CGPoint) throws {
        writes += 1
        frame.origin = point
        try refusal?(self)
    }
}

final class WindowPairTests: XCTestCase {
    private let screen = PairDisplay(id:1,frame:CGRect(x:0,y:0,width:1440,height:900),
                                     work:CGRect(x:55,y:30,width:1385,height:870))

    func testOddWidthAndSecondaryDisplayAboveLeft() {
        let rect = CGRect(x:-1439,y:901,width:1439,height:808)
        let converted = PairDisplay.accessibilityRect(rect,primaryHeight:900)
        XCTAssertEqual(converted,CGRect(x:-1439,y:-809,width:1439,height:808))
        let screen = PairDisplay(id:20,frame:converted,work:converted)
        let sides = screen.halves
        XCTAssertEqual(sides[0].maxX,sides[1].minX)
        XCTAssertEqual(sides[0].union(sides[1]),screen.work)
        XCTAssertEqual(sides[1].width-sides[0].width,1)
    }

    func testRestoreUsesHeldHandlesAndOriginalFrames() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            try layout.arrange(a,b)
            XCTAssertEqual(a.frame,screen.halves[0])
            XCTAssertEqual(b.frame,screen.halves[1])
            XCTAssertTrue(layout.canRestore)
            XCTAssertThrowsError(try layout.arrange(b,a))
            try layout.restore()
            XCTAssertEqual(a.frame,a.original)
            XCTAssertEqual(b.frame,b.original)
            XCTAssertFalse(layout.canRestore)
        }
    }

    func testPreflightBlocksEitherWindowAndCrossDisplayMoves() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            XCTAssertThrowsError(try layout.arrange(a,a))
            b.blocked = true
            XCTAssertThrowsError(try layout.arrange(a,b))
            b.blocked = false
            b.frame.origin.x = -20
            XCTAssertThrowsError(try layout.arrange(a,b))
            XCTAssertEqual(a.writes+b.writes,0)
            XCTAssertFalse(layout.canRestore)
        }
    }

    func testSecondWindowReportsFailureAfterMovingAndBothRollBack() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            b.refusal = { window in
                if window.writes == 1 { throw PairFailure("Late failure") }
            }
            XCTAssertThrowsError(try layout.arrange(a,b))
            XCTAssertEqual(a.frame,a.original)
            XCTAssertEqual(b.frame,b.original)
            XCTAssertFalse(layout.canRestore)
        }
    }

    func testPartialRollbackRetriesOnlyUnrestoredHandle() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            b.refusal = { window in
                window.blocked = true
                throw PairFailure("Busy")
            }
            XCTAssertThrowsError(try layout.arrange(a,b))
            XCTAssertEqual(a.frame,a.original)
            XCTAssertTrue(layout.canRestore)
            let successfulWrites = a.writes
            b.refusal = nil
            b.blocked = false
            try layout.restore()
            XCTAssertEqual(a.writes,successfulWrites)
            XCTAssertEqual(b.frame,b.original)
            XCTAssertFalse(layout.canRestore)
        }
    }

    func testChangedDisplayRefusesRestoreUntilReconnected() async throws {
        try await MainActor.run {
            var connected = [self.screen]
            let layout = WindowPairLayout { connected }
            let a = FakeWindow(1), b = FakeWindow(2)
            try layout.arrange(a,b)
            let writes = a.writes+b.writes
            connected = [PairDisplay(id:2,frame:screen.frame,work:screen.work)]
            XCTAssertThrowsError(try layout.restore())
            XCTAssertTrue(layout.canRestore)
            XCTAssertEqual(writes,a.writes+b.writes)
            connected = [self.screen]
            try layout.restore()
            XCTAssertEqual(a.frame,a.original)
            XCTAssertEqual(b.frame,b.original)
        }
    }

    func testDisplayChangeDuringArrangeStopsWritesAndPreservesRecovery() async throws {
        try await MainActor.run {
            var connected = [self.screen]
            let layout = WindowPairLayout { connected }
            let a = FakeWindow(1), b = FakeWindow(2)
            a.refusal = { _ in connected = [] }
            XCTAssertThrowsError(try layout.arrange(a,b))
            XCTAssertEqual(a.writes,1)
            XCTAssertEqual(b.writes,0)
            XCTAssertTrue(layout.canRestore)
            a.refusal = nil
            connected = [self.screen]
            try layout.restore()
            XCTAssertEqual(a.frame,a.original)
            XCTAssertEqual(b.writes,0)
        }
    }

    func testRestoreAvoidsCrossDisplayMoves() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            try layout.arrange(a,b)
            a.frame.origin.x = -100
            let writes = a.writes
            XCTAssertThrowsError(try layout.restore())
            XCTAssertEqual(a.writes,writes)
            XCTAssertEqual(b.frame,b.original)
            XCTAssertTrue(layout.canRestore)
            a.frame = screen.halves[0]
            try layout.restore()
            XCTAssertEqual(a.frame,a.original)
        }
    }

    func testSilentClampingIsDetectedAndForgetNeverWrites() async throws {
        try await MainActor.run {
            let layout = WindowPairLayout { [self.screen] }
            let a = FakeWindow(1), b = FakeWindow(2)
            a.refusal = { window in
                if window.writes == 1 { window.frame.origin.x += 40 }
            }
            XCTAssertThrowsError(try layout.arrange(a,b))
            XCTAssertEqual(a.frame,a.original)
            XCTAssertEqual(b.writes,0)
            a.refusal = nil
            try layout.arrange(a,b)
            let writes = a.writes+b.writes
            layout.forget()
            XCTAssertFalse(layout.canRestore)
            try layout.restore()
            XCTAssertEqual(writes,a.writes+b.writes)
        }
    }
}
