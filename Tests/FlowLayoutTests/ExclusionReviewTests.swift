import SwiftUI
import AppKit
import XCTest
@testable import Flow
@testable import FlowCore

final class ExclusionReviewTests:XCTestCase {
    private var baseline:Config {
        var c = Config()
        c.profiles[1].excluded = true
        c.profiles[2].excluded = true
        return c
    }

    private var draft:Config {
        var c = baseline
        c.profiles[1].name = "Renamed app"
        c.profiles[1].excluded = false
        c.profiles.remove(at:2)
        c.update(.right,app:c.profiles[1].id,action:.tracks)
        c.flip.toggle()
        return c
    }

    func testRenamedAndMissingAppsRetainOriginalIdentitiesAndAllOtherEdits() throws {
        let original = baseline
        let next = draft
        XCTAssertEqual(next.removedExclusions(from:original),Array(original.profiles[1...2]))
        let protected = try XCTUnwrap(next.preservingExclusions(from:original))
        XCTAssertEqual(protected.flip,next.flip)
        XCTAssertEqual(protected.profiles[1].name,"Renamed app")
        XCTAssertEqual(protected.profiles[1].bindings[.right],.tracks)
        XCTAssertEqual(protected.profiles.last,original.profiles[2])
        for app in original.profiles[1...2] {
            for edge in Trigger.allCases {
                XCTAssertEqual(protected.resolve(edge,app:app.id,pinned:"*").action,.off)
            }
        }
        XCTAssertTrue(protected.removedExclusions(from:original).isEmpty)
        XCTAssertEqual(protected.preservingExclusions(from:original),protected)
    }

    func testCapacityFailureCannotPartiallyRestoreExclusions() {
        var next = draft
        while next.profiles.count < 100 {
            var app = next.profiles[1]
            app.id = "org.example.extra\(next.profiles.count)"
            next.profiles.append(app)
        }
        XCTAssertNil(next.error)
        let before = next
        XCTAssertNil(next.preservingExclusions(from:baseline))
        XCTAssertEqual(next,before)
        next.profiles.removeLast()
        XCTAssertEqual(next.preservingExclusions(from:baseline)?.profiles.count,100)
    }

    @MainActor func testWarningFitsTheReviewColumn() async throws {
        _ = NSApplication.shared
        let root = ExclusionReview(baseline:baseline,value:.constant(draft))
            .frame(width:502).padding(14).environment(\.colorScheme,.dark)
            .background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(frame.width,530)
        XCTAssertLessThanOrEqual(frame.height,290)
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let out = URL(fileURLWithPath:dir).appendingPathComponent("ExclusionReview.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
        }
    }
}
