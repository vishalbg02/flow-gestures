import XCTest
@testable import FlowCore

final class CommandTests: XCTestCase {
    private let safari = "com.apple.Safari"
    private let k = KeyStroke(40,[.command]), j = KeyStroke(38,[.command,.shift])

    private func effect(_ trigger: Trigger, _ config: Config, _ delta: Double) -> LiveEffect? {
        LiveRoute(trigger,config:config,app:"*",pinned:nil).effect(delta:delta,config:config)
    }

    func testEveryNewActionInBothDirections() {
        let sides: [(Action,LiveEffect,LiveEffect)] = [
            (.seek,.media(.ahead),.media(.back)),(.apps,.app(true),.app(false)),
            (.desktops,.desktop(true),.desktop(false)),(.window,.window(.fill),.window(.restore)),
            (.zoom,.keys(LiveEffect.zoomIn),.keys(LiveEffect.zoomOut))
        ]
        for (action,forward,backward) in sides {
            var config = Config()
            config.update(.right,app:"*",action:action)
            XCTAssertEqual(effect(.right,config,0.4),forward)
            XCTAssertEqual(effect(.right,config,-0.4),backward)
            XCTAssertNil(effect(.right,config,0.01))
            config.reverse = true
            XCTAssertEqual(effect(.right,config,0.4),action == .seek ? backward : forward)
        }
        var config = Config()
        config.update(.top,app:"*",action:.window)
        XCTAssertEqual(effect(.top,config,0.4),.window(.right))
        XCTAssertEqual(effect(.top,config,-0.4),.window(.left))
        config.update(.corner,app:"*",action:.mic)
        XCTAssertEqual(effect(.corner,config,0),.microphone)
        config.update(.left,app:"*",action:.keylight)
        for action in [Action.keylight,.micLevel,.warmth] {
            config.update(.left,app:"*",action:action)
            XCTAssertTrue(action.isLevel && action.isDial)
            guard case .dial(action,let up)? = effect(.left,config,0.4), case .dial(action,let down)? = effect(.left,config,-0.4) else { return XCTFail() }
            XCTAssertGreaterThan(up,0); XCTAssertEqual(up,-down)
        }
        config.update(.left,app:"*",action:.tabs)
        XCTAssertEqual(effect(.left,config,0.4)?.title,"Next tab"); XCTAssertEqual(effect(.left,config,-0.4)?.title,"Previous tab")
        config.update(.left,app:"*",action:.history)
        XCTAssertEqual(effect(.left,config,0.4),.system(.redo)); XCTAssertEqual(effect(.left,config,-0.4),.system(.undo))
    }

    func testKeysAndShortcutsNeedSetup() {
        var config = Config()
        config.update(.right,app:"*",action:.keys)
        XCTAssertFalse(LiveRoute(.right,config:config,app:"*",pinned:nil).supported)
        XCTAssertNil(effect(.right,config,0.4))
        XCTAssertEqual(config.resolve(.right,app:"*").title,"Press keys · Not set up")
        config.update(.right,app:"*",detail:ActionDetail(forward:k))
        XCTAssertEqual(effect(.right,config,-0.4),.keys(k))
        config.update(.right,app:"*",detail:ActionDetail(forward:k,backward:j))
        XCTAssertEqual(effect(.right,config,0.4),.keys(k))
        XCTAssertEqual(effect(.right,config,-0.4),.keys(j))
        let match = config.resolve(.right,app:"*")
        XCTAssertEqual(Studio.readout(match,level:1),k.caption)
        XCTAssertEqual(Studio.readout(match,level:0),j.caption)
        config.update(.media,app:"*",action:.shortcut,detail:ActionDetail(shortcut:"Focus"))
        XCTAssertEqual(effect(.media,config,0),.shortcut("Focus"))
        XCTAssertNil(config.error)
    }

