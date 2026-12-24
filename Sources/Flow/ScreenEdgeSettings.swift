import SwiftUI
import FlowCore

@MainActor final class ScreenEdgeController: ObservableObject {
    @Published private(set) var enabled = false
    enum Chord:String, CaseIterable {
        case controlOption = "⌃ Control + ⌥ Option"
        case controlShift = "⌃ Control + ⇧ Shift"
        var flags:NSEvent.ModifierFlags {
            switch self {
            case .controlOption: [.control,.option]
            case .controlShift: [.control,.shift]
            }
        }
    }
    struct Screen:Identifiable, Equatable {
        let id:UInt32
        let name:String
        let display:ScreenEdgeDwell.Display
    }
    @Published var settings = ScreenEdgeDwell.Settings() { didSet { if enabled && oldValue != settings { stop() } } }
    @Published var chord = Chord.controlOption { didSet { if enabled && oldValue != chord { stop() } } }
    @Published private(set) var screens:[Screen] = []
    @Published private(set) var notice = ""
    private var observer:NSObjectProtocol?
    private var worker: Task<Void,Never>?
    private var detector = ScreenEdgeDwell()
    private var previousApp: pid_t?

    private static func snapshot() -> [Screen] {
        let screens = NSScreen.screens
        let result = screens.enumerated().compactMap { index,screen -> Screen? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let id = number.uint32Value
            return Screen(id:id,name:"\(index+1) · \(screen.localizedName)",
                          display:.init(frame:screen.frame,visible:screen.visibleFrame,id:id))
        }
        guard result.count == screens.count, Set(result.map(\.id)).count == result.count else { return [] }
        return result
    }
    func refresh() { updateScreens(Self.snapshot()) }
    func updateScreens(_ current:[Screen], changed:Bool = false) {
        guard changed || current != screens else { return }
        if enabled { stop() }
        if changed || !screens.isEmpty {
            notice = "Displays changed. Check the selection before enabling the screen edge again."
        }
        screens = current
    }
    var selectionAvailable:Bool {
        guard let id = settings.displayID else { return !screens.isEmpty }
        return screens.contains { $0.id == id }
    }

    var availableSides:Set<ScreenEdgeDwell.Side> {
        ScreenEdgeDwell.availableSides(in:screens.map(\.display),settings:settings)
    }

    func restoreDefaults() {
        guard !enabled else { return }
        settings = ScreenEdgeDwell.Settings()
        chord = .controlOption
        notice = ""
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer); self.observer = nil }
        worker?.cancel()
        worker = nil
        detector = ScreenEdgeDwell()
        previousApp = nil
        enabled = false
    }

    func start(_ m: Workspace) {
        guard !enabled, m.canUseTools, m.picker == nil else { return }
        let existing = screens
        refresh()
        guard selectionAvailable, !availableSides.isEmpty, existing.isEmpty || screens == existing else { return }
        notice = ""
        enabled = true
        observer = NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,
                                                          object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateScreens(Self.snapshot(),changed:true) }
        }
        worker = Task { @MainActor [weak self, weak m] in
            while !Task.isCancelled {
                do { try await Task.sleep(for:.milliseconds(50)) } catch { return }
                guard let self, let m, self.enabled else { return }
                self.poll(m)
            }
        }
    }

    private func poll(_ m: Workspace) {
        guard !m.paused, !m.runtime.running else { stop(); return }
        let flags = NSEvent.modifierFlags.intersection([.command,.option,.control,.shift,.function])
        guard flags == chord.flags, m.acceptsBackgroundGestures,
              NSApp.modalWindow == nil, RunLoop.current.currentMode != .eventTracking,
              let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier != "com.apple.loginwindow" else {
            detector.cancel()
            return
        }
        if previousApp != app.processIdentifier { detector.cancel() }
        previousApp = app.processIdentifier
        refresh()
        guard enabled, selectionAvailable else { return }
        let displays = screens.map(\.display)
        let point = NSEvent.mouseLocation
        let scroll = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.scrollWheel)
        let ready = detector.step(at:ProcessInfo.processInfo.systemUptime,point:point,displays:displays,
                                  modifier:true,dragging:NSEvent.pressedMouseButtons != 0,
                                  scrolling:scroll < 0.4,blocked:false,settings:settings)
        guard ready, let main = displays.first,
              clearOfMenusAndDock(CGPoint(x:point.x,y:main.frame.maxY - point.y)) else { return }
        m.openTools()
    }

    // Only check window levels and bounds once a dwell qualifies. Never capture
    // pixels or request Accessibility, Input Monitoring or Screen Recording.
    private func clearOfMenusAndDock(_ point: CGPoint) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
                                                        kCGNullWindowID) as? [[String:Any]] else { return false }
        for window in windows {
            guard let layer = window[kCGWindowLayer as String] as? Int32 else { return false }
            if layer == CGWindowLevelForKey(.popUpMenuWindow) { return false }
            if layer == CGWindowLevelForKey(.dockWindow) {
                guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation:bounds as CFDictionary) else { return false }
                if rect.insetBy(dx:-3,dy:-3).contains(point) { return false }
            }
        }
        return true
    }
}

