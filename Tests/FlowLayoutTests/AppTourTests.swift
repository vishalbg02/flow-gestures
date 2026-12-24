import SwiftUI
import XCTest
@testable import Flow
import FlowCore

@MainActor final class AppTourTests: XCTestCase {
    private func workspace() -> Workspace {
        Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),initialConfig:.personal)
    }

    func testFirstRunAndReplayUseTheActualPagesWithoutStartingAnything() async throws {
        let m = workspace()
        m.isFirstLesson = true
        m.page = .setup
        m.leavePractice(review:false,completed:false)
        XCTAssertTrue(m.tourSeen)
        XCTAssertFalse(m.isFirstLesson)
        for step in AppTour.Stop.allCases {
            XCTAssertEqual(m.tour?.stop,step)
            XCTAssertEqual(m.page,step.page)
            XCTAssertFalse(m.reviewAfterLesson || m.live || m.lesson.running || m.sound.enabled)
            if step == .profiles {
                m.moveTour(back:true)
                XCTAssertEqual(m.page,.gestures)
                m.moveTour()
            }
            m.moveTour()
        }
        XCTAssertNil(m.tour)
        XCTAssertEqual(m.page,.controls)
        XCTAssertEqual(m.config,.personal)
        m.page = .setup
        m.leavePractice(review:false,completed:true)
        XCTAssertNil(m.tour)
        m.tour = AppTour()
        m.moveTour()
        m.moveTour(skip:true)
        XCTAssertNil(m.tour)
        XCTAssertEqual(m.page,.controls)
        XCTAssertFalse(m.reviewAfterLesson)
    }

    func testActivationRequestWaitsUntilSkipOrFinishAndNeverEnablesLive() async {
        for skip in [true,false] {
            let m = workspace()
            m.page = .setup
            m.leavePractice(review:true,completed:true)
            XCTAssertFalse(m.reviewAfterLesson)
            XCTAssertNotNil(m.tour)
            for _ in AppTour.Stop.allCases where m.tour != nil { m.moveTour(skip:skip) }
            XCTAssertNil(m.tour)
            XCTAssertTrue(m.reviewAfterLesson)
            XCTAssertEqual(m.page,.controls)
            XCTAssertFalse(m.live || m.stabilize || m.sound.enabled)
        }
    }

    func testSmallWindowTourAndKeyGuidance() async throws {
        _ = NSApplication.shared
        let m = workspace()
        m.reduce = true
        for step in AppTour.Stop.allCases {
            let view = NSHostingView(rootView:TourBanner(stop:step).environmentObject(m).frame(width:554))
            XCTAssertEqual(view.fittingSize.width,554)
            XCTAssertLessThan(view.fittingSize.height,186)
        }
        m.page = .setup
        for edge in [Trigger.top,.bottom,.media,.corner] {
            let lesson = GuidedLesson(edge:edge,config:.personal,app:"*",pin:nil)
            XCTAssertTrue(lesson.start.contains("when ready"))
            XCTAssertTrue(lesson.route.movementHint.hasPrefix("Hold Option."))
            m.lessonEdge = edge
            let view = NSHostingView(rootView:SetupView().environmentObject(m).frame(width:712).padding(14)
                .environment(\.colorScheme,.light).background(Color(rgb:0xf8faff)))
            let frame = CGRect(origin:.zero,size:view.fittingSize)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = view
            defer { window.contentView = nil }
            view.frame = frame
            view.layoutSubtreeIfNeeded()
            XCTAssertEqual(frame.width,740)
            XCTAssertLessThanOrEqual(frame.height,535)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                let out = URL(fileURLWithPath:dir).appendingPathComponent("Hold-\(edge.rawValue).png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
            }
        }
    }
}
