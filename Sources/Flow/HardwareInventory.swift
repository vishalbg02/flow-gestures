import SwiftUI

// This mode returns two counts and exits before registering a touch callback.
// A multi-touch device count does not identify the type of an external device.
enum HardwareInventory: Equatable {
    case missing, failed, found(Int,Int)
    init(_ raw:String) {
        let fields = raw.split(whereSeparator:\.isWhitespace)
        guard fields.count == 2, fields[0].hasPrefix("devices="), fields[1].hasPrefix("builtIn="),
              let devices = Int(fields[0].dropFirst(8)), let builtIn = Int(fields[1].dropFirst(8)),
              devices >= 0, (0...devices).contains(builtIn) else { self = .failed; return }
        self = .found(devices,builtIn)
    }
    var usable:Bool {
        if case .found(_,1) = self { return true }
        return false
    }
    var summary:String {
        switch self {
        case .missing: "The helper is missing. Open the installed FLOW app."
        case .failed: "Couldn’t read the device list. You can still use Controls."
        case .found(_,0): "No built-in trackpad found. Use Quick Tools or Controls."
        case .found(_,1): "Built-in trackpad detected"
        case .found: "Multiple built-in devices reported. Gesture capture is unavailable."
        }
    }
    static func check(_ helper:URL) async -> Self {
        guard FileManager.default.isExecutableFile(atPath:helper.path) else { return .missing }
        let probe = Process(), output = Pipe()
        probe.executableURL = helper
        probe.arguments = ["--inventory"]
        probe.standardInput = FileHandle.nullDevice
        probe.standardOutput = output
        probe.standardError = FileHandle.nullDevice
        do {
            try probe.run()
            defer { if probe.isRunning { probe.terminate() } }
            for _ in 0..<80 {
                if !probe.isRunning { break }
                try await Task.sleep(for:.milliseconds(25))
            }
            guard !probe.isRunning, probe.terminationStatus == 0,
                  let data = try output.fileHandleForReading.read(upToCount:128),
                  data.count < 128, let line = String(data:data,encoding:.utf8) else { return .failed }
            return Self(line)
        } catch { return .failed }
    }
}

struct DeviceStatus: View {
    @EnvironmentObject private var m:Workspace
    @State private var inventory:HardwareInventory?
    @State private var scan = 0
    @State private var busy = false
    var body:some View {
        Card {
            HStack {
                Label("Input devices",systemImage:"hand.draw").font(.headline)
                Spacer()
                Button("Refresh") { scan += 1 }.disabled(busy || m.live || m.runtime.running)
            }
            if busy { ProgressView("Checking connected devices…").controlSize(.small) }
            else if let inventory {
                Label(inventory.summary,systemImage:inventory.usable ? "checkmark.circle":"exclamationmark.triangle")
                if case .found(let total,let internalCount) = inventory {
                    LabeledContent("Built-in",value:String(internalCount))
                    LabeledContent("Other multitouch devices",value:String(total-internalCount))
                }
            }
            Text(m.live || m.runtime.running ? "Finish capture before checking devices." :
                 "Only the built-in trackpad can start a physical edge gesture. This check reads device counts without collecting touches.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.task(id:scan) {
            guard !m.live, !m.runtime.running else { return }
            busy = true
            let result = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
            if !Task.isCancelled { inventory = result; busy = false }
        }
    }
}