struct ScreenEdgeSettings: View {
    @EnvironmentObject private var m: Workspace
    var body: some View { Card { ScreenEdgeRow(controller:m.screenEdge) } }
}

struct ScreenEdgeRow: View {
    typealias Dwell = ScreenEdgeDwell
    @EnvironmentObject private var m: Workspace
    @ObservedObject var controller: ScreenEdgeController
    var refreshOnAppear = true
    @State private var expanded = false

    private var instructions:String {
        let seconds = Double(controller.settings.delay.rawValue) / 1000
        let side:String
        switch controller.settings.side {
        case .either: side = "either side"
        case .left: side = "the left edge"
        case .right: side = "the right edge"
        }
        return "Hold \(controller.chord.rawValue), move the pointer to \(side) of the screen and pause for \(seconds.formatted()) seconds."
    }
    var body: some View {
        let sides = controller.availableSides
        VStack(alignment:.leading,spacing:12) {
            PreferenceSwitch(title:"Open from a screen edge",detail:instructions,value:Binding(
                get:{controller.enabled},set:{ on in
                    if on { controller.start(m) } else { controller.stop() }
                }),disabled:!controller.enabled && (!m.canUseTools || m.picker != nil || sides.isEmpty))
            if !controller.selectionAvailable {
                Label("Choose a connected display or refresh the list.",systemImage:"exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if sides.isEmpty {
                Label("Another display or the Dock covers this area. Choose a different edge.",systemImage:"exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if !controller.notice.isEmpty {
                Text(controller.notice).foregroundStyle(.orange)
            }
            if controller.settings.side == .either, sides.count == 1, let side = sides.first {
                Text("Only the \(side.rawValue.lowercased()) edge is available in this area.").foregroundStyle(.secondary)
            }
            Divider()
            if controller.enabled {
                Text("Turns off when FLOW quits. Switch it off to change the edge or timing.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("Applies until you quit FLOW.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(expanded ? "Hide options" : "Customize…") { expanded.toggle() }
                        .accessibilityLabel(expanded ? "Hide screen edge options":"Customize screen edge")
                        .help(expanded ? "Keep these settings and close the options." : "Choose where and how the pointer opens Quick Tools.")
                }
            }
            if expanded && !controller.enabled {
                HStack {
                    Picker("Display",selection:$controller.settings.displayID) {
                        Text("All displays").tag(nil as UInt32?)
                        if let id = controller.settings.displayID, !controller.selectionAvailable {
                            Text("Disconnected display").tag(Optional(id))
                        }
                        ForEach(controller.screens) { screen in
                            Text(screen.name).tag(Optional(screen.id))
                        }
                    }
                    .help("Choose which screens can open Quick Tools from the edge.")
                    Button("Refresh") { controller.refresh() }
                        .help("Check for displays you connected or removed.")
                }
                HStack(spacing:16) {
                    ScreenEdgePreview(displays:controller.screens.map(\.display),settings:controller.settings)
                        .frame(width:166)
                    VStack(alignment:.leading,spacing:10) {
                        Picker("Edge",selection:$controller.settings.side) {
                            ForEach(Dwell.Side.allCases,id:\.self) { side in Text(side.rawValue).tag(side) }
                        }.pickerStyle(.segmented)
                            .help("Choose the left edge, the right edge or both. Shared edges between displays may be unavailable.")
                        Picker("Area",selection:area) {
                            ForEach(Dwell.Segment.allCases,id:\.self) { segment in Text(segment.rawValue).tag(Optional(segment)) }
                            Text("Custom").tag(nil as Dwell.Segment?)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                            .help("Choose the part of the edge that responds. Custom lets you set its exact height.")
                        Picker("Hold",selection:$controller.chord) {
                            ForEach(ScreenEdgeController.Chord.allCases,id:\.self) { key in Text(key.rawValue).tag(key) }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                            .help("Hold these keys together while the pointer rests at the screen edge.")
                    }
                }
                if let custom = controller.settings.custom {
                    Text("Choose the area from the top of the screen. The first and last 10% stay clear for hot corners.")
                        .foregroundStyle(.secondary)
                    ScreenEdgeMeasurement(title:"Start",range:10...(custom.end-10),step:1,unit:"%",value:bound(start:true))
                        .help("Set how far down the screen the active area begins.")
                    ScreenEdgeMeasurement(title:"End",range:(custom.start+10)...90,step:1,unit:"%",value:bound(start:false))
                        .help("Set how far down the screen the active area ends.")
                }
                Divider()
                ScreenEdgeMeasurement(title:"Wait",range:Dwell.Delay.range,step:50,unit:"ms",value:Binding(
                    get:{ controller.settings.delay.rawValue },set:{ if let delay = Dwell.Delay(rawValue:$0) { controller.settings.delay = delay } }))
                    .help("How long to rest the pointer at the edge. Increase this if Quick Tools opens by accident.")
                ScreenEdgeMeasurement(title:"Cooldown",range:0...3000,step:50,unit:"ms",value:$controller.settings.cooldownMS)
                    .help("How long FLOW waits before it can open Quick Tools again. 1,000 ms is one second.")
                HStack(spacing:12) {
                    Text("Wait sets how long to pause at the edge. Cooldown delays the next opening.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore defaults") { controller.restoreDefaults() }
                        .help("Reset only the screen edge options, including the display, keys and timing.")
                        .disabled(controller.settings == Dwell.Settings() && controller.chord == .controlOption)
                }
            }
        }.fixedSize(horizontal:false,vertical:true)
            .onAppear {
                if refreshOnAppear { controller.refresh() }
                if controller.settings.custom != nil { expanded = true }
            }
    }

    private var area:Binding<Dwell.Segment?> {
        Binding(get:{ controller.settings.custom == nil ? controller.settings.segment:nil },set:{ selection in
            if let selection {
                controller.settings.segment = selection
                controller.settings.custom = nil
            } else {
                controller.settings.custom = Dwell.Zone(start:20,end:80)
            }
        })
    }
    private func bound(start:Bool) -> Binding<Int> {
        Binding(get:{
            guard let zone = controller.settings.custom else { return start ? 20:80 }
            return start ? zone.start:zone.end
        },set:{ n in
            guard let zone = controller.settings.custom,
                  let replacement = Dwell.Zone(start:start ? n:zone.start,end:start ? zone.end:n) else { return }
            controller.settings.custom = replacement
        })
    }
}
