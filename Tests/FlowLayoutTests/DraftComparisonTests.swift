import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class DraftComparisonTests:XCTestCase {
    private let safari = "com.apple.Safari"
    private let finder = "com.apple.finder"
    private let xcode = "com.apple.dt.Xcode"

    private func comparison(_ draft:Config, baseline:Config = .factory, app:String = "*", edge:Trigger? = .right) -> DraftComparison {
        DraftComparison(draft.impacts(comparedTo:baseline),selected:app,filter:edge)
    }

    func testSafariOverrideAndScopeCountAreSpecificToComparedGesture() throws {
        var before = Config.factory
        before.update(.right,app:safari,inherit:true)
        var game = Profile("org.example.game","Example Game",before.profiles[0].tools)
        game.excluded = true
        before.profiles.append(game)
        var after = before
        after.update(.right,app:safari,action:.tools)
        after.update(.left,app:"*",action:.off)
        let review = comparison(after,baseline:before,app:safari,edge:nil)
        XCTAssertEqual(review.trigger,.right)
        XCTAssertEqual(review.changedCount,1)
        XCTAssertEqual(review.rows.prefix(2).map(\.id),[safari,"*"])
        let row = try XCTUnwrap(review.rows.first)
        XCTAssertEqual(row.label(saved:true),"Volume")
        XCTAssertEqual(row.label(saved:false),"Notes, Calculator")
        XCTAssertEqual(review.rows.first { $0.id == finder }?.label(saved:false),"Volume")
        XCTAssertEqual(review.rows.first { $0.id == xcode }?.explanation,"App override")
        XCTAssertEqual(review.rows.first { $0.id == game.id }?.explanation,"Excluded")
        XCTAssertFalse(try XCTUnwrap(review.rows.first { $0.id == game.id }).changed)
        XCTAssertEqual(review.matching("APPLE safari").map(\.id),[safari])
        XCTAssertEqual(review.matching("  ").count,6)
        XCTAssertTrue(review.matching("Calculator").isEmpty)
        XCTAssertEqual(comparison(after,baseline:before,edge:.left).changedCount,5)
    }

    func testLocalRemedyPreservesOtherToolsAndActivationWithGuardedUndo() throws {
        let saved = Config.factory
        var draft = saved
        draft.update(.right,app:"*",action:.brightness)
        draft.update(.right,app:safari,tuning:Tuning(key:.control,fresh:true,gain:1.1))
        let review = comparison(draft)
        let override = try XCTUnwrap(review.rows.first { $0.id == safari })
        let inherited = try XCTUnwrap(review.rows.first { $0.id == finder })
        let useDefault = try XCTUnwrap(DraftComparison.Adjustment(override,baseline:saved,draft:draft))
        let keep = try XCTUnwrap(DraftComparison.Adjustment(inherited,baseline:saved,draft:draft))
        var proposed = draft
        useDefault.apply(to:&proposed,saved:saved)
        var expected = draft
        expected.profiles[1].bindings[.right] = nil
        XCTAssertEqual(proposed,expected)
        XCTAssertEqual(proposed.resolve(.right,app:safari).action,.brightness)
        keep.apply(to:&proposed,saved:saved)
        XCTAssertEqual(proposed,expected)
        useDefault.undo(in:&proposed,saved:saved)
        XCTAssertEqual(proposed,draft)
        keep.apply(to:&proposed,saved:saved)
        XCTAssertEqual(proposed.resolve(.right,app:finder).action,.volume)
        XCTAssertEqual(proposed.resolve(.right,app:safari).action,.tools)
        proposed.flip.toggle()
        let modified = proposed
        keep.undo(in:&proposed,saved:saved)
        XCTAssertEqual(proposed,modified)
        var changedBase = saved
        changedBase.precise.toggle()
        proposed = draft
        keep.apply(to:&proposed,saved:changedBase)
        XCTAssertEqual(proposed,draft)
        draft.update(.right,app:"*",action:.off)
        XCTAssertNil(DraftComparison.Adjustment(inherited,baseline:saved,draft:draft))
    }

    func testExcludedNewRemovedDefaultAndShortcutRulesNeverOfferRemedy() throws {
        let before = Config.factory
        var after = before
        after.update(.right,app:"*",action:.off)
        after.update(.shortcut,app:"*",action:.off)
        after.profiles[1].excluded = true
        after.profiles.removeAll { $0.id == finder }
        after.profiles.append(Profile("org.example.new","New",before.profiles[0].tools))
        for row in comparison(after).rows where ["*",safari,finder,"org.example.new"].contains(row.id) {
            XCTAssertNil(DraftComparison.Adjustment(row,baseline:before,draft:after))
        }
        for row in comparison(after,edge:.shortcut).rows {
            XCTAssertNil(DraftComparison.Adjustment(row,baseline:before,draft:after))
        }
    }

    func testActivationGainAndChangedTargetsAreVisibleForUnchangedActionNames() throws {
        let before = Config.factory
        var after = before
        after.update(.right,app:"*",tuning:Tuning(key:.option,fresh:true,gain:1.25))
        let row = try XCTUnwrap(comparison(after).rows.first)
        XCTAssertEqual(row.detail(saved:true),"Inward turn · 100%")
        XCTAssertEqual(row.detail(saved:false),"Fresh Option + Slide · 125%")
        after.profiles[1].tools[0] = Tool("Notes","org.example.other")
        let safariRow = try XCTUnwrap(comparison(after,app:safari).rows.first)
        XCTAssertTrue(safariRow.retargeted)
        XCTAssertEqual(safariRow.explanation,"Target changed")
        XCTAssertNotEqual(safariRow.fullLabel(saved:true),safariRow.fullLabel(saved:false))
        XCTAssertFalse(safariRow.fullLabel(saved:false).contains("org.example.other"))
    }

    @MainActor func testLargeLibraryFitsCompactEditorWithoutSavingOrActing() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:file)
        model.reduce = true
        let before = model.config
        var draft = before
        for index in draft.profiles.count..<100 {
            draft.profiles.append(Profile("org.example.app\(index)","Example \(index)",before.profiles[0].tools))
        }
        draft.update(.right,app:"*",action:.brightness)
        draft.update(.right,app:"org.example.app99",action:.tools)
        XCTAssertNil(draft.error)
        let report = comparison(draft,app:"org.example.app99")
        XCTAssertEqual(report.rows.count,100)
        XCTAssertEqual(report.rows.first?.id,"org.example.app99")
        XCTAssertEqual(report.matching("example app99").map(\.id),["org.example.app99"])
        model.draft = draft
        for dark in [true,false] {
            model.dark = dark
            let root = Editor(value:draft,selected:"org.example.app99",tab:3)
                .environmentObject(model).environment(\.colorScheme,dark ? .dark:.light)
            let host = NSHostingView(rootView:root)
            let frame = NSRect(x:0,y:0,width:630,height:545)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
            window.contentView = host
            defer { window.contentView = nil }
            host.frame = frame
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize,frame.size)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:bitmap)
            if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let name = dark ? "DraftLibraryDark.png" : "DraftLibraryLight.png"
                let path = URL(fileURLWithPath:dir).appendingPathComponent(name)
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:path)
            }
            XCTAssertEqual(model.draft,draft)
            XCTAssertEqual(model.config,before)
            XCTAssertFalse(model.live || model.runtime.running || model.sound.enabled || model.stabilize)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        }
    }
}
