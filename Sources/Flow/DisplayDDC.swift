import CoreGraphics
import Foundation
import IOKit

/// Brightness of external monitors over DDC/CI. The packets, identity checks
/// and queue here never touch hardware. Only MonitorBus at the end does.
enum DDC {
    static let brightness:UInt8 = 0x10
    static let chip:UInt32 = 0x37
    static let host:UInt32 = 0x51
    static let replySize = 11

    static func checksum(_ seed:UInt8,_ bytes:some Sequence<UInt8>) -> UInt8 { bytes.reduce(seed,^) }

    /// The bus call sends the host address itself, so it only enters the sum.
    /// Some monitors reached through Apple silicon expect a read request
    /// without it. Asking either way changes nothing on the monitor.
    static func request(_ code:UInt8,hostInSum:Bool = true) -> [UInt8] {
        let body:[UInt8] = [0x82,0x01,code]
        return body + [checksum(hostInSum ? 0x6E ^ UInt8(host):0x6E,body)]
    }
    static func set(_ code:UInt8,_ value:UInt16) -> [UInt8] {
        let body:[UInt8] = [0x84,0x03,code,UInt8(value >> 8),UInt8(value & 0xFF)]
        return body + [checksum(0x6E ^ UInt8(host),body)]
    }
    /// Anything but a complete, supported and consistent answer is no answer.
    static func reply(_ bytes:[UInt8],to code:UInt8) -> DDCRange? {
        guard bytes.count == replySize, bytes[0] == 0x6E, bytes[1] == 0x88, bytes[2] == 0x02,
              bytes[3] == 0, bytes[4] == code, checksum(0x50,bytes.dropLast()) == bytes[10] else { return nil }
        return DDCRange(current:UInt16(bytes[8]) << 8 | UInt16(bytes[9]),
                        maximum:UInt16(bytes[6]) << 8 | UInt16(bytes[7]))
    }
}

struct DDCRange:Equatable {
    static let minimum = 0.05
    let current:UInt16
    let maximum:UInt16
    init?(current:UInt16,maximum:UInt16) {
        guard maximum > 0, current <= maximum else { return nil }
        self.current = current; self.maximum = maximum
    }
    var level:Double { Double(current)/Double(maximum) }
    /// Round, but never below 5%. A coarse scale must not reach a black screen.
    func raw(_ level:Double) -> UInt16? {
        guard level.isFinite, (0...1).contains(level) else { return nil }
        let top = Double(maximum)
        return UInt16(min(top,max((Self.minimum*top).rounded(.up),(level*top).rounded())))
    }
}

/// The three numbers macOS and the monitor's own EDID both report.
struct MonitorIdentity:Equatable {
    let vendor:UInt32
    let product:UInt32
    let serial:UInt32
    init(vendor:UInt32,product:UInt32,serial:UInt32) {
        self.vendor = vendor; self.product = product; self.serial = serial
    }
    init?(edid:Data) {
        let bytes = [UInt8](edid.prefix(128))
        guard bytes.count == 128, bytes[0..<8].elementsEqual([0,255,255,255,255,255,255,0]),
              bytes.reduce(0,&+) == 0 else { return nil }
        vendor = UInt32(bytes[8]) << 8 | UInt32(bytes[9])
        product = UInt32(bytes[11]) << 8 | UInt32(bytes[10])
        serial = (12...15).reversed().reduce(0) { $0 << 8 | UInt32(bytes[$1]) }
    }
    /// A missing serial can't tell two monitors of one model apart.
    func mayBe(_ other:Self) -> Bool {
        vendor != 0 && vendor == other.vendor && product == other.product &&
            (serial == other.serial || serial == 0 || other.serial == 0)
    }
    /// Pair a display only if each side has exactly one possible partner. Two
    /// identical monitors stay unmatched instead of risking the wrong one.
    static func match(_ displays:[CGDirectDisplayID:Self],services:[Self?]) -> [CGDirectDisplayID:Int] {
        var found = [CGDirectDisplayID:Int]()
        for (id,display) in displays {
            let options = services.indices.filter { services[$0].map(display.mayBe) == true }
            guard options.count == 1, let index = options.first, let service = services[index],
                  displays.values.filter({ $0.mayBe(service) }).count == 1 else { continue }
            found[id] = index
        }
        return found
    }
}

/// One monitor that is already matched. Each call blocks for milliseconds.
protocol DDCBus {
    func write(_ bytes:[UInt8]) -> Bool
    func read(_ count:Int) -> [UInt8]?
}

