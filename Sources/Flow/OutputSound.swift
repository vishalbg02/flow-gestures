import AudioToolbox
import CoreAudio
import Combine
import Foundation

struct SoundSnapshot: Equatable {
    let device: AudioDeviceID
    let property: AudioObjectPropertySelector
    let value: Double
    let muted: Bool
    let canMute: Bool

    var valid: Bool { device != kAudioObjectUnknown && property != 0 && (0...1).contains(value) }
    var levelText: String { "\(Int((value * 100).rounded()))%" }
    var summary: String { muted ? "Muted • \(levelText)" : "Volume \(levelText)" }
    func sameRoute(_ other: Self) -> Bool {
        device == other.device && property == other.property
    }
}

enum SoundChange: Equatable {
    case level(Double)
    case mute(Bool)
}

enum SoundFailure: Error {
    case missing, fixed, unreadable, route, outside, rejected, unverified
    var message: String {
        switch self {
        case .missing: "No active audio output."
        case .fixed: "Fixed output. Adjust volume on the device."
        case .unreadable: "Cannot read output volume or mute."
        case .route: "Output changed. Try again."
        case .outside: "Volume changed outside FLOW. Another edge app may be running."
        case .rejected: "The output refused the change."
        case .unverified: "Change unverified. Check your sound settings."
        }
    }
}

protocol SoundDriver {
    func read() throws -> SoundSnapshot
    func write(_ change: SoundChange, on output: SoundSnapshot) throws
}

/// Only use a shared output control. Never set the left and right channels separately.
private struct SystemSoundDriver: SoundDriver {
    typealias Address = AudioObjectPropertyAddress
    private func address(_ selector: AudioObjectPropertySelector, global: Bool = false) -> Address {
        Address(mSelector:selector, mScope:global ? kAudioObjectPropertyScopeGlobal : kAudioDevicePropertyScopeOutput,
                mElement:kAudioObjectPropertyElementMain)
    }

    private func read<T>(_ device: AudioObjectID, _ location: Address, _ seed: T) -> T? {
        var key = location, value = seed, size = UInt32(MemoryLayout<T>.size)
        let result = withUnsafeMutableBytes(of:&value) { bytes in
            AudioObjectGetPropertyData(device,&key,0,nil,&size,bytes.baseAddress!)
        }
        return result == noErr && size == MemoryLayout<T>.size ? value : nil
    }

    private func writable(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> Bool {
        var key = address(selector)
        var result: DarwinBoolean = false
        return AudioObjectHasProperty(device,&key) &&
            AudioObjectIsPropertySettable(device,&key,&result) == noErr && result.boolValue
    }

    private func activeDevice() throws -> AudioDeviceID {
        let key = address(kAudioHardwarePropertyDefaultOutputDevice,global:true)
        guard let id = read(AudioObjectID(kAudioObjectSystemObject),key,UInt32(0)), id != kAudioObjectUnknown,
              read(id,address(kAudioDevicePropertyDeviceIsAlive,global:true),UInt32(0)) == 1 else {
            throw SoundFailure.missing
        }
        return id
    }

    func read() throws -> SoundSnapshot {
        let id = try activeDevice()
        let options = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar]
        guard let selector = options.first(where:{writable(id,$0)}) else { throw SoundFailure.fixed }
        guard let level = read(id,address(selector),Float(0)), (0...1).contains(level),
              let muted = read(id,address(kAudioDevicePropertyMute),UInt32(0)), muted <= 1 else {
            throw SoundFailure.unreadable
        }
        let canMute = writable(id,kAudioDevicePropertyMute)
        guard try activeDevice() == id else { throw SoundFailure.route }
        return SoundSnapshot(device:id,property:selector,value:Double(level),muted:muted == 1,canMute:canMute)
    }

    func write(_ change: SoundChange, on output: SoundSnapshot) throws {
        let id = output.device
        var key: Address
        var bits: UInt32
        switch change {
        case let .level(target):
            guard !output.muted, (0...1).contains(target) else { throw SoundFailure.rejected }
            key = address(output.property)
            bits = Float(target).bitPattern
        case let .mute(target):
            guard output.canMute, target != output.muted else { throw SoundFailure.rejected }
            key = address(kAudioDevicePropertyMute)
            bits = target ? 1 : 0
        }
        // Read both properties immediately before the write. The default route
        // can stay the same while volume, mute or a capability changes.
        guard try read() == output else { throw SoundFailure.route }
        guard AudioObjectSetPropertyData(id,&key,0,nil,UInt32(MemoryLayout<UInt32>.size),&bits) == noErr else {
            throw SoundFailure.rejected
        }
    }
}

@MainActor final class OutputSound: ObservableObject {
    private let driver: SoundDriver
    private var verification: Task<Void,Never>?
    @Published private(set) var current: SoundSnapshot?
    @Published private(set) var status = "Sound controls off"
    @Published private(set) var pending = false
    private var arming = false
    /// The user's choice. Losing or switching an output leaves it on, with no
    /// current level until the next readable output appears.
    @Published var enabled = false {
        didSet {
            guard oldValue != enabled else { return }
            verification?.cancel()
            verification = nil
            pending = false
            if enabled {
                current = nil
                arming = !resuming
                refresh()
                arming = false
            } else {
                current = nil
                status = "Sound controls off"
            }
        }
    }

    private var resuming = false
    /// Continue an earlier choice. A Bluetooth output may still be reconnecting
    /// after sleep, so an unavailable output must not cancel that choice.
    func resume() {
        resuming = true
        enabled = true
        resuming = false
    }

    convenience init() { self.init(driver:SystemSoundDriver()) }
    init(driver: SoundDriver) { self.driver = driver }

    @discardableResult
    private func fail(_ error: Error) -> String {
        enabled = false
        status = (error as? SoundFailure ?? .unverified).message
        return status
    }

