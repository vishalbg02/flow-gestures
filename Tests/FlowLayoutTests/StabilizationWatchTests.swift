import XCTest
@testable import Flow

final class StabilizationWatchTests:XCTestCase {
    func testReleaseRechecksRevocationWithoutWaitingForNextPeriodicCheck() {
        var watch = StabilizationWatch()
        var calls = 0
        var allowed = true
        func check(_ time:Double,_ committing:Bool = false) -> Bool {
            watch.healthy(at:time,committing:committing,available:{ true },trusted:{
                calls += 1
                return allowed
            })
        }
        XCTAssertTrue(check(1))
        for i in 1...59 { XCTAssertTrue(check(1+Double(i)/60)) }
        XCTAssertEqual(calls,1)
        XCTAssertTrue(check(2))
        allowed = false
        XCTAssertFalse(check(2.01,true))
        XCTAssertEqual(calls,3)
        XCTAssertFalse(check(2.02))
        XCTAssertEqual(calls,4)
    }

    func testFilterFailureSkipsTrustQueryAndCannotCommitThePendingLift() throws {
        var watch = StabilizationWatch()
        var stream = LiveStream(start:0,wall:Date())
        XCTAssertTrue(stream.handshake(at:0))
        let contact = try XCTUnwrap(stream.parse("F 1 1 1 1 4 0.94 0.45 9"))
        XCTAssertTrue(stream.accepts(contact,now:1))
        XCTAssertTrue(watch.healthy(at:1,committing:false,available:{ true },trusted:{ true }))
        let ok = watch.healthy(at:1.01,committing:true,available:{ false },trusted:{
            XCTFail("No permission query needed when the event tap has stopped")
            return true
        })
        XCTAssertFalse(ok)
        if !ok { stream.invalidate(at:1.01,touching:true) }
        let release = try XCTUnwrap(stream.parse("F 2 1.02 0 0 0 0 0 0"))
        XCTAssertFalse(stream.accepts(release,now:1.02))
        let next = try XCTUnwrap(stream.parse("F 3 1.03 1 2 4 0.94 0.45 9"))
        XCTAssertTrue(stream.accepts(next,now:1.03))
    }
}
