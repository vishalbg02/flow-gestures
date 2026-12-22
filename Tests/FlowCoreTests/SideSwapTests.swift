import XCTest
@testable import FlowCore

final class SideSwapTests: XCTestCase {
    func testDefaultChangesOnlySideBindingsAndPreservesPhysicalTuning() throws {
        var draft = Config()
        draft.width = 0.09
        draft.start = 0.25
        draft.end = 0.85
        draft.excludeCorners = true
        draft.flip = true
        draft.profiles[2].excluded = true
        draft.update(.left,app:"*",tuning:Tuning(key:nil,fresh:false,gain:0.75,inward:true))
        draft.update(.right,app:"*",tuning:Tuning(key:.control,fresh:true,gain:1.5))
        let initial = draft
        let swap = try XCTUnwrap(SideSwap(draft,app:"*"))
        XCTAssertTrue(swap.apply(to:&draft))
        var expected = initial
        expected.update(.left,app:"*",action:.volume)
        expected.update(.right,app:"*",action:.brightness)
        XCTAssertEqual(draft,expected)
        XCTAssertNil(draft.error)
        XCTAssertEqual(draft.resolve(.right,app:"com.apple.Safari").action,.tools)
        XCTAssertEqual(draft.resolve(.left,app:"com.apple.Safari").action,.volume)
        XCTAssertEqual(draft.resolve(.left,app:"com.apple.dt.Xcode").action,.off)
        XCTAssertFalse(swap.apply(to:&draft))
        XCTAssertTrue(swap.undo(in:&draft))
        XCTAssertEqual(draft,initial)
        XCTAssertFalse(swap.undo(in:&draft))
    }

    func testAllOptionalBindingsRestoreExactlyIncludingExplicitDefaultAndOff() throws {
        let app = "com.apple.finder"
        let choices: [Action?] = [nil] + Trigger.left.choices.map(Optional.some)
        for left in choices {
            for right in choices {
                var draft = Config()
                if let left { draft.update(.left,app:app,action:left) }
                if let right { draft.update(.right,app:app,action:right) }
                draft.update(.left,app:app,tuning:Tuning(key:.shift,fresh:true,gain:1.75))
                let first = draft.resolve(.left,app:app).action
                let second = draft.resolve(.right,app:app).action
                let initial = draft
                if first == second {
                    XCTAssertNil(SideSwap(draft,app:app))
                    continue
                }
                let swap = try XCTUnwrap(SideSwap(draft,app:app))
                XCTAssertTrue(swap.apply(to:&draft))
                var expected = initial
                expected.update(.left,app:app,action:second)
                expected.update(.right,app:app,action:first)
                XCTAssertEqual(draft,expected)
                XCTAssertNil(draft.error)
                XCTAssertTrue(swap.undo(in:&draft))
                XCTAssertEqual(draft,initial)
            }
        }
    }

    func testUndoRestoresInheritanceAfterUnrelatedEditsAndOtherSwaps() throws {
        var draft = Config()
        let app = "com.apple.Safari"
        let local = try XCTUnwrap(SideSwap(draft,app:app))
        XCTAssertTrue(local.apply(to:&draft))
        let defaults = try XCTUnwrap(SideSwap(draft,app:"*"))
        XCTAssertTrue(defaults.apply(to:&draft))
        draft.update(.top,app:app,action:.off)
        draft.reverse = true
        draft.profiles.swapAt(1,2)
        XCTAssertTrue(local.undo(in:&draft))
        XCTAssertEqual(draft.resolve(.left,app:app).action,.volume)
        XCTAssertEqual(draft.resolve(.right,app:app).action,.tools)
        XCTAssertTrue(defaults.undo(in:&draft))
        var expected = Config()
        expected.update(.top,app:app,action:.off)
        expected.reverse = true
        expected.profiles.swapAt(1,2)
        XCTAssertEqual(draft,expected)
    }

    func testExcludedMissingAndStaleEditsCannotOverwriteCurrentBindings() throws {
        var draft = Config()
        let app = draft.profiles[1].id
        let pending = try XCTUnwrap(SideSwap(draft,app:app))
        XCTAssertNil(SideSwap(draft,app:"org.example.absent"))
        draft.profiles[1].excluded = true
        XCTAssertNil(SideSwap(draft,app:app))
        XCTAssertFalse(pending.apply(to:&draft))
        draft.profiles[1].excluded = false
        draft.update(.left,app:"*",action:.off)
        XCTAssertFalse(pending.apply(to:&draft))
        let swap = try XCTUnwrap(SideSwap(draft,app:app))
        XCTAssertTrue(swap.apply(to:&draft))
        draft.profiles[1].excluded = true
        XCTAssertTrue(swap.stillApplied(in:draft))
        XCTAssertFalse(swap.undo(in:&draft))
        draft.profiles[1].excluded = false
        draft.update(.right,app:app,action:.tracks)
        let edited = draft
        XCTAssertFalse(swap.stillApplied(in:draft))
        XCTAssertFalse(swap.undo(in:&draft))
        XCTAssertEqual(draft,edited)
        draft.profiles.remove(at:1)
        XCTAssertFalse(swap.undo(in:&draft))
        XCTAssertFalse(swap.apply(to:&draft))
    }
}