    /// Drop the old output but keep listening. Every write still requires a
    /// snapshot of the same route, so an old gesture cannot reach a new output.
    private func lose(_ error: Error) {
        verification?.cancel()
        verification = nil
        if current != nil { current = nil }
        if pending { pending = false }
        let message = (error as? SoundFailure ?? .unverified).message
        if status != message { status = message }
    }

    func refresh() {
        guard enabled, !pending else { return }
        do {
            let next = try driver.read()
            guard next.valid else { throw SoundFailure.unreadable }
            if current != next { current = next; status = next.summary }
        } catch { if arming { fail(error) } else { lose(error) } }
    }

    func snapshot() -> SoundSnapshot? {
        guard enabled, !pending else { return nil }
        refresh()
        return current
    }

    @discardableResult
    func apply(_ level: Double, from snapshot: SoundSnapshot, onDeferredResult: ((OutputSound) -> Void)? = nil) -> String {
        apply(level,from:snapshot,verified:nil,onDeferredResult:onDeferredResult)
    }

    // Only a matching readback may become the expected source of another
    // write in this stroke. A refresh can also return an external change.
    func apply(_ level: Double, from snapshot: SoundSnapshot, verified: ((SoundSnapshot) -> Void)?,
               onDeferredResult: ((OutputSound) -> Void)?) -> String {
        guard level.isFinite else { return "Invalid volume" }
        return commit(.level(min(1,max(0,level))),from:snapshot,verified:verified,onDeferredResult:onDeferredResult)
    }

    @discardableResult
    func toggleMute(from snapshot: SoundSnapshot, onDeferredResult: ((OutputSound) -> Void)? = nil) -> String {
        commit(.mute(!snapshot.muted),from:snapshot,onDeferredResult:onDeferredResult)
    }

    private func commit(_ change: SoundChange, from original: SoundSnapshot, verified: ((SoundSnapshot) -> Void)? = nil,
                        onDeferredResult: ((OutputSound) -> Void)?) -> String {
        guard let fresh = snapshot() else { return status }
        // While a slide runs, an output may still be settling on its own nearest
        // step. A volume key moves farther than this and still ends the slide.
        let settling = verified != nil && fresh.sameRoute(original) && fresh.muted == original.muted &&
            fresh.canMute == original.canMute && abs(fresh.value-original.value) <= 0.0051
        guard fresh == original || settling else {
            status = (fresh.sameRoute(original) && fresh.muted == original.muted ? SoundFailure.outside : .route).message
            return status
        }
        switch change {
        case .level(let level):
            guard !fresh.muted else { status = "Muted • Unmute to adjust"; return status }
            guard abs(fresh.value-level) > 0.0001 else { status = fresh.summary; verified?(fresh); return status }
        case .mute:
            guard fresh.canMute else { status = "Mute unavailable on this output"; return status }
        }
        do {
            try driver.write(change,on:fresh)
        } catch SoundFailure.route {
            lose(SoundFailure.route)
            return status
        } catch { return fail(error) }
        pending = true
        status = "Checking output…"
        if !verify(change,from:fresh,verified:verified) {
            // Some drivers apply the property later. Poll for confirmation without
            // repeating the write or reverting a change made outside FLOW.
            verification = Task { @MainActor [weak self] in
                var last: Double?
                // Look again soon, so the next step of a slide is not held up.
                for (attempt,wait) in zip(1...,[8,8,16,24,40,60,80,84]) {
                    do { try await Task.sleep(for:.milliseconds(wait)) } catch { return }
                    guard let self, self.enabled, self.pending else { return }
                    let seen = last
                    last = (try? self.driver.read())?.value
                    // Two equal readings away from the old level mean the
                    // output has settled on its own nearest step.
                    let settled = attempt == 8 || (last != nil && last == seen && last != fresh.value)
                    if self.verify(change,from:fresh,settled:settled,verified:verified) {
                        onDeferredResult?(self)
                        return
                    }
                }
                guard let self else { return }
                self.fail(SoundFailure.unverified)
                onDeferredResult?(self)
            }
        }
        return status
    }

    /// The widest step macOS itself uses. A settled output within one step of
    /// the request rounded it. Anything farther away ignored the request.
    static let coarsestStep = 1.0/16
    /// The output that last rounded a request. Fine steps would only make it wait.
    private(set) var coarse: AudioDeviceID?

    private func verify(_ change: SoundChange, from original: SoundSnapshot, settled: Bool = false, verified: ((SoundSnapshot) -> Void)?) -> Bool {
        do {
            let actual = try driver.read()
            guard actual.sameRoute(original) else { throw SoundFailure.route }
            guard actual.valid else { throw SoundFailure.unreadable }
            guard actual.canMute == original.canMute else { throw SoundFailure.route }
            switch change {
            case .level(let level):
                guard actual.muted == original.muted else { throw SoundFailure.unverified }
                // Half a live step is only the output's rounding.
                guard abs(level-actual.value) < 0.002 ||
                      (actual.value != original.value && abs(level-actual.value) <= 0.0051) ||
                      (settled && abs(level-actual.value) <= Self.coarsestStep + 0.002) else { return false }
            case .mute(let expected):
                guard actual.value == original.value else { throw SoundFailure.unverified }
                guard actual.muted == expected else { return false }
            }
            if case .level(let level) = change {
                if abs(level-actual.value) >= 0.02 { coarse = actual.device }
                else if coarse == actual.device, (level*16).rounded() != level*16 { coarse = nil }
            }
            current = actual
            status = actual.summary
            pending = false
            verified?(actual)
        } catch SoundFailure.unverified {
            fail(SoundFailure.unverified)
        } catch { lose(error) }
        return true
    }
}
