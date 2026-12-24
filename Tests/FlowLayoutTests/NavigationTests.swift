import AppKit
import SwiftUI
import XCTest
@testable import Flow
import FlowCore

final class NavigationTests:XCTestCase {
    func testTemporarySidebarDoesNotChangeWideWindowChoice() {
        var state = SidebarState()
        XCTAssertTrue(state.shown(width:840))
        XCTAssertFalse(state.shown(width:839))
        XCTAssertNil(state.toggle(width:790))
        XCTAssertTrue(state.shown(width:790))
        XCTAssertFalse(state.wideHidden)
        XCTAssertEqual(state.toggle(width:1240),true)
        XCTAssertFalse(state.shown(width:840))
        XCTAssertTrue(state.shown(width:790))
        XCTAssertNil(state.toggle(width:790))
        XCTAssertFalse(state.shown(width:790))
        XCTAssertTrue(state.wideHidden)
        XCTAssertEqual(state.toggle(width:840),false)
        XCTAssertTrue(state.shown(width:1240))
    }

    func testSidebarClampsDuringResizeWithoutLosingWidePreference() {
        var state = SidebarState()
        XCTAssertEqual(state.width(in:1240),208)
        XCTAssertEqual(state.width(in:1240,translation:-43),176)
        XCTAssertEqual(state.width(in:1240,translation:700),248)
        XCTAssertEqual(state.width(in:1240,translation:.nan),208)
        state.preferred = 248
        XCTAssertEqual(state.width(in:840),234)
        XCTAssertEqual(state.width(in:840,translation:-5),229)
        XCTAssertEqual(state.width(in:790),184)
        XCTAssertEqual(state.width(in:1300),248)
        state.preferred = .infinity
        XCTAssertEqual(state.width(in:1024),208)
        state.preferred = 45
        XCTAssertEqual(state.width(in:1024),208)
    }

    func testOverviewCountsFollowAppThenPinAndRespectExclusion() {
        var config = Config.factory
        let safari = "com.apple.Safari"
        func status(pin:String?,app:String = "com.apple.finder",live:Bool = false) -> OverviewSession {
            let scope = SessionScope(config:config,pin:pin,sound:nil,display:nil,playback:false,stabilize:false)
            return OverviewSession(scope:scope,appID:app,appName:"Finder",live:live,lastAction:"Saved action")
        }
        let base = status(pin:nil)
        XCTAssertEqual(base.available,1)
        XCTAssertEqual(base.issues,["Sound off","No display control","Player unavailable"])
        XCTAssertNil(base.lastAction)
        XCTAssertEqual(base.profile.id,"com.apple.finder")
        let switched = status(pin:safari,live:true)
        XCTAssertTrue(switched.pinned)
        XCTAssertEqual(switched.profile.id,safari)
        XCTAssertEqual(switched.available,2)
        XCTAssertEqual(switched.lastAction,"Saved action")
        XCTAssertEqual(status(pin:nil,app:"example.unknown").profile.id,"*")
        config.profiles[3].excluded = true
        let excluded = status(pin:safari,live:true)
        XCTAssertEqual(excluded.profile.id,"com.apple.finder")
        XCTAssertFalse(excluded.pinned)
        XCTAssertNil(excluded.lastAction)
        XCTAssertTrue(excluded.issues.isEmpty)
        XCTAssertEqual(excluded.available,0)
    }

    func testOverviewMuteAndPreviewOnlyCountIndependently() {
        var config = Config.factory
        config.profiles[0].bindings[.top] = .zoom
        for canMute in [true,false] {
            let sound = SoundSnapshot(device:5,property:6,value:0.5,muted:true,canMute:canMute)
            let scope = SessionScope(config:config,pin:nil,sound:sound,display:1,playback:true,stabilize:false)
            let summary = OverviewSession(scope:scope,appID:"*",appName:"Test",live:false,lastAction:"")
            XCTAssertEqual(summary.available,canMute ? 5:4)
            XCTAssertEqual(summary.issues,canMute ? ["Preview only"]:["Preview only","Mute unavailable"])
        }
    }

    @MainActor func testNavigationRendersWithoutLaunchingOrPersisting() async throws {
        _ = NSApplication.shared
        let saved = UserDefaults.standard.object(forKey:SidebarState.defaultsKey) as? Bool
        let widthBefore = UserDefaults.standard.object(forKey:SidebarState.widthKey) as? Double
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let fixtures:[(String,Page,CGFloat,CGFloat,Bool,SidebarState)] = [
            ("OverviewPinned",.overview,1112,758,true,SidebarState()),
            ("OverviewCompact",.overview,790,565,false,SidebarState()),
            ("OverviewNarrow",.overview,840,565,true,SidebarState(preferred:176)),
            ("OverviewLong",.overview,840,565,false,SidebarState(preferred:248)),
            ("TemporarySidebar",.compare,790,565,true,SidebarState(compactOpen:true)),
            ("HiddenSidebar",.controls,1112,758,false,SidebarState(wideHidden:true))
        ]
        for (name,page,width,height,dark,state) in fixtures {
            let m = Workspace(file:url,appearance:dark)
            #if DEBUG
            m.simulatedFront = "com.apple.finder"
            #endif
            m.reduce = true
            m.page = page
            m.pinned = "com.apple.Safari"
            m.light = ScreenLevel(display:1,value:0.46)
            if name == "OverviewLong" { m.config.profiles[1].name = "A deliberately long profile for narrow screens and multiple displays" }
            if name == "OverviewPinned" {
                m.live = true
                m.lastAction = "Finder · Right edge · Quick Tools"
            }
            let before = m.config
            let bounds = NSRect(x:0,y:0,width:width,height:height)
            let host = NSHostingView(rootView:Dashboard(sidebarState:state).environmentObject(m)
                .environment(\.colorScheme,dark ? .dark:.light)
                .frame(width:width,height:height))
            let window = NSWindow(contentRect:bounds,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = host
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
            host.frame = bounds
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize,bounds.size)
            if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                host.cacheDisplay(in:host.bounds,to:bitmap)
                let output = URL(fileURLWithPath:directory).appendingPathComponent(name+".png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:output)
            }
            XCTAssertEqual(m.config,before)
            XCTAssertEqual(m.live,name == "OverviewPinned")
            XCTAssertEqual(m.pinned,"com.apple.Safari")
            XCTAssertEqual(m.selected,"*")
            XCTAssertFalse(m.runtime.running || m.runtime.capturing || m.sound.enabled || m.stabilize)
        }
        XCTAssertEqual(UserDefaults.standard.object(forKey:SidebarState.defaultsKey) as? Bool,saved)
        XCTAssertEqual(UserDefaults.standard.object(forKey:SidebarState.widthKey) as? Double,widthBefore)
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }
}
