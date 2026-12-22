import AppKit
import SwiftUI
import XCTest
@testable import Flow
import FlowCore

final class DraftReportTests:XCTestCase {
    private let sample = """
    {"completed":"2025-01-01T00:00:00Z","version":"0.5.1","results":[
        {"edge":"Left edge","attempts":[2,1],"retries":[{"offEdge":1},{}]},
        {"edge":"Bottom edge","attempts":[5,3],"retries":[{"key":3,"tooFar":1},{"key":1,"tooFar":1}]},
        {"edge":"Top edge","attempts":[2,2],"retries":[{"key":1},{"extraTouch":1}]}
    ]}
    """

    func testOlderPracticeKeepsAmbiguousModifierReasonAndLabelsBothAxes() throws {
        guard case .saved(let report) = DraftReport.decode(Data(sample.utf8)) else { return XCTFail() }
        XCTAssertEqual(report.version,"0.5.1")
        XCTAssertEqual(report.firstTries,1)
        XCTAssertEqual(report.retries,9)
        XCTAssertEqual(report.attempts,15)
        XCTAssertEqual(report.rows.map(\.direction),["Up","Down","Right","Left","Right","Left"])
        XCTAssertEqual(report.rows[2].detail,"Modifier issue ×3 · Moved too far inward")
        XCTAssertEqual(report.rows[1].detail,"First try")
        XCTAssertTrue(report.rows.allSatisfy { $0.activation == nil && $0.method == "Method unrecorded" })
    }

    func testRefreshReadsLatestSavedCountsWithoutWritingOrRetainingStaleResults() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let path = root.appendingPathComponent("draft-counts-latest.json")
        XCTAssertEqual(DraftReport.load(from:root),.absent)
        XCTAssertFalse(FileManager.default.fileExists(atPath:root.path))
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        for reason in ["key","keyMissing","keyChanged","keyEarly"] {
            let bytes = Data(sample.replacingOccurrences(of:"\"key\"",with:"\"\(reason)\"").utf8)
            try bytes.write(to:path,options:.atomic)
            guard case .saved(let report) = DraftReport.load(from:root) else { return XCTFail(reason) }
            XCTAssertEqual(report.rows[2].reasons[reason],3)
            XCTAssertEqual(try Data(contentsOf:path),bytes)
        }
        try Data("bad".utf8).write(to:path,options:.atomic)
        XCTAssertEqual(DraftReport.load(from:root),.unreadable)
        try FileManager.default.removeItem(at:path)
        XCTAssertEqual(DraftReport.load(from:root),.absent)
    }

    private let labeled = """
    {"completed":"2026-01-01T00:00:00Z","version":"0.5.4","results":[
        {"edge":"Left edge","activation":"sideTurn","attempts":[2,1],"retries":[{"offEdge":1},{}]},
        {"edge":"Bottom edge","activation":"centerTurn","attempts":[1,1],"retries":[{},{}]},
        {"edge":"Top edge","activation":"keyTurn","attempts":[2,1],"retries":[{"keyEarly":1},{}]}
    ]}
    """

    func testMethodsCannotBeMisattributedToOtherEdges() {
        guard case .saved(let report) = DraftReport.decode(Data(labeled.utf8)) else { return XCTFail() }
        XCTAssertEqual(report.rows.map(\.activation),[.sideTurn,.sideTurn,.centerTurn,.centerTurn,.keyTurn,.keyTurn])
        for (before,after) in [("keyTurn","centerTurn"),("sideTurn","keyTurn"),("centerTurn","sideTurn"),
                               ("centerTurn","unknown")] {
            let bytes = Data(labeled.replacingOccurrences(of:before,with:after).utf8)
            XCTAssertEqual(DraftReport.decode(bytes),.unreadable)
        }
    }

    func testInvalidCountsAreRejectedAsAWhole() {
        let invalid = [
            ("Left edge","Bottom edge"),("Top edge","Bottom double tap"),("0.5.1","bogus"),
            ("[2,1]","[1,1]"),("[2,1]","[2]"),("[2,1]","[2,1,1]"),("[2,1]","[2,0]"),
            ("[5,3]","[6,3]"),("offEdge","unknown"),("\"key\":3","\"key\":0"),
            ("\"key\":3","\"key\":9223372036854775807"),("\"key\":3","\"key\":-1"),
            ("[{\"offEdge\":1},{}]","[]"),("2025-01-01T00:00:00Z","bad")
        ]
        for (before,after) in invalid {
            let data = Data(sample.replacingOccurrences(of:before,with:after).utf8)
            XCTAssertEqual(DraftReport.decode(data),.unreadable,after)
        }
        XCTAssertEqual(DraftReport.decode(Data((sample + String(repeating:" ",count:8192)).utf8)),.unreadable)
    }

    @MainActor func testExpandedPracticeFitsCompactContentWidth() async throws {
        _ = NSApplication.shared
        let report = DraftReport.decode(Data(labeled.utf8))
        let root = DraftResultsView(report:report,expanded:true).frame(width:550)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let view = NSHostingView(rootView:root)
        let frame = CGRect(origin:.zero,size:view.fittingSize)
        let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = view
        defer { window.contentView = nil }
        view.frame = frame
        view.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(frame.height,220)
        XCTAssertLessThan(frame.height,520)
        XCTAssertEqual(frame.width,550)
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
            view.cacheDisplay(in:view.bounds,to:bitmap)
            let out = URL(fileURLWithPath:dir).appendingPathComponent("Draft-results.png")
            try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:out)
        }
    }
}
