import XCTest
@testable import Flow
@testable import FlowCore

/// Advance simulated uptime and wall time together. No actual helper or clock delay.
final class LongSessionTests:XCTestCase {
    func testEightHoursOfSimulatedHelperRotations() throws {
        var config = Config()
        config.update(.bottom,app:"*",tuning:.bottomCenter(from:config.tuning(for:.bottom,app:"*")))
        let app = "com.apple.finder"
        let wall = Date(timeIntervalSince1970:1_000_000)
        var carry = false
        var decisions = 0
        var discarded = 0
        // The built-in helper normally rotates after 615 seconds.
        for cycle in 0..<48 {
            let start = Double(cycle)*616
            var stream = LiveStream(start:start,wall:wall.addingTimeInterval(start),waitForLift:carry)
            var router = LiveRouter()
            var serial = 0
            func packet(_ at:Double,_ payload:String) throws -> Frame {
                serial += 1
                return try XCTUnwrap(stream.parse("F \(serial) \(at) \(payload)"))
            }
            func health(_ at:Double,_ code:Int32? = nil) -> LiveStream.Health {
                stream.health(now:at,wall:wall.addingTimeInterval(at),exitStatus:code)
            }
            XCTAssertTrue(stream.handshake(at:start+0.05))
            if cycle > 0 {
                // The contact that straddled shutdown cannot finish in the new helper.
                let held = try packet(start+0.51,"1 1 4 0.65 0.12 9")
                let lift = try packet(start+0.52,"0 0 0 0 0 0")
                XCTAssertFalse(stream.accepts(held,now:held.time))
                XCTAssertFalse(stream.accepts(lift,now:lift.time))
                discarded += 1
            }
            for second in 1..<615 {
                let time = start+Double(second)
                XCTAssertEqual(health(time),.reading)
                guard second % 10 == 0 else { continue }
                let forward = (second/10+cycle).isMultiple(of:2)
                let x = forward ? "0.74" : "0.26"
                let stroke = ["1 1 3 0.5 0.03 9","1 1 4 0.5 0.11 9",
                              "1 1 4 \(x) 0.11 9","0 0 0 0 0 0"]
                for (index,payload) in stroke.enumerated() {
                    let frame = try packet(time+Double(index)*0.03,payload)
                    XCTAssertTrue(stream.accepts(frame,now:frame.time+0.004))
                    let result = router.receive(frame,config:config,app:app,current:.clear)
                    if frame.count == 0 {
                        XCTAssertEqual(result,.media(forward ? .next:.previous))
                        if result != nil { decisions += 1 }
                    } else { XCTAssertNil(result) }
                }
            }
            let contact = try packet(start+614.98,"1 1 3 0.5 0.03 9")
            XCTAssertTrue(stream.accepts(contact,now:contact.time))
            XCTAssertNil(router.receive(contact,config:config,app:app,current:.clear))
            let end = start+615
            stream.invalidate(at:end,touching:true)
            if cycle.isMultiple(of:2) {
                stream.finish(at:end)
                XCTAssertEqual(health(end),.finishing)
            } else {
                XCTAssertEqual(health(end,0),.finishing)
                stream.finish(at:end+0.02)
            }
            XCTAssertNil(stream.parse("F \(serial+1) \(end+0.02) 0 0 0 0 0 0"))
            XCTAssertEqual(health(end+0.04,0),.rotate)
            carry = stream.waitForLift
            XCTAssertTrue(carry)
        }
        XCTAssertEqual(decisions,2928)
        XCTAssertEqual(discarded,47)
    }
}
