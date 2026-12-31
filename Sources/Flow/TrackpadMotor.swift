import AppKit

/// One tap from the trackpad's own motor. The standard macOS feedback call is
/// faint and drops taps that follow each other quickly, so it is only the spare.
struct HapticPulse: Equatable {
    /// Measured on the built-in motor. Its taps differ in shape, and a gain of 2
    /// is the most it plays. Shape 4 is a short click, best for many in a row.
    /// Shape 6 is longer and heavier.
    enum Force: Int, Comparable {
        case soft, crisp, full
        var shape: Int32 { self == .full ? 6:4 }
        var gain: Float { self == .soft ? 1:2 }
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    let force: Force
    let spare: NSHapticFeedbackManager.FeedbackPattern
}

final class TrackpadMotor: @unchecked Sendable {
    static let shared = TrackpadMotor()
    private typealias List = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Number = @convention(c) (UnsafeRawPointer,UnsafeMutablePointer<UInt64>) -> Int32
    private typealias Check = @convention(c) (UnsafeRawPointer) -> Bool
    private typealias Create = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias Open = @convention(c) (CFTypeRef) -> Int32
    private typealias Actuate = @convention(c) (CFTypeRef,Int32,UInt32,Float,Float) -> Int32

    // The motor call can wait on the device, so it never runs on the main thread.
    private let queue = DispatchQueue(label:"local.flow.motor",qos:.userInteractive)
    private let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",RTLD_LAZY)
    private var motor: CFTypeRef?

    private func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        library.flatMap { dlsym($0,name) }.map { unsafeBitCast($0,to:type) }
    }

    func play(_ pulse: HapticPulse) {
        queue.async { [self] in
            // Sleep or a reconnected trackpad can end the first connection.
            if fire(pulse.force) { return }
            close()
            if fire(pulse.force) { return }
            DispatchQueue.main.async { NSHapticFeedbackManager.defaultPerformer.perform(pulse.spare,performanceTime:.now) }
        }
    }

    private func fire(_ force: HapticPulse.Force) -> Bool {
        if motor == nil { motor = connect() }
        guard let motor, let actuate = symbol("MTActuatorActuate",Actuate.self) else { return false }
        return actuate(motor,force.shape,0,0,force.gain) == 0
    }
    /// Gestures come from the built-in trackpad, so the taps do too.
    private func connect() -> CFTypeRef? {
        guard let list = symbol("MTDeviceCreateList",List.self), let number = symbol("MTDeviceGetDeviceID",Number.self),
              let builtIn = symbol("MTDeviceIsBuiltIn",Check.self), let create = symbol("MTActuatorCreateFromDeviceID",Create.self),
              let open = symbol("MTActuatorOpen",Open.self), let devices = list()?.takeRetainedValue() else { return nil }
        for index in 0..<CFArrayGetCount(devices) {
            guard let device = CFArrayGetValueAtIndex(devices,index), builtIn(device) else { continue }
            var id: UInt64 = 0
            guard number(device,&id) == 0, let found = create(id)?.takeRetainedValue(), open(found) == 0 else { continue }
            return found
        }
        return nil
    }
    private func close() {
        if let motor, let shut = symbol("MTActuatorClose",Open.self) { _ = shut(motor) }
        motor = nil
    }
}
