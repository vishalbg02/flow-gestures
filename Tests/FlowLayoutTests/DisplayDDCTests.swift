import XCTest
@testable import Flow

/// Memory-only monitors. Nothing here opens a display connection.
final class DisplayDDCTests:XCTestCase {
    private final class Monitor:DDCBus {
        var current:UInt16, maximum:UInt16
        var writes = [UInt16]()
        var silent = false, refuses = false, needsPlainSum = false
        var onWrite:(() -> Void)?
        private var answer:[UInt8]?
        init(_ current:UInt16,of maximum:UInt16 = 100) { self.current = current; self.maximum = maximum }
        func write(_ bytes:[UInt8]) -> Bool {
            if bytes[1] == 0x01 {
                answer = !needsPlainSum || bytes == DDC.request(DDC.brightness,hostInSum:false) ? reply(current,maximum):nil
                return !silent
            }
            guard !refuses else { return false }
            current = UInt16(bytes[3]) << 8 | UInt16(bytes[4])
            writes.append(current)
            onWrite?()
            return true
        }
        func read(_ count:Int) -> [UInt8]? { silent ? nil:answer }
    }
    private static func reply(_ current:UInt16,_ maximum:UInt16,code:UInt8 = 0x10,result:UInt8 = 0) -> [UInt8] {
        let body:[UInt8] = [0x6E,0x88,0x02,result,code,0,UInt8(maximum >> 8),UInt8(maximum & 255),UInt8(current >> 8),UInt8(current & 255)]
        return body + [DDC.checksum(0x50,body)]
    }
    private static func edid(vendor:(UInt8,UInt8),product:(UInt8,UInt8),serial:[UInt8]) -> Data {
        var bytes = [UInt8](repeating:0,count:128)
        bytes.replaceSubrange(0..<8,with:[0,255,255,255,255,255,255,0])
        bytes[8] = vendor.0; bytes[9] = vendor.1; bytes[10] = product.0; bytes[11] = product.1
        bytes.replaceSubrange(12..<16,with:serial)
        bytes[127] = 0 &- bytes.reduce(0,&+)
        return Data(bytes)
    }
    /// Runs queued work by hand so every interleaving is deterministic.
    private final class Bench {
        var queue = [() -> Void]()
        var now = 0.0
        var connections = 0
        func levels(_ find:@escaping (UInt32) -> DDCBus?) -> DDCLevels {
            DDCLevels(work:{ self.queue.append($0) },pause:{ _ in },clock:{ self.now },connect:{ self.connections += 1; return find($0) })
        }
        func run() { while !queue.isEmpty { queue.removeFirst()() } }
    }

    func testPacketsMatchTheSpecification() {
        XCTAssertEqual(DDC.request(0x10),[0x82,0x01,0x10,0xAC])
        XCTAssertEqual(DDC.request(0x10,hostInSum:false),[0x82,0x01,0x10,0xFD])
        XCTAssertEqual(DDC.set(0x10,50),[0x84,0x03,0x10,0,50,0x3F ^ 0x84 ^ 0x03 ^ 0x10 ^ 50])
        XCTAssertEqual(DDC.set(0x10,0x1234)[3...4],[0x12,0x34])
    }

    func testOnlyCompleteSupportedRepliesAreAccepted() {
        let good = Self.reply(300,1000)
        XCTAssertEqual(DDC.reply(good,to:0x10),DDCRange(current:300,maximum:1000))
        for index in good.indices {
            var broken = good
            broken[index] ^= 0x04
            XCTAssertNil(DDC.reply(broken,to:0x10),"Byte \(index)")
        }
        XCTAssertNil(DDC.reply(Array(good.dropLast()),to:0x10))
        XCTAssertNil(DDC.reply([UInt8](repeating:0,count:11),to:0x10))
        XCTAssertNil(DDC.reply(Self.reply(5,100,result:1),to:0x10))
        XCTAssertNil(DDC.reply(Self.reply(5,100,code:0x12),to:0x10))
        XCTAssertNil(DDC.reply(Self.reply(0,0),to:0x10))
        XCTAssertNil(DDC.reply(Self.reply(101,100),to:0x10))
    }

