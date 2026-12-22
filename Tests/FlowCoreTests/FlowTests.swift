import XCTest
@testable import FlowCore

final class FlowTests: XCTestCase {
    var c = Config()
    var r = Recognizer()
    func send(_ t:Double,_ x:Double,_ y:Double,_ count:Int = 1, held:Bool = true, fresh:Bool = true, id:Int = 1, click:Bool = false) -> Detection? {
        r.receive(Frame(t,x,y,count:count,id:id),config:c,held:held,recent:fresh,button:click)
    }
    func testRules() {
        XCTAssertNil(c.error)
        XCTAssertEqual(c.resolve(.right,app:"unknown").action,.volume)
        XCTAssertEqual(c.resolve(.right,app:"com.apple.Safari").action,.tools)
        XCTAssertEqual(c.resolve(.left,app:"com.apple.Safari").action,.brightness)
        XCTAssertEqual(c.resolve(.right,app:"com.apple.Safari",pinned:"*").action,.volume)
        XCTAssertEqual(c.resolve(.right,app:"com.apple.Safari",paused:true).tools,[])
        c.profiles[1].excluded = true
        XCTAssertEqual(c.resolve(.shortcut,app:"com.apple.Safari",pinned:"*").action,.off)
        c.profiles[1].excluded = false
        c.profiles[1].bindings[.right] = .off
        XCTAssertEqual(c.resolve(.right,app:"com.apple.Safari").action,.off)
    }
    func testInvalidConfiguration() {
        var bad = c
        bad.profiles = []
        XCTAssertNotNil(bad.error)
        bad = c; bad.profiles.append(c.profiles[1])
        XCTAssertNotNil(bad.error)
        bad = c; bad.profiles[0].bindings[.corner] = .volume
        XCTAssertNotNil(bad.error)
        bad = c; bad.start = 0.95
        XCTAssertNotNil(bad.error)
        bad = c; bad.profiles[0].tools.append(bad.profiles[0].tools[0])
        XCTAssertNotNil(bad.error)
        for link in ["file:///tmp/file","https://user:pass@example.com","http://example.com","javascript:alert(1)","x",""] {
            XCTAssertFalse(Tool("Link",link).valid)
        }
        XCTAssertTrue(Tool("Link","https://example.com/path").valid)
    }
    func testStorage() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let disk = Storage(folder.appendingPathComponent("test.json"))
        var draft = c; draft.profiles[0].bindings[.right] = .tools
        XCTAssertEqual(c.profiles[0].bindings[.right],.volume)
        try disk.save(draft,previous:c)
        XCTAssertEqual(try Storage.load(disk.file),draft)
        XCTAssertEqual(try Storage.load(disk.backup),c)
        draft.width = 5
        XCTAssertThrowsError(try disk.save(draft,previous:c))
        try Data("broken".utf8).write(to:disk.file)
        XCTAssertThrowsError(try Storage.load(disk.file))
        XCTAssertEqual(try Storage.load(disk.backup),c)
    }
    func testModifierTiming() {
        var gate = Activation()
        gate.sample(clear:false,selected:true,time:1)
        XCTAssertFalse(gate.recent(1.2))
        gate.sample(clear:true,selected:false,time:2)
        gate.sample(clear:false,selected:true,time:2.1)
        XCTAssertTrue(gate.recent(2.4))
        gate.sample(clear:false,selected:true,time:2.5)
        XCTAssertFalse(gate.recent(2.61))
        gate.sample(clear:false,selected:false,time:2.62)
        gate.sample(clear:false,selected:true,time:2.64)
        XCTAssertFalse(gate.recent(2.66))
    }
    func testVerticalAndFreshLatch() {
        XCTAssertNil(send(0,0.94,0.4))
        let first = send(0.02,0.95,0.48,fresh:false)
        XCTAssertEqual(first?.trigger,.right)
        XCTAssertEqual(first?.fresh,true)
        XCTAssertEqual(first?.first,true)
        XCTAssertEqual(send(0.03,0.95,0.6)?.first,false)
        XCTAssertNil(send(0.04,0,0,0))
        XCTAssertNil(send(1,0.05,0.6,fresh:false))
        let down = send(1.05,0.05,0.5,fresh:false)
        XCTAssertEqual(down?.trigger,.left)
        XCTAssertEqual(down?.fresh,false)
        XCTAssertLessThan(down!.delta,0)
    }
    func testEntryAndCancellation() {
        for reason in 0...6 {
            r = Recognizer()
            XCTAssertNil(send(0,reason == 0 ? 0.5:0.94,0.4,held:reason != 1))
            XCTAssertNil(send(0.01,0.94,0.4,reason == 2 ? 2:1,held:reason != 3,id:reason == 4 ? 2:1,click:reason == 5))
            XCTAssertNil(send(reason == 6 ? 0.3:0.04,0.94,0.55))
            _ = send(0.35,0,0,0)
            _ = send(1,0.94,0.4)
            XCTAssertNotNil(send(1.05,0.94,0.5))
        }
    }
    func testSidewaysAndZones() {
        _ = send(0,0.94,0.4)
        XCTAssertNil(send(0.01,0.80,0.45))
        XCTAssertNil(send(0.02,0.94,0.6))
        _ = send(0.03,0,0,0)
        c.end = 0.25
        _ = send(1,0.94,0.4)
        XCTAssertNil(send(1.02,0.94,0.2))
        _ = send(1.03,0,0,0)
        _ = send(2,0.94,0.15)
        XCTAssertEqual(send(2.02,0.94,0.24)?.trigger,.right)
    }
    func testTapAndSwipeOwnership() {
        for (x,y,t) in [(0.95,0.95,Trigger.corner),(0.5,0.04,.media)] {
            _ = send(0,x,y)
            XCTAssertNil(send(0.05,0,0,0))
            _ = send(0.18,x,y)
            XCTAssertEqual(send(0.21,0,0,0)?.trigger,t)
            r = Recognizer()
        }
        _ = send(0,0.95,0.95)
        XCTAssertNil(send(0.05,0.95,0.7))
        _ = send(0.06,0,0,0)
        _ = send(1,0.5,0.04)
        XCTAssertEqual(send(1.05,0.6,0.05)?.trigger,.bottom)
    }
    func testFrames() {
        XCTAssertNil(Frame(line:"F 1 nan 1 0 3 0.2 0.3 0"))
        XCTAssertNil(Frame(line:"F 1 0 1"))
        XCTAssertEqual(Frame(line:"F 1 0.1 1 9 3 0.2 0.3 0")?.count,1)
        XCTAssertEqual(Frame(line:"F 2 0.2 1 9 5 0.2 0.3 0")?.count,0)
        XCTAssertEqual(Frame(line:"F 3 0.3 2 0 0 0 0 0")?.count,2)
    }
    func testLevels() {
        XCTAssertEqual(Preview.level(from:0.4,delta:1,config:c),1)
        XCTAssertEqual(Preview.level(from:0.4,delta:-1,config:c),0)
        XCTAssertEqual(Preview.level(from:0.5,delta:0.01,config:c),0.5)
        c.precise = true
        XCTAssertEqual(Preview.level(from:0.5,delta:0.01,config:c),0.515625)
    }
}
