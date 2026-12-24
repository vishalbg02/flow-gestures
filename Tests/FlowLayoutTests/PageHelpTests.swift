import SwiftUI
import XCTest
@testable import Flow

@MainActor final class PageHelpTests: XCTestCase {
    func testEveryVisiblePageAndSettingsPaneHasCompactHelp() async throws {
        _ = NSApplication.shared
        var guides = try (Page.sidebar + [.setup]).filter { $0 != .settings }.map {
            try XCTUnwrap(PageHelp.guide(for:$0))
        }
        guides += try PreferencePane.visible.map { try XCTUnwrap(PageHelp.guide(for:.settings,pane:$0)) }
        XCTAssertEqual(Set(guides.map(\.title)).count,guides.count)
        for guide in guides {
            XCTAssertFalse(guide.summary.isEmpty)
            XCTAssertFalse(guide.tips.isEmpty)
            for (title,body) in guide.tips {
                XCTAssertFalse(title.isEmpty)
                XCTAssertFalse(body.isEmpty)
            }
            for scheme in [ColorScheme.light,.dark] {
                let host = NSHostingView(rootView:PageHelpContent(guide:guide).environment(\.colorScheme,scheme))
                XCTAssertEqual(host.fittingSize.width,346,accuracy:1,guide.title)
                XCTAssertLessThan(host.fittingSize.height,460,guide.title)
            }
        }
    }

    func testProfileGuideExplainsScopeAndOptionGuideAllowsWaiting() async throws {
        let profile = try XCTUnwrap(PageHelp.guide(for:.profiles))
        XCTAssertTrue(profile.summary.contains("gestures and Quick Tools"))
        XCTAssertTrue(profile.tips.contains { $0.1.contains("Music") })
        XCTAssertTrue(profile.tips.contains { $0.1.contains("Excluded apps") })
        let gestures = try XCTUnwrap(PageHelp.guide(for:.gestures))
        XCTAssertTrue(gestures.tips.contains { $0.0.contains("Option") && $0.1.contains("keep it down") })
    }
}