    func testValuesStayInsideTheReportedRangeAndAboveFivePercent() throws {
        for (maximum,floor) in [(100,5),(255,13),(10,1),(3,1),(65535,3277)] as [(UInt16,UInt16)] {
            let range = try XCTUnwrap(DDCRange(current:0,maximum:maximum))
            XCTAssertEqual(range.raw(0),floor)
            XCTAssertEqual(range.raw(1),maximum)
            XCTAssertNil(range.raw(1.01))
            XCTAssertNil(range.raw(-0.01))
            XCTAssertNil(range.raw(.nan))
        }
        XCTAssertEqual(DDCRange(current:0,maximum:100)?.raw(0.614),61)
    }

    func testIdentityComesFromAValidEDID() {
        let data = Self.edid(vendor:(0x10,0xAC),product:(0x34,0x12),serial:[4,3,2,1])
        XCTAssertEqual(MonitorIdentity(edid:data),MonitorIdentity(vendor:0x10AC,product:0x1234,serial:0x01020304))
        var damaged = data
        damaged[12] ^= 1
        XCTAssertNil(MonitorIdentity(edid:damaged))
        XCTAssertNil(MonitorIdentity(edid:data.prefix(64)))
        XCTAssertNil(MonitorIdentity(edid:Data(count:128)))
    }

