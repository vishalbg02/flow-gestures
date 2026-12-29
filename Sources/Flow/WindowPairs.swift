import SwiftUI
import ApplicationServices
import FlowCore

@MainActor final class SelectedWindow: PairWindow {
    private let application: NSRunningApplication
    private let element: AXUIElement
    let name: String
    var pid: Int32 { application.processIdentifier }

    init(_ app: NSRunningApplication) throws {
        let title = app.localizedName ?? "That app"
        guard SystemAccess.trusted(), !app.isTerminated, !app.isHidden,
              app.activationPolicy == .regular, app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { throw PairFailure("Make \(title) visible and check FLOW’s permission in System Settings.") }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        var main: CFTypeRef?
        guard AXUIElementSetMessagingTimeout(owner,0.3) == .success,
              AXUIElementCopyAttributeValue(owner,kAXMainWindowAttribute as CFString,&main) == .success,
              let main, CFGetTypeID(main) == AXUIElementGetTypeID() else {
            throw PairFailure("Open a standard, visible main window in \(title).")
        }
        application = app
        name = title
        element = main as! AXUIElement
        guard AXUIElementSetMessagingTimeout(element,0.3) == .success else {
            throw PairFailure("Cannot contact \(title).")
        }
    }

    private func value(_ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,attribute as CFString,&result) == .success else { return nil }
        return result
    }

    private func settable(_ attribute: String) -> Bool {
        var answer = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element,attribute as CFString,&answer) == .success && answer.boolValue
    }

    func isSame(as other: any PairWindow) -> Bool {
        (other as? SelectedWindow).map { CFEqual(element,$0.element) } ?? false
    }

    func checkedFrame() throws -> CGRect {
        var actual: pid_t = 0
        guard SystemAccess.trusted(), !application.isTerminated, !application.isHidden,
              AXUIElementGetPid(element,&actual) == .success, actual == pid,
              value(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
              value(kAXMinimizedAttribute) as? Bool == false,
              value("AXFullScreen") as? Bool == false,
              value(kAXModalAttribute) as? Bool != true else {
            throw PairFailure("Check FLOW’s permission in System Settings and make \(name)’s original window visible outside full screen.")
        }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard settable(kAXPositionAttribute), settable(kAXSizeAttribute),
              let p = value(kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = value(kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue,.cgPoint,&origin),
              AXValueGetValue(s as! AXValue,.cgSize,&size),
              origin.x.isFinite, origin.y.isFinite, size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0 else {
            throw PairFailure("\(name) needs a movable, resizable window.")
        }
        return CGRect(origin:origin,size:size)
    }

    func setSize(_ size: CGSize) throws {
        var size = size
        try write(kAXSizeAttribute,AXValueCreate(.cgSize,&size))
    }
    func setPosition(_ point: CGPoint) throws {
        var point = point
        try write(kAXPositionAttribute,AXValueCreate(.cgPoint,&point))
    }
    private func write(_ key: String, _ value: AXValue?) throws {
        guard SystemAccess.trusted(), let value, !application.isTerminated, !application.isHidden,
              AXUIElementSetAttributeValue(element,key as CFString,value) == .success else {
            throw PairFailure("\(name) did not accept the change.")
        }
    }
}

@MainActor final class WindowPairs: ObservableObject {
    struct Choice: Identifiable {
        let id: UUID
        let app: NSRunningApplication
        var title: String { app.localizedName ?? "App \(app.processIdentifier)" }
    }
    @Published var enabled = false
    @Published var left: UUID?
    @Published var right: UUID?
    @Published private(set) var apps: [Choice] = []
    @Published private(set) var trusted = false
    @Published private(set) var status = ""
    @Published private(set) var canRestore = false
    @Published private(set) var review: WindowPairLayout.Review?
    private let layout = WindowPairLayout(snapshot:WindowPairs.displays)

    static func displays() -> [PairDisplay] {
        let list = NSScreen.screens
        guard let primary = list.first else { return [] }
        let result: [PairDisplay] = list.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return PairDisplay(id:id.uint32Value,
                frame:PairDisplay.accessibilityRect(screen.frame,primaryHeight:primary.frame.height),
                work:PairDisplay.accessibilityRect(screen.visibleFrame,primaryHeight:primary.frame.height))
        }
        return result.count == list.count ? result : []
    }

    func refresh() {
        guard enabled else { return }
        trusted = SystemAccess.trusted()
        let choices = NSWorkspace.shared.runningApplications.compactMap { app -> Choice? in
            guard app.activationPolicy == .regular, !app.isTerminated, !app.isHidden,
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
            return apps.first { !$0.app.isTerminated && $0.app.isEqual(app) } ?? Choice(id:UUID(),app:app)
        }
        apps = choices.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if !apps.contains(where:{ $0.id == left }) { left = nil }
        if !apps.contains(where:{ $0.id == right }) { right = nil }
    }

    func arrange() {
        refresh()
        guard enabled, trusted, !canRestore, let left = apps.first(where:{ $0.id == left }),
              let right = apps.first(where:{ $0.id == right }), left.id != right.id else {
            status = "Check FLOW’s permission in System Settings and select two visible apps."
            return
        }
        do {
            try layout.arrange(SelectedWindow(left.app),SelectedWindow(right.app))
            status = layout.canRestore ? "\(left.title) and \(right.title) arranged. Restore before quitting FLOW." : "Both windows already fit."
        } catch { status = error.localizedDescription }
        canRestore = layout.canRestore
        review = layout.review
    }

    func restore(approved: WindowPairLayout.Review? = nil) {
        guard enabled && canRestore else { return }
        do {
            try layout.restore(approved:approved)
            status = "Previous positions restored."
        } catch { status = error.localizedDescription }
        canRestore = layout.canRestore
        review = layout.review
    }

    func forget() {
        layout.forget()
        review = nil
        canRestore = false
        status = "Saved positions cleared. Windows left in place."
    }
}