/// Answer from memory at once and talk to monitors on one background queue.
/// While a write is running only the newest value waits, so a slide never
/// builds up a queue. Callbacks arrive on the main queue.
final class DDCLevels {
    enum State:Equatable { case loading, ready, unsupported }
    private struct Entry {
        var state = State.loading
        var bus:DDCBus?
        var range:DDCRange?
        var level = 0.0
        var sent:UInt16?
        var waiting:UInt16?
        var busy = true
        var checked = 0.0
    }
    private let lock = NSLock()
    private var entries = [CGDirectDisplayID:Entry]()
    // Displays can be renumbered. Work for an earlier arrangement is dropped.
    private var generation = 0
    private let work:(@escaping () -> Void) -> Void
    private let pause:(Double) -> Void
    private let clock:() -> Double
    private let connect:(CGDirectDisplayID) -> DDCBus?
    /// The flag is true when a requested change did not reach the monitor.
    var changed:((CGDirectDisplayID,Bool) -> Void)?

    init(work:((@escaping () -> Void) -> Void)? = nil,pause:@escaping (Double) -> Void = { Thread.sleep(forTimeInterval:$0) },
         clock:@escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
         connect:@escaping (CGDirectDisplayID) -> DDCBus?) {
        let queue = DispatchQueue(label:"flow.monitor-brightness",qos:.userInitiated)
        self.work = work ?? { queue.async(execute:$0) }
        self.pause = pause; self.clock = clock; self.connect = connect
    }

    func reset() { lock.withLock { generation += 1; entries = [:] } }

    /// The state now. Unknown monitors start loading, failed ones may be
    /// tried again after 30 seconds, and a stale level is checked again.
    func state(_ id:CGDirectDisplayID) -> State {
        let (state,start,run):(State,Bool,Int) = lock.withLock {
            guard var entry = entries[id] else { entries[id] = Entry(); return (.loading,true,generation) }
            let age = clock()-entry.checked
            let start = !entry.busy && age > (entry.state == .ready ? 10:30)
            if start { entry.busy = true; entries[id] = entry }
            return (entry.state,start,generation)
        }
        if start { work { [weak self] in self?.load(id,run) } }
        return state
    }
    /// The last level the monitor reported, or the one it was asked to show.
    func level(_ id:CGDirectDisplayID) -> Double? {
        lock.withLock { entries[id].flatMap { $0.state == .ready ? $0.level:nil } }
    }
    /// Accepted for sending. The monitor has not confirmed anything yet.
    func set(_ level:Double,_ id:CGDirectDisplayID) -> Bool {
        let result:(Bool,Int?) = lock.withLock {
            guard var entry = entries[id], entry.state == .ready, let raw = entry.range?.raw(level) else { return (false,nil) }
            entry.level = level
            entry.waiting = raw
            let start = !entry.busy
            entry.busy = true
            entries[id] = entry
            return (true,start ? generation:nil)
        }
        if let run = result.1 { work { [weak self] in self?.send(id,run) } }
        return result.0
    }

    private func update<T>(_ id:CGDirectDisplayID,_ run:Int,_ body:(inout Entry) -> T) -> T? {
        lock.withLock {
            guard run == generation, var entry = entries[id] else { return nil }
            defer { entries[id] = entry }
            return body(&entry)
        }
    }
    private func report(_ id:CGDirectDisplayID,failed:Bool) {
        DispatchQueue.main.async { [weak self] in self?.changed?(id,failed) }
    }
    private func ask(_ bus:DDCBus) -> DDCRange? {
        for attempt in 0..<4 {
            pause(attempt == 0 ? 0.01:0.04)
            guard bus.write(DDC.request(DDC.brightness,hostInSum:attempt.isMultiple(of:2))) else { continue }
            pause(0.05)
            if let bytes = bus.read(DDC.replySize), let range = DDC.reply(bytes,to:DDC.brightness) { return range }
        }
        return nil
    }

    private func load(_ id:CGDirectDisplayID,_ run:Int) {
        guard let known = update(id,run,{ $0.bus }) else { return }
        let bus = known ?? connect(id)
        finish(id,run,bus:bus,range:bus.flatMap(ask))
    }
    /// Store what the monitor says. A newer request always wins over it.
    private func finish(_ id:CGDirectDisplayID,_ run:Int,bus:DDCBus?,range:DDCRange?) {
        let outcome:(notify:Bool,failed:Bool,more:Bool)? = update(id,run) { entry in
            let before = entry
            entry.checked = clock()
            guard let range else {
                entry = Entry(state:.unsupported,busy:false,checked:entry.checked)
                return (before.state != .unsupported,before.sent != nil || before.waiting != nil,false)
            }
            entry.bus = bus; entry.range = range; entry.state = .ready
            if entry.waiting != nil { return (false,false,true) }
            entry.busy = false
            let wanted = entry.sent
            entry.sent = nil
            // Keep the exact level if this is simply its rounded form.
            if before.state == .ready, range.raw(entry.level) == range.current { return (false,false,false) }
            entry.level = range.level
            // Ignore a coarse monitor's rounding. Refreshing the slider then
            // would interrupt a drag.
            return (before.state != .ready || abs(before.level-range.level) > (wanted == nil ? 0.005:0.05),
                    wanted != nil && abs(before.level-range.level) > 0.05,false)
        }
        guard let outcome else { return }
        if outcome.notify { report(id,failed:outcome.failed) }
        if outcome.more { send(id,run) }
    }
    private func send(_ id:CGDirectDisplayID,_ run:Int) {
        var bus:DDCBus?
        while true {
            let next:(DDCBus?,UInt16)?? = update(id,run) { entry in
                defer { entry.waiting = nil }
                guard let raw = entry.waiting else { return nil }
                entry.sent = raw
                return (entry.bus,raw)
            }
            guard let next else { return }
            guard let (target,raw) = next else { break }
            bus = target
            pause(0.01)
            var accepted = target?.write(DDC.set(DDC.brightness,raw)) == true
            if !accepted { pause(0.04); accepted = target?.write(DDC.set(DDC.brightness,raw)) == true }
            guard accepted else { finish(id,run,bus:nil,range:nil); return }
            // Monitors need this long before the next message.
            pause(0.05)
        }
        finish(id,run,bus:bus,range:bus.flatMap(ask))
    }
}

