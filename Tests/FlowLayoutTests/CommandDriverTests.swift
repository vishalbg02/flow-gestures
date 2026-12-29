import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

@MainActor private final class SnapWindow: PairWindow {
    let pid: Int32
    let name = "Test"
    var frame: CGRect
    init(_ pid: Int32, _ frame: CGRect) { self.pid = pid; self.frame = frame }
    func checkedFrame() throws -> CGRect { frame }
    func setSize(_ size: CGSize) throws { frame.size = size }
    func setPosition(_ point: CGPoint) throws { frame.origin = point }
}
@MainActor private final class KeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}
@MainActor private final class Calls {
    var keys = [KeyStroke](), moves = [WindowMove](), shortcuts = [String]()
}

final class CommandDriverTests: XCTestCase {
    private let k = KeyStroke(40,[.command])

    @MainActor private func model(_ calls: Calls, trusted: Bool = true, controls: Bool = false,
                                  defaults: UserDefaults? = nil) throws -> (Workspace,LiveTarget) {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:file,preferences:defaults)
        m.config.hud = false
        m.openDestination = { _ in XCTFail("Unexpected launch"); return false }
        m.commands = CommandDriver(
            trusted:{ trusted },press:{ calls.keys.append($0); return true },microphone:{ "Microphone muted" },
            app:{ $0 ? "Notes" : nil },desktop:{ _ in nil },window:{ calls.moves.append($0); return $0.title },
            shortcut:{ name,_ in calls.shortcuts.append(name); return true },shortcutNames:{ ["Focus","Start timer"] })
        let target = try XCTUnwrap(LiveTarget(foreground:"example.app",ownID:controls ? "example.app" : "own",dashboard:controls,shown:"*"))
        m.input.testTarget = { target }
        m.live = true
        return (m,target)
    }

    @MainActor func testCommandsReportResultsAndNeedAccess() async throws {
        let calls = Calls()
        let (m,target) = try model(calls)
        func run(_ effect: LiveEffect) -> String { m.perform(effect,from:target,trigger:.right,baseline:nil); return m.lastAction }
        XCTAssertTrue(run(.keys(k)).hasSuffix("Press " + k.caption))
        XCTAssertTrue(run(.window(.left)).hasSuffix(WindowMove.left.title))
        XCTAssertTrue(run(.app(true)).hasSuffix("Notes"))
        XCTAssertTrue(run(.app(false)).hasSuffix("No other app on this desktop"))
        XCTAssertTrue(run(.desktop(true)).hasSuffix("Desktop to the right"))
        XCTAssertTrue(run(.microphone).hasSuffix("Microphone muted"))
        for dial in [Action.keylight,.micLevel,.warmth] {
            let note = run(.dial(dial,0.2))
            XCTAssertTrue(note.hasSuffix("unavailable") || note.hasSuffix("No adjustable keyboard") || note.hasSuffix("No adjustable microphone") || note.hasSuffix("Not available on this Mac"),note)
        }
        XCTAssertEqual(calls.keys,[k]); XCTAssertEqual(calls.moves,[.left])

        let blocked = Calls()
        let (denied,other) = try model(blocked,trusted:false)
        for effect in [LiveEffect.keys(k),.window(.fill)] {
            denied.perform(effect,from:other,trigger:.right,baseline:nil)
            XCTAssertTrue(denied.lastAction.hasSuffix(CommandDriver.accessNote))
        }
        let (own,inside) = try model(blocked,controls:true)
        for effect in [LiveEffect.keys(k),.window(.fill)] {
            own.perform(effect,from:inside,trigger:.right,baseline:nil)
            XCTAssertTrue(own.lastAction.hasSuffix("Use this gesture in another app"))
        }
        XCTAssertTrue(blocked.keys.isEmpty && blocked.moves.isEmpty)
    }

    @MainActor func testMacActionsRunOnceAndReportProblems() async throws {
        for controls in [false,true] {
            let (m,target) = try model(Calls(),trusted:false,controls:controls)
            var ran = [Action]()
            for action in [Action.overview,.windows,.reveal,.screenshot,.lock] {
                m.commands.system = { ran.append($0); return nil }
                m.perform(.system(action),from:target,trigger:.topLeft,baseline:nil)
                XCTAssertEqual(ran.last,action)
                XCTAssertTrue(m.lastAction.hasSuffix(action.rawValue))
            }
            XCTAssertEqual(ran.count,5)
            m.commands.system = { _ in CommandDriver.accessNote }
            m.perform(.system(.lock),from:target,trigger:.topLeft,baseline:nil)
            XCTAssertTrue(m.lastAction.hasSuffix(CommandDriver.accessNote))
        }
    }

    @MainActor func testKeyActionsFollowTheLayoutAndSpareFlowsWindow() async throws {
        XCTAssertEqual(SystemCommands.keyCode("W",name:{ $0 == 13 ? "W":nil }),13)
        // AZERTY swaps W and Z.
        XCTAssertEqual(SystemCommands.keyCode("Z",name:{ $0 == 6 ? "W":$0 == 13 ? "Z":nil }),13)
        XCTAssertEqual(SystemCommands.keyCode("C",name:{ _ in nil }),8)
        for controls in [false,true] {
            let (m,target) = try model(Calls(),controls:controls)
            var ran = [Action]()
            m.commands.system = { ran.append($0); return nil }
            for action in [Action.copy,.closeTab,.fullScreen] { m.perform(.system(action),from:target,trigger:.center,baseline:nil) }
            XCTAssertEqual(ran.count,controls ? 0:3)
        }
        XCTAssertNil(StayAwake.shared.toggle())
        XCTAssertTrue(StayAwake.shared.on)
        XCTAssertNil(StayAwake.shared.toggle())
        XCTAssertFalse(StayAwake.shared.on)
    }

    @MainActor func testShortcutRunsOnlyAfterApprovalAndApprovalStaysLocal() async throws {
        let suite = "test.flow." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let calls = Calls()
        let (m,target) = try model(calls,defaults:defaults)
        m.perform(.shortcut("Focus"),from:target,trigger:.corner,baseline:nil)
        XCTAssertTrue(calls.shortcuts.isEmpty)
        let review = try XCTUnwrap(m.toolReview)
        XCTAssertTrue(review.direct)
        XCTAssertEqual(review.detail,"Focus")
        m.confirmTool(review)
        m.confirmTool(review)
        XCTAssertEqual(calls.shortcuts,["Focus"])
        XCTAssertNil(m.picker)
        m.perform(.shortcut("Focus"),from:target,trigger:.corner,baseline:nil)
        XCTAssertEqual(calls.shortcuts,["Focus","Focus"])
        XCTAssertNil(m.toolReview)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(m.config),as:UTF8.self).contains("Focus"))
        let (again,_) = try model(calls,defaults:defaults)
        XCTAssertEqual(again.approvedShortcuts,["Focus"])
        again.revokeShortcut("Focus")
        XCTAssertEqual(defaults.stringArray(forKey:Workspace.approvedKey),[])
    }

    @MainActor func testMicrophoneSymbolNeverGuesses() async {
        XCTAssertEqual(Workspace.microphoneSymbol("Microphone muted"),"mic.slash.fill")
        XCTAssertEqual(Workspace.microphoneSymbol("Microphone didn’t change • On"),"mic.fill")
        for note in ["This microphone can’t be muted","Microphone unavailable","No microphone found"] {
            XCTAssertEqual(Workspace.microphoneSymbol(note),"exclamationmark.triangle")
        }
    }

    @MainActor func testDesktopKeysAndNeighbours() async throws {
        typealias Key = SystemCommands.DesktopKey
        let standard = try XCTUnwrap(Key(right:true,settings:nil))
        XCTAssertEqual(standard.code,124)
        XCTAssertEqual(standard.flags,CGEventFlags.maskControl.rawValue)
        func entry(_ on: Bool, _ code: Int) -> [String:Any] {
            ["79":["enabled":NSNumber(value:on),"value":["parameters":[65535,code,1048576].map { NSNumber(value:$0) }]] as [String:Any]]
        }
        let custom = try XCTUnwrap(Key(right:false,settings:entry(true,12)))
        XCTAssertEqual(custom.code,12); XCTAssertEqual(custom.flags,1048576)
        XCTAssertNil(Key(right:false,settings:entry(false,12)))
        XCTAssertNil(Key(right:false,settings:entry(true,65535)))
        XCTAssertEqual(SystemCommands.neighbour([5,5,7,9],forward:true),7)
        XCTAssertEqual(SystemCommands.neighbour([5,7,5,9],forward:false),9)
        XCTAssertNil(SystemCommands.neighbour([5,5],forward:true))
        XCTAssertNil(SystemCommands.neighbour([],forward:false))
    }

    @MainActor func testWindowSnapRestoresOnlyTheSameWindow() async {
        let work = CGRect(x:0,y:30,width:1441,height:870)
        let screen = PairDisplay(id:1,frame:CGRect(x:0,y:0,width:1441,height:900),work:work)
        let start = CGRect(x:100,y:100,width:400,height:300)
        let first = SnapWindow(4,start), second = SnapWindow(4,start)
        var front = first
        let snap = WindowSnap(front:{ front },displays:{ [screen] })
        XCTAssertEqual(snap.move(.left),WindowMove.left.title)
        let left = first.frame
        XCTAssertEqual(snap.move(.right),WindowMove.right.title)
        XCTAssertEqual(left.union(first.frame),work)
        XCTAssertEqual(left.maxX,first.frame.minX)
        XCTAssertEqual(snap.move(.fill),WindowMove.fill.title)
        XCTAssertEqual(first.frame,work)
        // Another window of the same app must not move the first one back.
        front = second
        XCTAssertEqual(snap.move(.restore),"No earlier position for this window")
        XCTAssertEqual(first.frame,work)
        front = first
        XCTAssertEqual(snap.move(.restore),WindowMove.restore.title)
        XCTAssertEqual(first.frame,start)
        XCTAssertNotEqual(snap.move(.restore),WindowMove.restore.title)
        first.frame.origin.x = 5000
        XCTAssertEqual(snap.move(.left),"Window isn’t on a display")
    }

    func testFadingKeyboardLightKeepsItsTarget() {
        var level = ScreenLevel(display:7,value:0.2), writes = [Double]()
        var accept = true
        let driver = BrightnessDriver(read:{ level },write:{ value,_ in writes.append(value); return accept },
                                      minimum:0,name:"Keyboard light",fades:true)
        let result = driver.apply(0.6,from:level)
        XCTAssertTrue(result.verified)
        XCTAssertEqual(result.level?.value,0.6)
        level = ScreenLevel(display:7,value:0.35) // Still fading to 0.6.
        XCTAssertTrue(driver.apply(0,from:ScreenLevel(display:7,value:0.6)).verified)
        XCTAssertEqual(writes,[0.6,0])
        accept = false
        XCTAssertFalse(driver.apply(0.9,from:level).verified)
        level = ScreenLevel(display:8,value:0.35)
        XCTAssertFalse(driver.apply(0.9,from:ScreenLevel(display:7,value:0.35)).verified)
        XCTAssertEqual(writes,[0.6,0,0.9])
    }

    @MainActor private func event(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ text: String, _ window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:0,windowNumber:window.windowNumber,
            context:nil,characters:text,charactersIgnoringModifiers:text,isARepeat:false,keyCode:code))
    }

    @MainActor func testRecordingIgnoresImpliedFnAndRefusesModifiers() async throws {
        let w = KeyWindow(contentRect:CGRect(x:0,y:0,width:50,height:50),styleMask:.borderless,backing:.buffered,defer:false)
        XCTAssertEqual(KeyStroke(try event(124,[.function,.numericPad,.control],"",w)),KeyStroke(124,[.control]))
        XCTAssertEqual(KeyStroke(try event(96,.function,"",w)),KeyStroke(96))
        XCTAssertEqual(KeyStroke(try event(40,[.function,.command],"k",w)),KeyStroke(40,[.fn,.command]))
        XCTAssertNil(KeyStroke(try event(57,.capsLock,"",w)))
    }

    /// Nothing in the recorder may take Command-S, Return or Escape first.
    @MainActor func testRecorderSheetReceivesKeysThatButtonsUsuallyTake() async throws {
        _ = NSApplication.shared
        for (code,flags,text) in [(1,.command,"s"),(36,[],"\r"),(53,[],"\u{1b}")] as [(UInt16,NSEvent.ModifierFlags,String)] {
            var recorded = [KeyStroke?]()
            let w = KeyWindow(contentRect:CGRect(x:0,y:0,width:320,height:200),styleMask:.titled,backing:.buffered,defer:false)
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView:KeyRecorder(name:"Slide up") { recorded.append($0) })
            w.contentView?.layoutSubtreeIfNeeded()
            for _ in 0..<50 where !(w.firstResponder is KeyCapture.Field) { try await Task.sleep(for:.milliseconds(20)) }
            XCTAssertTrue(w.firstResponder is KeyCapture.Field)
            let press = try event(code,flags,text,w)
            if !w.performKeyEquivalent(with:press) { w.firstResponder?.keyDown(with:press) }
            XCTAssertEqual(recorded,[code == 53 ? nil : KeyStroke(code,flags.contains(.command) ? [.command] : [])])
            w.contentView = nil
        }
    }

    func testClearingTheFirstKeyClearsBoth() {
        let both = ActionDetail(forward:k,backward:KeyStroke(38))
        XCTAssertNil(ActionDetailEditor.changing(both,forward:true,to:nil))
        XCTAssertEqual(ActionDetailEditor.changing(both,forward:false,to:nil),ActionDetail(forward:k))
        XCTAssertEqual(ActionDetailEditor.direction(.right,forward:true,flipped:true),"Slide down")
        XCTAssertEqual(ActionDetailEditor.direction(.top,forward:false,flipped:true),"Slide left")
    }

    @MainActor func testEditorsAndApprovalsRenderWithoutRunningAnything() async throws {
        _ = NSApplication.shared
        let trusted = SystemAccess.trusted
        SystemAccess.trusted = { false }
        defer { SystemAccess.trusted = trusted }
        let calls = Calls()
        let (m,_) = try model(calls)
        m.live = false
        m.approvedShortcuts = ["Focus"]
        m.config.update(.right,app:"*",action:.keys,detail:ActionDetail(forward:k,backward:KeyStroke(125,[.control,.option])))
        m.config.update(.left,app:"*",action:.shortcut,detail:ActionDetail(shortcut:"Focus"))
        m.edge = .right
        let views: [(String,CGSize,AnyView)] = [
            ("CommandEditor",CGSize(width:630,height:545),AnyView(Editor(value:m.config,selected:"*"))),
            ("CommandStudio",CGSize(width:900,height:760),AnyView(GestureStudio())),
            ("CommandApprovals",CGSize(width:700,height:180),AnyView(ApprovedShortcuts()))
        ]
        for (name,size,view) in views {
            let host = NSHostingView(rootView:view.environmentObject(m).environment(\.colorScheme,.light)
                .background(Color(nsColor:.windowBackgroundColor)))
            let w = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
            w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named:.aqua)
            w.contentView = host
            host.frame = CGRect(origin:.zero,size:size)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for:.milliseconds(150))
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            if let folder = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:URL(fileURLWithPath:folder).appendingPathComponent(name+".png"))
            }
            w.contentView = nil
        }
        XCTAssertTrue(calls.keys.isEmpty && calls.shortcuts.isEmpty && calls.moves.isEmpty)
    }
}
