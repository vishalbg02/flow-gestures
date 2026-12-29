import SwiftUI

// This mode returns counts and exits before registering a touch callback. The
// helper adds the third one only if it recognized an external trackpad.
enum HardwareInventory: Equatable {
    case missing, failed, found(Int,Int,external:Int = 0)
    init(_ raw:String) {
        let fields = raw.split(whereSeparator:\.isWhitespace)
        guard (2...3).contains(fields.count), fields[0].hasPrefix("devices="), fields[1].hasPrefix("builtIn="),
              let devices = Int(fields[0].dropFirst(8)), let builtIn = Int(fields[1].dropFirst(8)),
              devices >= 0, (0...devices).contains(builtIn) else { self = .failed; return }
        guard fields.count == 3 else { self = .found(devices,builtIn); return }
        guard fields[2].hasPrefix("external="), let external = Int(fields[2].dropFirst(9)),
              external > 0, external <= devices-builtIn else { self = .failed; return }
        self = .found(devices,builtIn,external:external)
    }
    var usable:Bool {
        guard case .found(_,let builtIn,let external) = self else { return false }
        return builtIn <= 1 && (1...8).contains(builtIn+external)
    }
    var summary:String {
        switch self {
        case .missing: "The helper is missing. Open the installed FLOW app."
        case .failed: "Couldn’t read the device list. You can still use Controls."
        case .found(_,0,0): "No trackpad found. Use Quick Tools or Controls."
        case .found where !usable: "Too many trackpads reported. Gesture capture is unavailable."
        case .found(_,1,0): "Built-in trackpad detected"
        case .found(_,0,1): "External trackpad detected"
        case .found(_,0,_): "External trackpads detected"
        case .found: "Built-in and external trackpads detected"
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
                ControlHeading(title:"Input devices",symbol:"hand.draw.fill",detail:"")
                Spacer()
                Button("Refresh") { scan += 1 }.buttonStyle(.quiet).disabled(busy || m.live || m.runtime.running)
            }
            if busy { ProgressView("Checking connected devices…").controlSize(.small) }
            else if let inventory {
                Label(inventory.summary,systemImage:inventory.usable ? "checkmark.circle.fill":"exclamationmark.triangle.fill").font(.system(size:13,weight:.semibold))
                if case .found(let total,let internalCount,let external) = inventory {
                    LabeledContent("Built-in",value:String(internalCount))
                    LabeledContent("External trackpads",value:String(external))
                    LabeledContent("Other multitouch devices",value:String(total-internalCount-external))
                }
            }
            Text(m.live || m.runtime.running ? "Finish capture before checking devices." :
                 "Use the built-in trackpad or a Magic Trackpad, one at a time. This check reads device counts without collecting touches.")
                .font(.callout).foregroundStyle(Ink.soft).fixedSize(horizontal:false,vertical:true)
        }.task(id:scan) {
            guard !m.live, !m.runtime.running else { return }
            busy = true
            let result = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
            if !Task.isCancelled { inventory = result; busy = false }
        }
    }
}
