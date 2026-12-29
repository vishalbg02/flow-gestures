import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class PracticeReasonTests: XCTestCase {
    private let safari = "com.apple.Safari"
    private let finder = "com.apple.finder"
    private let xcode = "com.apple.dt.Xcode"

    private func reason(_ config: Config = Config(), edge: Trigger = .right, selected: String = "*",
                        app: String = "com.apple.Safari", pin: String? = nil,
                        paused: Bool = false) -> PracticeReason {
        PracticeReason(config:config,edge:edge,selected:selected,front:app,frontName:"",
                       pinned:pin,paused:paused,capabilities:WorkflowCapabilities())
    }

    func testSelectedProfileIsIndependentOfFrontAndPin() throws {
        let config = Config()
        for edge in Studio.edges + [.media,.corner] {
            for profile in config.profiles {
                for pin in [nil,safari,xcode] {
                    let why = reason(config,edge:edge,selected:profile.id,app:finder,pin:pin)
                    XCTAssertEqual(why.preview.result.match,config.resolve(edge,app:profile.id))
                    XCTAssertEqual(why.preview.result.instruction,LiveRoute(edge,config:config,app:profile.id,pinned:nil).instruction)
                    XCTAssertEqual(try XCTUnwrap(why.external).result.match,config.resolve(edge,app:finder,pinned:pin))
                }
            }
        }
        let comparison = reason(selected:safari,app:finder,pin:xcode)
        XCTAssertEqual(comparison.preview.result.skipped,"Overrides Default · Volume")
        XCTAssertEqual(comparison.preview.result.match.tools.map(\.title),["Notes","Calculator"])
        let other = try XCTUnwrap(comparison.external)
        XCTAssertEqual(other.result.match.tools.map(\.title),["Terminal","Documentation"])
        XCTAssertTrue(other.details.joined().contains("Unpin Xcode"))
        XCTAssertTrue(other.details.joined().contains("Volume"))
    }

    func testExclusionsAndPauseBeatPin() throws {
        var config = Config()
        let index = try XCTUnwrap(config.profiles.firstIndex { $0.id == finder })
        config.profiles[index].excluded = true
        let why = reason(config,app:finder,pin:xcode)
        XCTAssertEqual(why.preview.result.match.action,.volume)
        let other = try XCTUnwrap(why.external)
        XCTAssertEqual(other.result.match.action,.off)
        XCTAssertTrue(other.details.joined().contains("blocks the Xcode pin"))
        XCTAssertNil(other.result.instruction)
        let blocked = reason(config,selected:finder,app:safari,pin:finder)
        XCTAssertEqual(blocked.preview.result.match.reason,"Finder is excluded")
        XCTAssertEqual(blocked.external?.result.match.reason,"Pinned profile is excluded")
        XCTAssertTrue(try XCTUnwrap(blocked.external).details.joined().contains("Unpin Finder"))
        let paused = reason(config,selected:finder,app:safari,pin:finder,paused:true)
        XCTAssertEqual(paused.preview.result.match.reason,"FLOW is paused")
        XCTAssertEqual(paused.external?.result.match.reason,"FLOW is paused")
    }

    func testUnknownAppAndPreviewOnlyWarnings() throws {
        XCTAssertNil(reason(app:"",pin:safari).external)
        let unknown = try XCTUnwrap(reason(app:"org.example.Reader").external)
        XCTAssertTrue(unknown.title.contains("org.example.Reader"))
        XCTAssertEqual(unknown.result.match.action,.volume)
        XCTAssertTrue(unknown.result.warnings.contains { $0.contains("sound controls") })
        var config = Config()
        config.update(.right,app:safari,action:.keys)
        let only = reason(config,selected:safari)
        XCTAssertFalse(only.hasHelper)
        XCTAssertTrue(only.preview.result.warnings.contains { $0.contains("Choose what this gesture runs") })
        config.update(.right,app:safari,action:.off)
        let off = reason(config,selected:safari)
        XCTAssertNil(off.preview.result.instruction)
        XCTAssertTrue(off.preview.details.joined().contains("assign an action"))
    }

    func testSideStartAccountsForTopRightTapAndNarrowZones() {
        var config = Config()
        let defaultRight = reason(config)
        XCTAssertNil(defaultRight.conflict)
        XCTAssertTrue(defaultRight.conditions.contains("50%"))
        config.width = 0.20
        config.start = 0.79
        config.end = 1
        XCTAssertNil(config.error)
        XCTAssertTrue(reason(config).conditions.contains("79.5%"))
        config.start = 0.82
        XCTAssertNil(config.error)
        XCTAssertNotNil(reason(config).conflict)
        XCTAssertNil(reason(config,edge:.left).conflict)
        config.update(.right,app:"*",action:.off)
        XCTAssertNil(reason(config).conflict)
    }

    func testBottomSlideAndTapExplainSeparateActivations() {
        var config = Config()
        let mode = Tuning.bottomCenter(from:Tuning(key:.shift,fresh:true,gain:1))
        config.update(.bottom,app:safari,tuning:mode)
        let slide = reason(config,edge:.bottom,selected:safari)
        let tap = reason(config,edge:.media,selected:safari)
        XCTAssertEqual(slide.preview.result.instruction,mode.caption)
        XCTAssertTrue(slide.conditions.contains("18%"))
        XCTAssertEqual(tap.preview.result.instruction,"Fresh Shift + Tap twice")
        XCTAssertEqual(tap.preview.result.match.reason,"Inherited from Default")
        XCTAssertTrue(tap.preview.details.joined().contains("Activation comes from Safari"))
        XCTAssertTrue(tap.conditions.contains("450 ms"))
    }

    @MainActor
    func testExpandedComparisonFitsCompactWindowWithoutSession() async throws {
        _ = NSApplication.shared
        let why = reason(selected:safari,app:finder,pin:xcode)
        let card = PracticeReasonCard(reason:why,expanded:true)
            .frame(width:540).padding(8).background(Color(nsColor:.windowBackgroundColor))
        let host = NSHostingView(rootView:card)
        let size = host.fittingSize
        XCTAssertEqual(size.width,556,accuracy:1)
        XCTAssertGreaterThan(size.height,200)
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = CGRect(origin:.zero,size:size)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
        host.cacheDisplay(in:host.bounds,to:bitmap)
        if let directory = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let path = URL(fileURLWithPath:directory).appendingPathComponent("PracticeReason.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:path)
        }
    }
}
