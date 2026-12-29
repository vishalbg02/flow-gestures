import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class NativeLayoutTests: XCTestCase {
    @MainActor
    private func render(_ page: Page, dark: Bool, size: CGSize, suffix: String = "") throws {
        _ = NSApplication.shared
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:temp,appearance:dark,initialConfig:suffix.hasPrefix("Clean") ? .personal : .factory)
        #if DEBUG
        model.simulatedFront = "com.apple.finder"
        #endif
        model.page = page
        if suffix == "LiveGuide" { model.live = true } // View state only. Never start the input service.
        if suffix.hasPrefix("Full") {
            model.reduce = true
            model.config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        }
        if page == .controls { model.light = ScreenLevel(display:1,value:0.54) }
        model.guided = !suffix.hasPrefix("Free") && !suffix.hasPrefix("Inward")
        if suffix.hasPrefix("Inward") { model.config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true)) }
        if suffix == "FreeBottom" {
            model.edge = .bottom
            model.config.update(.bottom,app:"*",tuning:Tuning(key:.option,fresh:true,gain:1,inward:true))
        }
        if suffix == "FreeCompact" { model.config.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1)) }
        #if DEBUG
        if suffix == "InwardDown" || suffix == "InwardRetry" || suffix == "InwardDone" {
            model.runtime.startCheckFixture(model.config,quick:true)
            let x = suffix == "InwardRetry" ? 0.52 : 0.96
            model.runtime.checkFixture([Frame(1,x,0.5),Frame(1.04,x-0.08,0.5),Frame(1.08,x-0.08,0.7),Frame(1.12,0,0,count:0)],modifier:.clear)
            if suffix == "InwardDone" {
                model.runtime.checkFixture([Frame(1,x,0.5),Frame(1.04,x-0.08,0.5),Frame(1.08,x-0.08,0.3),Frame(1.12,0,0,count:0)],modifier:.clear)
            }
        }
        #endif
        let confirming = suffix == "Confirmation"
        if confirming {
            model.runtime.guided = true
            model.runtime.running = true
            model.runtime.pendingDirection = "up"
            model.runtime.status = "Preview only • Trackpad capture paused"
            model.runtime.prompt = "You wanted up. If it matches, press Return or click Confirm. Otherwise choose Skip."
        }
        // Set appearance on the host, without changing the user's preferences.
        let root = Group {
            if suffix == "Commands" {
                CommandPalette().background(Color(nsColor:.windowBackgroundColor))
            } else if suffix == "InwardApps" {
                ScrollView {
                    VStack(alignment:.leading,spacing:18) {
                        AppTurnPreview(edge:.right,visible:.constant(true))
                    }.padding(24)
                }.background(Color(nsColor:.windowBackgroundColor))
            } else { Dashboard() }
        }
        let host = NSHostingView(rootView:root.environmentObject(model)
            .environment(\.colorScheme,dark ? .dark : .light)
            .frame(width:size.width,height:size.height))
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
        host.frame = CGRect(origin:.zero,size:size)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(host.bounds.size,size)
        if suffix == "LiveGuide" { XCTAssertTrue(model.live) }
        XCTAssertEqual(model.runtime.running,confirming || suffix == "InwardDown" || suffix == "InwardRetry")
        XCTAssertFalse(FileManager.default.fileExists(atPath:temp.path))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
        host.cacheDisplay(in:host.bounds,to:bitmap)
        XCTAssertGreaterThanOrEqual(bitmap.pixelsWide,Int(size.width))
        if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let export = URL(fileURLWithPath:directory).appendingPathComponent(page.rawValue+suffix+".png")
            let data = try XCTUnwrap(bitmap.representation(using:.png,properties:[:]))
            try data.write(to:export)
        }
        window.contentView = nil
    }

    @MainActor func testPersonalScreens() async throws {
        for page in Page.sidebar + [.setup] {
            try render(page,dark:true,size:CGSize(width:1112,height:758),suffix:"Clean")
            try render(page,dark:false,size:CGSize(width:790,height:565),suffix:"CleanSmall")
        }
    }

    func testFullScreenSizesAndReducedMotion() async throws {
        try await render(.controls,dark:true,size:CGSize(width:1440,height:900),suffix:"Full")
        try await render(.controls,dark:false,size:CGSize(width:1240,height:800),suffix:"FullLight")
        try await render(.gestures,dark:false,size:CGSize(width:1728,height:1117),suffix:"Full")
        try await render(.overview,dark:true,size:CGSize(width:1512,height:982),suffix:"Full")
    }

    @MainActor func testFullScreenOnlyTargetsTheAttachedDashboard() async {
        _ = NSApplication.shared
        let mode = WindowMode()
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:650),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
        let other = NSWindow(contentRect:.zero,styleMask:[.borderless],backing:.buffered,defer:false)
        var calls = 0
        XCTAssertFalse(mode.toggle { _ in XCTFail("No dashboard") })
        mode.attach(window)
        mode.update(other)
        XCTAssertTrue(mode.toggle { target in
            XCTAssertTrue(target === window)
            calls += 1
        })
        window.collectionBehavior = [.fullScreenNone]
        XCTAssertFalse(mode.toggle { _ in XCTFail("Window disallows full screen") })
        mode.attach(other)
        XCTAssertFalse(mode.toggle { _ in XCTFail("Non-resizable window") })
        mode.attach(nil)
        XCTAssertEqual(calls,1)
        XCTAssertFalse(mode.full)
    }

    func testStudioLayout() async throws {
        try await render(.gestures,dark:true,size:CGSize(width:1080,height:718))
        try await render(.gestures,dark:true,size:CGSize(width:790,height:565),suffix:"Compact")
        try await render(.gestures,dark:false,size:CGSize(width:1112,height:758),suffix:"Light")
    }
    func testSettingsWithLiveGesturesPreservesSessionUntilUserStopsIt() async throws {
        try await render(.settings,dark:false,size:CGSize(width:790,height:565),suffix:"LiveGuide")
    }
    func testSupportingScreens() async throws {
        for page in [Page.overview,.profiles,.tools,.settings,.diagnostics,.test] {
            try await render(page,dark:true,size:CGSize(width:1024,height:700))
        }
    }
    func testControls() async throws {
        try await render(.controls,dark:true,size:CGSize(width:1080,height:718))
        try await render(.controls,dark:false,size:CGSize(width:790,height:565),suffix:"Compact")
    }
    func testComparison() async throws {
        try await render(.compare,dark:true,size:CGSize(width:1080,height:718))
        try await render(.compare,dark:false,size:CGSize(width:790,height:565),suffix:"Compact")
    }
    func testConfirmationPrompt() async throws {
        try await render(.test,dark:true,size:CGSize(width:790,height:565),suffix:"Confirmation")
        try await render(.test,dark:true,size:CGSize(width:1080,height:718),suffix:"Free")
        try await render(.test,dark:false,size:CGSize(width:790,height:565),suffix:"FreeCompact")
        try await render(.test,dark:false,size:CGSize(width:1080,height:718),suffix:"Inward")
        try await render(.gestures,dark:true,size:CGSize(width:1080,height:718),suffix:"Inward")
    }
    #if DEBUG
    func testAuditLayouts() async throws {
        try await render(.overview,dark:true,size:CGSize(width:790,height:565))
        try await render(.controls,dark:false,size:CGSize(width:540,height:452),suffix:"Commands")
        try await render(.test,dark:false,size:CGSize(width:790,height:565),suffix:"FreeBottom")
        try await render(.gestures,dark:true,size:CGSize(width:910,height:650),suffix:"FreeBottom")
    }
    func testTwoTurnScreens() async throws {
        try await render(.test,dark:false,size:CGSize(width:660,height:680),suffix:"InwardApps")
        for stage in ["InwardSmall","InwardDown","InwardRetry","InwardDone"] {
            try await render(.test,dark:stage != "InwardRetry",size:CGSize(width:790,height:565),suffix:stage)
        }
    }
    #endif
    func testNativeResources() async {
        await MainActor.run {
            #if DEBUG
            for state in MenuMark.allCases {
                XCTAssertEqual(state.image.size,NSSize(width:state.width,height:18))
                XCTAssertTrue(state.image.isTemplate)
                XCTAssertEqual(Set(state.image.representations.map(\.pixelsHigh)),[18,36])
            }
            XCTAssertEqual(Set(MenuMark.allCases.map(\.label)).count,3)
            XCTAssertFalse(Brand.icon.isTemplate)
            XCTAssertGreaterThan(Brand.logo.size.width,1000)
            XCTAssertEqual(Brand.wordmark.size.width/Brand.wordmark.size.height,950/264,accuracy:0.02)
            XCTAssertEqual(Brand.icon.size.width,1024)
            #else
            // The release test host is not the packaged application.
            let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let brand = root.appending(path:"Design/Brand")
            XCTAssertEqual(NSImage(contentsOf:brand.appending(path:"FLOW-Icon.png"))?.size.width,1024)
            for name in ["FLOW.png","FLOW-Menu.png","FLOW-Wordmark.png","FLOW.icns"] {
                XCTAssertNotNil(NSImage(contentsOf:brand.appending(path:name)))
            }
            #endif
        }
    }
}
