import XCTest
@testable import FlowCore

final class CenterConfigTests:XCTestCase {
    private func center(_ key:Key = .option) -> Config {
        var config = Config()
        config.update(.bottom,app:"*",tuning:.bottomCenter(from:Tuning(key:key,fresh:true,gain:1.4)))
        return config
    }

    private func pair(_ x:Double = 0.5, y:Double = 0.03) -> [Frame] {
        [Frame(1,x,y),Frame(1.04,0,0,count:0),Frame(1.16,x,y),Frame(1.2,0,0,count:0)]
    }

    private func run(_ path:[Frame],_ config:Config,key:Press = .clear,at time:Double = 0.95,
                     app:String = "*",pin:String? = nil) -> [LiveEffect] {
        var router = LiveRouter()
        router.sample(.clear,at:0,button:false)
        router.sample(key,at:time,button:false)
        return path.compactMap { frame in
            let effect = router.receive(frame,config:config,app:app,pinned:pin,current:key)
            if effect != nil { XCTAssertEqual(frame.count,0) }
            return effect
        }
    }

    func testLegacySlidesAndKeyedTurnsStayOptInAcrossStorageAndUndoBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let store = Storage(dir.appendingPathComponent("profiles.json"))
        for legacy in [Tuning(key:nil,fresh:false,gain:0.8),
                       Tuning(key:.control,fresh:false,gain:1.2),
                       Tuning(key:.fn,fresh:true,gain:1.5,inward:true)] {
            var original = Config()
            original.shortcut = true
            original.update(.bottom,app:"*",tuning:legacy)
            let bytes = try JSONEncoder().encode(original)
            XCTAssertFalse(String(decoding:bytes,as:UTF8.self).contains("bottomTapKey"))
            var draft = try JSONDecoder().decode(Config.self,from:bytes)
            XCTAssertEqual(draft,original)
            XCTAssertFalse(draft.tuning(for:.bottom,app:"*").centerTurn)
            let chosen = Tuning.bottomCenter(from:legacy)
            XCTAssertEqual(chosen.gain,legacy.gain)
            XCTAssertEqual(chosen.tapMode.key,legacy.key ?? .option)
            XCTAssertTrue(chosen.tapMode.fresh)
            XCTAssertEqual(Tuning.bottomCenter(from:chosen),chosen)
            draft.update(.bottom,app:"*",tuning:chosen)
            try store.save(draft,previous:original)
            XCTAssertEqual(try Storage.load(store.file),draft)
            XCTAssertEqual(try Storage.load(store.backup),original)
            var portable = draft
            portable.shortcut = false
            XCTAssertEqual(try Storage.reviewImport(store.file),portable)
        }
    }

    func testMalformedCenterModesCannotBecomeLiveRules() throws {
        let valid = center().tuning(for:.bottom,app:"*")
        for edge in Trigger.allCases where edge != .bottom {
            var bad = Config()
            bad.profiles[0].tuning = [edge:valid]
            XCTAssertNotNil(bad.error)
        }
        let encoded = try JSONEncoder().encode(valid)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with:encoded) as? [String:Any])
        for (key,value) in [("fresh",true as Any),("inward",false),("key",Key.option.rawValue),("holdMS",150)] {
            var modified = fields
            modified[key] = value
            let invalid = try JSONDecoder().decode(Tuning.self,from:JSONSerialization.data(withJSONObject:modified))
            var bad = Config()
            bad.update(.bottom,app:"*",tuning:invalid)
            XCTAssertNotNil(bad.error,key)
        }
    }

    func testWidthsKeepTheCenterStripShallowAndSimulatedDirectionsReachable() throws {
        for width in [0.06,0.12,0.20] {
            var config = center()
            config.width = width
            config.excludeCorners = true
            XCTAssertNil(config.error)
            let audit = try XCTUnwrap(ActivationReview.evaluate(config,edge:.bottom,app:"*"))
            XCTAssertEqual(audit.intended,2)
            XCTAssertTrue(audit.conflicts.isEmpty)
            for direction in [true,false] {
                for y in [0.03,0.06,0.061] {
                    let path = [Frame(1,0.5,y),Frame(1.04,0.5,y+0.1),
                                Frame(1.08,direction ? 0.72:0.28,y+0.1),Frame(1.12,0,0,count:0)]
                    XCTAssertEqual(run(path,config),y > 0.06 ? []:[.media(direction ? .next:.previous)])
                }
            }
            XCTAssertEqual(run(pair(y:width*0.9),config,key:.one(.option)),[.media(.toggle)])
        }
    }

    func testStationaryPairRequiresFreshMatchingKeyAndNeverSharesSlide() {
        let config = center(.control)
        for x in [0.2,0.5,0.8] {
            XCTAssertEqual(run(pair(x),config,key:.one(.control)),[.media(.toggle)])
            XCTAssertTrue(run(pair(x),config).isEmpty)
            XCTAssertTrue(run(pair(x),config,key:.one(.option)).isEmpty)
            XCTAssertTrue(run(pair(x),config,key:.one(.control),at:0.1).isEmpty)
            XCTAssertTrue(run(pair(x),config,key:.one(.control),at:0.55).isEmpty)
        }
        let sweep = [Frame(1.16,0.5,0.03),Frame(1.2,0.5,0.12),Frame(1.24,0.73,0.12),Frame(1.28,0,0,count:0)]
        let tapThenSweep = Array(pair().prefix(2)) + sweep
        XCTAssertEqual(run(tapThenSweep,config),[.media(.next)])
        XCTAssertTrue(run(tapThenSweep,config,key:.one(.control)).isEmpty)
        XCTAssertTrue(run(sweep,config,key:.one(.control)).isEmpty)
        var disabled = config
        disabled.update(.media,app:"*",action:.off)
        XCTAssertTrue(run(pair(),disabled,key:.one(.control)).isEmpty)
        XCTAssertEqual(run(sweep,disabled),[.media(.next)])
        disabled = config
        disabled.update(.bottom,app:"*",action:.off)
        XCTAssertTrue(run(sweep,disabled).isEmpty)
        XCTAssertEqual(run(pair(),disabled,key:.one(.control)),[.media(.toggle)])
    }

    func testRepressBetweenTapsOrDuringContactCannotCompleteOldPair() {
        let config = center()
        let key = Press.one(.option)
        for index in 1...3 {
            var router = LiveRouter()
            router.sample(.clear,at:0,button:false)
            router.sample(key,at:0.95,button:false)
            for (i,frame) in pair().enumerated() {
                if i == index {
                    router.sample(.clear,at:frame.time-0.02,button:false)
                    router.sample(key,at:frame.time-0.01,button:false)
                }
                XCTAssertNil(router.receive(frame,config:config,app:"*",current:key))
            }
            router.sample(.clear,at:1.4,button:false)
            router.sample(key,at:1.95,button:false)
            let next = pair().compactMap { f in
                router.receive(Frame(f.time+1,f.x,f.y,count:f.count),config:config,app:"*",current:key)
            }
            XCTAssertEqual(next,[.media(.toggle)])
        }
    }

    func testProfileReviewFollowsEffectiveTapKeyIncludingInheritedAndPinnedRules() throws {
        var source = Config()
        let app = source.profiles[1].id
        let finder = source.profiles[3].id
        source.update(.bottom,app:app,tuning:Tuning(key:.shift,fresh:true,gain:1))
        var draft = source
        draft.update(.bottom,app:"*",tuning:.bottomCenter(from:source.tuning(for:.bottom,app:"*")))
        let inherited = BindingChange(trigger:.media,app:finder,old:source,new:draft)
        XCTAssertTrue(inherited.tuningChanged)
        XCTAssertTrue(inherited.oldTuning.fresh)
        XCTAssertFalse(inherited.newTuning.fresh)
        XCTAssertTrue(BindingChange(trigger:.bottom,app:finder,old:source,new:draft).changed)
        XCTAssertFalse(BindingChange(trigger:.bottom,app:app,old:source,new:draft).changed)
        XCTAssertFalse(BindingChange(trigger:.media,app:app,old:source,new:draft).changed)
        draft.update(.bottom,app:"*",tuning:center(.control).tuning(for:.bottom,app:"*"))
        let tap = BindingChange(trigger:.media,app:finder,old:source,new:draft)
        XCTAssertTrue(tap.tuningChanged)
        XCTAssertEqual(tap.newTuning.key,.control)
        XCTAssertTrue(tap.newTuning.fresh)
        XCTAssertFalse(tap.newTuning.usesTurn)
        XCTAssertEqual(run(pair(),draft,key:.one(.control),app:finder),[.media(.toggle)])
        XCTAssertTrue(run(pair(),draft,key:.one(.control),app:finder,pin:app).isEmpty)
        XCTAssertEqual(run(pair(),draft,key:.one(.shift),app:finder,pin:app),[.media(.toggle)])
        draft.profiles[3].excluded = true
        XCTAssertTrue(run(pair(),draft,key:.one(.shift),app:finder,pin:app).isEmpty)
    }
}