    func testAmbiguousMonitorsAreNeverMatched() {
        func monitor(_ product:UInt32,_ serial:UInt32,vendor:UInt32 = 7) -> MonitorIdentity { .init(vendor:vendor,product:product,serial:serial) }
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,5),3:monitor(1,6)],services:[monitor(1,6),monitor(1,5)]),[2:1,3:0])
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,0),3:monitor(4,0)],services:[monitor(4,9),monitor(1,0)]),[2:1,3:0])
        // Identical models without distinct serials, or one unreadable twin.
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,0),3:monitor(1,0)],services:[monitor(1,0),monitor(1,0)]),[:])
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,5),3:monitor(1,5)],services:[monitor(1,5),nil]),[:])
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,5)],services:[monitor(1,5),monitor(1,0)]),[:])
        // The only connection is not the right one just because it is alone.
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,5)],services:[monitor(2,5)]),[:])
        XCTAssertEqual(MonitorIdentity.match([2:monitor(1,5)],services:[nil]),[:])
        XCTAssertEqual(MonitorIdentity.match([2:monitor(0,0,vendor:0)],services:[monitor(0,0,vendor:0)]),[:])
    }

    func testLoadsInTheBackgroundAndKeepsOnlyTheNewestValue() {
        let bench = Bench(), monitor = Monitor(40)
        let levels = bench.levels { _ in monitor }
        XCTAssertEqual(levels.state(2),.loading)
        XCTAssertFalse(levels.set(0.8,2),"Wrote before the range was known")
        XCTAssertNil(levels.level(2))
        bench.run()
        XCTAssertEqual(levels.state(2),.ready)
        XCTAssertEqual(levels.level(2),0.4)
        // Values that arrive during the first write replace each other.
        monitor.onWrite = {
            monitor.onWrite = nil
            for value in [0.5,0.6,0.7,0.803] { XCTAssertTrue(levels.set(value,2)) }
        }
        XCTAssertTrue(levels.set(0.45,2))
        XCTAssertEqual(levels.level(2),0.45,"The pending level is visible at once")
        XCTAssertEqual(bench.queue.count,1)
        bench.run()
        XCTAssertEqual(monitor.writes,[45,80])
        XCTAssertEqual(levels.level(2),0.803,"Rounding alone must not move the level")
        XCTAssertEqual(bench.connections,1)
    }

    func testFailedOrIgnoredWritesAreReported() async throws {
        for refuses in [true,false] {
            let bench = Bench(), monitor = Monitor(40)
            let levels = bench.levels { _ in monitor }
            _ = levels.state(2)
            bench.run()
            let failed = expectation(description:"failure")
            levels.changed = { id,failure in if id == 2 && failure { failed.fulfill() } }
            // One monitor rejects the message, the other accepts it and does nothing.
            if refuses { monitor.refuses = true } else { monitor.onWrite = { monitor.current = 40 } }
            XCTAssertTrue(levels.set(0.9,2))
            bench.run()
            await fulfillment(of:[failed],timeout:2)
            XCTAssertEqual(levels.level(2),refuses ? nil:0.4)
            XCTAssertEqual(levels.set(0.9,2),!refuses)
        }
    }

    func testUnsupportedMonitorsWaitBeforeAnotherAttempt() {
        let bench = Bench(), monitor = Monitor(40)
        monitor.silent = true
        let levels = bench.levels { $0 == 2 ? monitor:nil }
        for id in [UInt32(2),3] { XCTAssertEqual(levels.state(id),.loading) }
        bench.run()
        for id in [UInt32(2),3] {
            XCTAssertEqual(levels.state(id),.unsupported)
            XCTAssertFalse(levels.set(0.5,id))
        }
        XCTAssertTrue(bench.queue.isEmpty)
        XCTAssertEqual(monitor.writes,[])
        monitor.silent = false
        bench.now = 31
        XCTAssertEqual(levels.state(2),.unsupported)
        bench.run()
        XCTAssertEqual(levels.state(2),.ready)
    }

    func testMonitorsThatExpectTheShorterChecksumStillAnswer() {
        let bench = Bench(), monitor = Monitor(70)
        monitor.needsPlainSum = true
        let levels = bench.levels { _ in monitor }
        _ = levels.state(2)
        bench.run()
        XCTAssertEqual(levels.level(2),0.7)
    }

    func testMonitorButtonsAreNoticedAndRearrangingDropsQueuedWrites() {
        let bench = Bench(), monitor = Monitor(40)
        let levels = bench.levels { _ in monitor }
        _ = levels.state(2)
        bench.run()
        monitor.current = 90
        bench.now = 11
        _ = levels.state(2)
        bench.run()
        XCTAssertEqual(levels.level(2),0.9)
        XCTAssertTrue(levels.set(0.2,2))
        levels.reset()
        bench.run()
        XCTAssertEqual(monitor.writes,[])
        XCTAssertNil(levels.level(2))
        XCTAssertEqual(levels.state(2),.loading)
    }

    func testPointerDisplayComesFirstAndALoadingMonitorNeverFallsBack() {
        func target(_ pointer:UInt32?,_ access:DisplayLight.Access,builtIn:UInt32? = 1) -> UInt32? {
            DisplayLight.target(pointer:pointer,builtIn:builtIn) { $0 == 1 ? .system:access }
        }
        XCTAssertEqual(target(1,.monitor),1)
        XCTAssertEqual(target(2,.monitor),2)
        XCTAssertEqual(target(2,.system),2)
        XCTAssertEqual(target(2,.none),1)
        XCTAssertNil(target(2,.loading))
        XCTAssertNil(target(2,.none,builtIn:nil))
        XCTAssertEqual(target(2,.monitor,builtIn:nil),2)
        XCTAssertEqual(target(nil,.none),1)
    }

    func testUnconfirmedMonitorNeverClaimsAReadbackAndStillRejectsOutsideChanges() {
        var level = 0.5
        let driver = BrightnessDriver(read:{ ScreenLevel(display:2,value:level) },write:{ value,_ in level = value; return true },
                                      reread:{ ScreenLevel(display:$0,value:level) },answersLater:{ $0 == 2 })
        let result = driver.apply(0.8,from:.init(display:2,value:0.5))
        XCTAssertEqual(result.level,ScreenLevel(display:2,value:0.8))
        XCTAssertEqual(result.note,"Brightness 80%")
        level = 0.3
        XCTAssertFalse(driver.apply(0.9,from:.init(display:2,value:0.8),drift:BrightnessDriver.ambientDrift).verified)
        XCTAssertEqual(level,0.3)
    }

    func testHardwareAccessIsOffDuringTests() {
        XCTAssertFalse(MonitorBus.available)
        XCTAssertNil(MonitorBus.connect(1))
    }
}

final class MonitorPermissionTests: XCTestCase {
    func testMonitorsStayOffUntilChosen() throws {
        let name = "flow.monitor.\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { d.removePersistentDomain(forName:name) }
        XCTAssertFalse(d.bool(forKey:DisplayLight.monitorKey))
        // Even with permission, a test run can never reach a real monitor.
        d.set(true,forKey:DisplayLight.monitorKey)
        XCTAssertFalse(DisplayLight.allowsMonitors(d))
    }
}