/// DDC over the display's own video connection on Apple silicon. Optional
/// system symbols. Without them external monitors are just not adjustable.
final class MonitorBus:DDCBus {
    private typealias Create = @convention(c) (CFAllocator?,io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias Transfer = @convention(c) (CFTypeRef,UInt32,UInt32,UnsafeMutableRawPointer,UInt32) -> IOReturn
    private typealias CopyEDID = @convention(c) (CFTypeRef,UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
    private static func symbol<T>(_ name:String,as:T.Type) -> T? {
        dlopen("/System/Library/Frameworks/IOKit.framework/IOKit",RTLD_NOW).flatMap { dlsym($0,name) }.map { unsafeBitCast($0,to:T.self) }
    }
    private static let create = symbol("IOAVServiceCreateWithService",as:Create.self)
    private static let readI2C = symbol("IOAVServiceReadI2C",as:Transfer.self)
    private static let writeI2C = symbol("IOAVServiceWriteI2C",as:Transfer.self)
    private static let copyEDID = symbol("IOAVServiceCopyEDID",as:CopyEDID.self)
    // Tests must never send a message to a real monitor.
    static let available = NSClassFromString("XCTestCase") == nil &&
        create != nil && readI2C != nil && writeI2C != nil && copyEDID != nil

    private let service:CFTypeRef
    private init(_ service:CFTypeRef) { self.service = service }
    func write(_ bytes:[UInt8]) -> Bool {
        var bytes = bytes
        return Self.writeI2C?(service,DDC.chip,DDC.host,&bytes,UInt32(bytes.count)) == KERN_SUCCESS
    }
    func read(_ count:Int) -> [UInt8]? {
        var bytes = [UInt8](repeating:0,count:count)
        return Self.readI2C?(service,DDC.chip,0,&bytes,UInt32(count)) == KERN_SUCCESS ? bytes:nil
    }

    /// Compare each connection's own EDID with every online display. Registry
    /// order or a sole remaining candidate is not proof of a match.
    static func connect(_ display:CGDirectDisplayID) -> DDCBus? {
        guard available else { return nil }
        var list = [CGDirectDisplayID](repeating:0,count:32), count:UInt32 = 0
        guard CGGetOnlineDisplayList(32,&list,&count) == .success else { return nil }
        let displays = list.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }.map {
            ($0,MonitorIdentity(vendor:CGDisplayVendorNumber($0),product:CGDisplayModelNumber($0),serial:CGDisplaySerialNumber($0)))
        }
        let services = external()
        let pairs = MonitorIdentity.match(Dictionary(displays,uniquingKeysWith:{ first,_ in first }),services:services.map(identity))
        return pairs[display].flatMap { index in services[index].map(MonitorBus.init) }
    }
    private static func identity(_ service:CFTypeRef?) -> MonitorIdentity? {
        var data:Unmanaged<CFData>?
        guard let service, copyEDID?(service,&data) == KERN_SUCCESS, let data else { return nil }
        return MonitorIdentity(edid:data.takeRetainedValue() as Data)
    }
    /// Nil marks a connection that must not be used.
    private static func external() -> [CFTypeRef?] {
        var iterator:io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("DCPAVServiceProxy"),&iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var found = [CFTypeRef?]()
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard IORegistryEntryCreateCFProperty(entry,"Location" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String == "External" else { continue }
            found.append(converted(entry) ? nil:create?(kCFAllocatorDefault,entry)?.takeRetainedValue())
        }
        return found
    }
    /// The HDMI port on some M1 Macs sits behind a converter chip that needs
    /// another address. FLOW leaves that port alone.
    private static func converted(_ entry:io_service_t) -> Bool {
        var parent:io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(entry,kIOServicePlane,&parent) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(parent) }
        let provider = IORegistryEntryCreateCFProperty(parent,"IOProviderClass" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String
        return provider?.contains("MCDP29") == true
    }
}
