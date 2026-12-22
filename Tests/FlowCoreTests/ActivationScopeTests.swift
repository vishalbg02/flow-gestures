import XCTest
@testable import FlowCore

final class ActivationScopeTests:XCTestCase {
    func testOnlyTargetReceivesCenterTurnWhileTapAndActionsStayIntact() throws {
        var base = Config()
        base.key = .control
        base.sensitivity = 1.5
        let reports = base.profiles.map { GestureAudit($0,config:base) }
        var draft = try XCTUnwrap(GestureAudit.compareDefaults(base,reports:reports,selecting:[.bottom],centerBottom:true)).draft
        let safari = base.profiles[1].id
        let desired = draft.tuning(for:.bottom,app:"*")
        XCTAssertTrue(desired.centerTurn)
        XCTAssertTrue(draft.narrowActivation(.bottom,to:safari,baseline:base))
        var expected = base
        expected.update(.bottom,app:safari,tuning:desired)
        XCTAssertEqual(draft,expected)
        XCTAssertNil(draft.error)
        let restored = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(draft))
        XCTAssertEqual(restored.impacts(comparedTo:base).filter(\.changed).map(\.id),[safari])
        for app in base.profiles.map(\.id) + ["com.example.unknown"] {
            let turn = LiveRoute(.bottom,config:restored,app:app,pinned:nil)
            XCTAssertEqual(turn.tuning.centerTurn,app == safari)
            XCTAssertEqual(turn.tuning.gain,1.5)
            let tap = LiveRoute(.media,config:restored,app:app,pinned:nil)
            XCTAssertEqual(tap.tuning.key,.control)
            XCTAssertTrue(tap.tuning.fresh)
            for trigger in Trigger.allCases {
                XCTAssertEqual(restored.resolve(trigger,app:app),base.resolve(trigger,app:app))
            }
        }
        XCTAssertFalse(draft.narrowActivation(.bottom,to:safari,baseline:base))
    }

    func testMovingActivationPreservesDraftActionsOverridesAndOtherEdits() {
        var base = Config()
        let old = Tuning(key:.fn,fresh:true,gain:0.65)
        base.update(.right,app:"*",tuning:old)
        var draft = base
        let target = base.profiles[1].id
        let desired = Tuning(key:nil,fresh:false,gain:1.25,inward:true)
        draft.update(.right,app:"*",action:.brightness,tuning:desired)
        draft.update(.left,app:"*",tuning:desired)
        draft.update(.right,app:base.profiles[2].id,tuning:old)
        draft.flip = true
        var expected = draft
        expected.update(.right,app:"*",tuning:old)
        expected.update(.right,app:target,tuning:desired)
        XCTAssertTrue(draft.narrowActivation(.right,to:target,baseline:base))
        XCTAssertEqual(draft,expected)
        XCTAssertEqual(draft.resolve(.right,app:target).action,.tools)
        XCTAssertEqual(draft.resolve(.right,app:"*").action,.brightness)
        XCTAssertEqual(draft.tuning(for:.right,app:"*"),old)
        XCTAssertNil(draft.error)
    }

    func testUnavailableTargetsAndInvalidOrGlobalEditsNeverMutateDraft() {
        let base = Config()
        var draft = base
        draft.update(.top,app:"*",tuning:Tuning(key:.fn,fresh:true,gain:1,inward:true))
        draft.profiles[1].excluded = true
        draft.profiles[2].bindings[.top] = .off
        draft.update(.top,app:base.profiles[3].id,tuning:Tuning(key:.shift,fresh:true,gain:1))
        let target = base.profiles[4].id
        let original = draft
        XCTAssertEqual(draft.activationTargets(.top,baseline:base).map(\.id),[target])
        for app in base.profiles.dropLast().map(\.id) + ["unknown"] {
            XCTAssertFalse(draft.narrowActivation(.top,to:app,baseline:base))
        }
        for edge in [Trigger.corner,.media,.shortcut,.bottom,.left,.right] {
            XCTAssertFalse(draft.narrowActivation(edge,to:target,baseline:base))
        }
        XCTAssertEqual(draft,original)
        draft.sensitivity = 1.5
        let global = draft
        XCTAssertFalse(draft.narrowActivation(.top,to:target,baseline:base))
        XCTAssertEqual(draft,global)
        draft = original
        draft.width = 2
        let invalid = draft
        XCTAssertFalse(draft.narrowActivation(.top,to:target,baseline:base))
        XCTAssertEqual(draft,invalid)
    }

    func testRemovingAnExplicitDefaultCanBeRestrictedToOneApp() {
        var base = Config()
        base.update(.left,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        var draft = Config()
        let desired = draft.tuning(for:.left,app:"*")
        let target = base.profiles[3].id
        XCTAssertTrue(draft.narrowActivation(.left,to:target,baseline:base))
        XCTAssertEqual(draft.tuning(for:.left,app:target),desired)
        XCTAssertTrue(draft.tuning(for:.left,app:"*").usesTurn)
        XCTAssertEqual(draft.impacts(comparedTo:base).filter(\.changed).map(\.id),[target])
    }
}
