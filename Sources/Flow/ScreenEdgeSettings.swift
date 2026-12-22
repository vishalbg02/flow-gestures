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

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer); self.observer = nil }
        worker?.cancel()
        worker = nil
        detector = ScreenEdgeDwell()
        previousApp = nil
        enabled = false
    }

    func start(_ m: Workspace) {
        guard !enabled, !m.paused, !m.runtime.running else { return }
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
            detector = ScreenEdgeDwell()
            return
        }
        if previousApp != app.processIdentifier { detector = ScreenEdgeDwell() }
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

private struct ScreenEdgeRow: View {
    @EnvironmentObject private var m: Workspace
    @ObservedObject var controller: ScreenEdgeController
    var body: some View {
        let sides = controller.availableSides
        VStack(alignment:.leading,spacing:12) {
            Toggle(isOn:Binding(get:{controller.enabled},set:{ on in
                if on { controller.start(m) } else { controller.stop() }
            })) {
                Label("Screen edge • Quick Tools",systemImage:"rectangle.lefthalf.inset.filled")
            }
            .toggleStyle(.switch)
            .disabled(!controller.enabled && (m.paused || m.runtime.running || sides.isEmpty))
            Group {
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
                    Button("Refresh") { controller.refresh() }
                }
                Picker("Edge",selection:$controller.settings.side) {
                    ForEach(ScreenEdgeDwell.Side.allCases,id:\.self) { side in Text(side.rawValue).tag(side) }
                }.pickerStyle(.segmented)
                Picker("Area",selection:$controller.settings.segment) {
                    ForEach(ScreenEdgeDwell.Segment.allCases,id:\.self) { segment in Text(segment.rawValue).tag(segment) }
                }.pickerStyle(.segmented)
                Picker("Wait",selection:$controller.settings.delay) {
                    ForEach(ScreenEdgeDwell.Delay.allCases,id:\.self) { delay in Text("\(delay.rawValue) ms").tag(delay) }
                }.pickerStyle(.segmented)
                Picker("Hold",selection:$controller.chord) {
                    ForEach(ScreenEdgeController.Chord.allCases,id:\.self) { key in Text(key.rawValue).tag(key) }
                }
            }.disabled(controller.enabled)
            if !controller.selectionAvailable {
                Label("Choose a connected display or refresh the list.",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
            } else if sides.isEmpty {
                Label("This area is covered by another display or the Dock. Try a different edge, area or display.",
                      systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
            } else if !controller.notice.isEmpty {
                Text(controller.notice).foregroundStyle(.orange)
            }
            if controller.settings.side == .either, sides.count == 1, let side = sides.first {
                Text("Only the \(side.rawValue.lowercased()) edge is available in this area.").foregroundStyle(.secondary)
            }
            if !sides.isEmpty {
                Text("Hold \(controller.chord.rawValue) inside the screen, then move to the selected outer edge. Stay still for \(controller.settings.delay.rawValue) ms. Choose a tool to open it.")
            }
            Text("This session only. Shared borders, corners, the Dock and drags stay excluded. Turn off to edit.").foregroundStyle(.secondary)
        }.font(.callout).fixedSize(horizontal:false,vertical:true)
            .onAppear { controller.refresh() }
    }
}