    func testOlderFilesLoadAndDetailsRoundTrip() throws {
        let old = try JSONEncoder().encode(Config())
        XCTAssertFalse(String(decoding:old,as:UTF8.self).contains("details"))
        XCTAssertEqual(try JSONDecoder().decode(Config.self,from:old),Config())
        var config = Config()
        config.update(.right,app:"*",action:.keys,detail:ActionDetail(forward:k,backward:j))
        config.update(.corner,app:safari,action:.shortcut,detail:ActionDetail(shortcut:"Focus"))
        XCTAssertEqual(try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(config)),config)
    }

    func testInvalidDetailsAreRejected() {
        let bad = [ActionDetail(forward:KeyStroke(55)),ActionDetail(forward:KeyStroke(57)),ActionDetail(forward:KeyStroke(200)),
                   ActionDetail(backward:k),ActionDetail(shortcut:""),ActionDetail(shortcut:" Focus"),
                   ActionDetail(shortcut:String(repeating:"a",count:61)),ActionDetail(forward:k,shortcut:"Harmless")]
        for detail in bad {
            var config = Config()
            config.setDetail(detail,for:.right,app:"*")
            XCTAssertNotNil(config.error)
        }
        var config = Config()
        config.setDetail(ActionDetail(forward:k),for:.shortcut,app:"*")
        XCTAssertNotNil(config.error)
    }

    func testDetailFollowsTheProfileThatOwnsTheAction() {
        var config = Config()
        config.update(.left,app:"*",action:.keys,detail:ActionDetail(forward:k))
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,k)
        // A detail without a local action has no effect.
        config.setDetail(ActionDetail(forward:j),for:.left,app:safari)
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,k)
        config.setDetail(nil,for:.left,app:safari)
        // Making the same action local keeps its keys until they are edited.
        config.assign(.keys,to:.left,app:safari)
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,k)
        config.update(.left,app:safari,action:.keys,detail:ActionDetail(forward:j))
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,j)
        XCTAssertEqual(config.resolve(.left,app:"*").detail?.forward,k)
        config.assign(nil,to:.left,app:safari)
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,k)
        XCTAssertNil(config.profiles.first { $0.id == safari }?.details)
    }

    func testChangingOrResettingAnActionClearsItsDetail() {
        var config = Config()
        config.update(.left,app:safari,action:.keys,detail:ActionDetail(forward:k))
        config.update(.left,app:safari,action:.shortcut)
        XCTAssertNil(config.resolve(.left,app:safari).detail)
        config.update(.left,app:safari,action:.keys,detail:ActionDetail(forward:k))
        config.update(.left,app:safari,action:.keys)
        XCTAssertEqual(config.resolve(.left,app:safari).detail?.forward,k)
        config.update(.left,app:safari,inherit:true)
        XCTAssertNil(config.profiles.first { $0.id == safari }?.details)
        config.update(.left,app:"*",action:.keys,detail:ActionDetail(forward:k))
        config.assign(.off,to:.left,app:"*")
        XCTAssertNil(config.profiles[0].details)
    }

    func testSideSwapMovesAndRestoresDetails() throws {
        var config = Config()
        config.update(.left,app:"*",action:.keys,detail:ActionDetail(forward:k))
        config.update(.right,app:"*",action:.keys,detail:ActionDetail(forward:j))
        let original = config
        let swap = try XCTUnwrap(SideSwap(config,app:"*"))
        XCTAssertTrue(swap.apply(to:&config))
        XCTAssertEqual(config.resolve(.left,app:"*").detail?.forward,j)
        XCTAssertEqual(config.resolve(.right,app:"*").detail?.forward,k)
        XCTAssertTrue(swap.undo(in:&config))
        XCTAssertEqual(config,original)
    }

    func testReviewListsImportedKeysAndReactivatedDetails() {
        let base = Config()
        var config = base
        config.update(.right,app:"*",action:.keys,detail:ActionDetail(forward:k))
        config.update(.corner,app:safari,action:.shortcut,detail:ActionDetail(shortcut:"Focus"))
        let added = config.addedShortcuts(comparedTo:base)
        XCTAssertEqual(added,["Default  ·  Right edge  ·  Press " + k.caption,"Safari  ·  Top-right double tap  ·  Focus"])
        XCTAssertTrue(config.addedShortcuts(comparedTo:config).isEmpty)
        // The keys are the same, but the saved rule never pressed them.
        var dormant = config
        dormant.profiles[0].bindings[.right] = .volume
        XCTAssertEqual(config.addedShortcuts(comparedTo:dormant).count,1)
    }

    func testRenamedActionKeepsItsSavedName() throws {
        XCTAssertEqual(String(decoding:try JSONEncoder().encode([Action.keylight]),as:UTF8.self),"[\"Keyboard light\"]")
        let read = try JSONDecoder().decode([Action].self,from:Data(#"["Keyboard light","Keyboard brightness","Volume"]"#.utf8))
        XCTAssertEqual(read,[.keylight,.keylight,.volume])
        XCTAssertThrowsError(try JSONDecoder().decode([Action].self,from:Data(#"["Nothing"]"#.utf8)))
    }

    func testMenusOfferEveryChoiceOnce() {
        for trigger in Trigger.allCases {
            let grouped = trigger.groups.flatMap(\.actions)
            XCTAssertEqual(grouped.count,trigger.choices.count)
            XCTAssertEqual(Set(grouped),Set(trigger.choices))
            XCTAssertEqual(grouped.last,.off)
        }
    }
}