struct WindowPairsView: View {
    @EnvironmentObject private var m: Workspace
    var body: some View {
        WindowPairCard(pair:m.windowPairs,blocked:m.paused || m.runtime.running || m.draft != nil)
    }
}

private struct WindowPairCard: View {
    @ObservedObject var pair: WindowPairs
    let blocked: Bool
    @Environment(\.scenePhase) private var phase
    @State private var confirming = false
    @State private var replacing: WindowPairLayout.Review?

    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            PaperSwitch(title:"Window Pairs",value:$pair.enabled).font(.system(size:14,weight:.semibold)).disabled(pair.canRestore)
                .help(pair.canRestore ? "Restore or forget the saved positions first." : "Windows stay put until you click Arrange.")
            Text("Arrange two apps’ main windows side by side on the same display. FLOW keeps their original positions only until you quit.")
                .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            if pair.enabled {
                if !pair.trusted {
                    Text("Allow FLOW in " + AccessPane.current.path + ", then refresh. No prompt is sent.")
                        .fixedSize(horizontal:false,vertical:true)
                }
                if blocked { Text("Resume FLOW and finish any practice or editing first.").foregroundStyle(.soft) }
                if !pair.canRestore {
                    HStack(spacing:4) {
                        select("Left",selection:$pair.left,excluding:pair.right)
                        select("Right",selection:$pair.right,excluding:pair.left)
                    }.disabled(!pair.trusted || blocked)
                }
                HStack {
                    if pair.canRestore {
                        Button("Restore") { pair.restore() }.buttonStyle(PrimaryButton()).disabled(!pair.trusted || blocked)
                            .help("Return both windows to their saved sizes and positions.")
                        Button("Forget positions…") { confirming = true }.buttonStyle(.quiet)
                            .help("Leave both windows where they are and discard the saved layout.")
                            .confirmationDialog("Forget saved positions without moving either window?",isPresented:$confirming) {
                                Button("Forget positions",role:.destructive) { pair.forget() }
                            }
                    } else {
                        Button("Arrange") { pair.arrange() }.buttonStyle(PrimaryButton())
                            .help("Save the current layout and place the selected windows side by side.")
                            .disabled(blocked || !pair.trusted || pair.left == nil || pair.right == nil || pair.left == pair.right)
                    }
                    Button("Refresh") { pair.refresh() }.buttonStyle(.quiet)
                        .help("Check FLOW’s permission and update the list of visible apps.")
                }
                if !pair.status.isEmpty { Text(pair.status).fixedSize(horizontal:false,vertical:true) }
                if let review = pair.review {
                    Button("Restore changed windows…") { replacing = review }.buttonStyle(.quiet)
                        .help("Review before replacing any window positions you changed since arranging.")
                        .disabled(!pair.trusted || blocked)
                        .confirmationDialog("Replace the current positions of \(review.apps) with their original positions?",
                            isPresented:Binding(get:{ replacing != nil },set:{ if !$0 { replacing = nil } }),
                            presenting:replacing) { choice in
                                Button("Restore changed windows",role:.destructive) {
                                    guard !blocked, pair.trusted else { return }
                                    pair.restore(approved:choice)
                                }
                                Button("Cancel",role:.cancel) {}
                            }
                }
            }
        }
        .onAppear { pair.refresh() }
        .onChange(of:pair.enabled) { _,_ in pair.refresh() }
        .onChange(of:phase) { _,phase in if phase == .active { pair.refresh() } }
    }

    private func select(_ side: String, selection: Binding<UUID?>, excluding: UUID?) -> some View {
        // Two halves of one screen, each holding the app that goes there.
        VStack(spacing:8) {
            Text(side).font(Ink.title(13)).accessibilityHidden(true)
            Picker(side,selection:selection) {
                Text("Select app").tag(UUID?.none)
                ForEach(pair.apps.filter { $0.id != excluding }) { app in
                    Text(app.title).tag(Optional(app.id))
                }
            }.labelsHidden().paperMenu().padding(.horizontal,14)
                .help("Choose an open app for the " + side.lowercased() + " half of the display.")
        }.frame(maxWidth:.infinity,minHeight:96).background(FlowSurface(radius:8))
    }
}
