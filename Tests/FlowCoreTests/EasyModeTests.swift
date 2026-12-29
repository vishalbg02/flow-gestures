import XCTest
@testable import FlowCore

final class EasyModeTests: XCTestCase {
    private func slide(_ edge: Trigger, depth: Double = 0.03, travel: Double = 0.25, at time: Double = 1) -> [Frame] {
        (0...20).map { i in
            let along = 0.5 + travel * Double(i) / 20
            let across = edge == .right || edge == .top ? 1-depth : depth
            return Frame(time+Double(i)*0.015,edge.vertical ? across:along,edge.vertical ? along:across,area:9)
        } + [Frame(time+0.32,0,0,count:0)]
    }

    private func run(_ path: [Frame], _ config: Config, key: Press = .clear, app: String = "*") -> [Trigger] {
        var router = LiveRouter()
        router.sample(.clear,at:0,button:false)
        router.sample(key,at:0.95,button:false)
        return path.compactMap { frame in
            router.receive(frame,config:config,app:app,current:key,soundEnabled:true) == nil ? nil : router.matched
        }
    }

    private func taps(_ y: Double) -> [Frame] {
        [Frame(1,0.5,y),Frame(1.04,0,0,count:0),Frame(1.16,0.5,y),Frame(1.2,0,0,count:0)]
    }

    /// Straight one-finger pointer strokes from every part of the pad.
    private func pointing(_ config: Config) -> (total: Int, hits: Int) {
        let grid = 50
        var total = 0, hits = 0
        for column in 0..<grid {
            for row in 0..<grid {
                let x = (Double(column)+0.5)/Double(grid), y = (Double(row)+0.5)/Double(grid)
                for turn in 0..<16 {
                    let angle = Double(turn) * .pi/8
                    for length in [0.10,0.25,0.45] {
                        let end = (x+cos(angle)*length,y+sin(angle)*length)
                        guard (0...1).contains(end.0), (0...1).contains(end.1) else { continue }
                        let path = (0...12).map { i -> Frame in
                            let t = Double(i)/12
                            return Frame(1+t*0.3,x+(end.0-x)*t,y+(end.1-y)*t,area:9)
                        } + [Frame(1.32,0,0,count:0)]
                        total += 1
                        if !run(path,config).isEmpty { hits += 1 }
                    }
                }
            }
        }
        return (total,hits)
    }

    func testPlainSlidesWorkOnEveryEdgeWithoutAKey() {
        for base in [Config.personal,.factory,Config()] {
            let config = base.settingEasy(true)
            XCTAssertNil(config.error)
            XCTAssertTrue(config.usesEasy)
            for profile in config.profiles {
                for edge in Studio.edges {
                    for travel in [0.25,-0.25] {
                        XCTAssertEqual(run(slide(edge,travel:travel),config,app:profile.id),[edge])
                    }
                    XCTAssertEqual(run(slide(edge,depth:0.06),config,app:profile.id),[edge])
                    XCTAssertEqual(run(slide(edge,depth:0.065),config,app:profile.id),[])
                    XCTAssertEqual(run(slide(edge),config,key:.one(.option),app:profile.id),[])
                }
            }
        }
    }

    func testDoubleTapsKeepTheirKeyAndArea() {
        for base in [Config.personal,.factory,Config()] {
            let config = base.settingEasy(true)
            for depth in [0.03,0.10] {
                XCTAssertEqual(run(taps(depth),config,key:.one(.option)),run(taps(depth),base,key:.one(.option)))
                XCTAssertEqual(run(taps(depth),config,key:.one(.option)),[.media])
                XCTAssertEqual(run(taps(depth),config),[])
            }
            let corner = [Frame(1,0.92,0.92),Frame(1.04,0,0,count:0),Frame(1.16,0.92,0.92),Frame(1.2,0,0,count:0)]
            XCTAssertEqual(run(corner,config,key:.one(.option)),[.corner])
        }
        // A keyless pair stays exactly as wide as it was.
        var bare = Config()
        bare.update(.bottom,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertEqual(run(taps(0.10),bare),[.media])
        XCTAssertEqual(run(taps(0.10),bare.settingEasy(true)),[.media])
    }

    func testTurningOffRestoresEveryEarlierMovement() {
        var custom = Config()
        var hold = Tuning(key:nil,fresh:false,gain:0.8)
        hold.holdMS = 300
        custom.update(.left,app:"*",tuning:hold)
        custom.update(.bottom,app:"*",tuning:.bottomCenter(from:Tuning(key:.control,fresh:true,gain:1.3)))
        custom.update(.right,app:"com.apple.Safari",tuning:Tuning(key:.shift,fresh:true,gain:1.7))
        custom.width = 0.17
        for base in [Config.personal,.factory,Config(),custom] {
            let easy = base.settingEasy(true)
            XCTAssertNotEqual(easy,base)
            XCTAssertEqual(easy.width,base.width)
            XCTAssertEqual(easy.settingEasy(true),easy)
            XCTAssertEqual(easy.settingEasy(false),base)
            XCTAssertEqual(base.settingEasy(false),base)
            XCTAssertEqual(easy.settingEasy(false).settingEasy(true),easy)
        }
        let easy = custom.settingEasy(true)
        XCTAssertEqual(easy.tuning(for:.bottom,app:"*").tapMode.key,.control)
        XCTAssertTrue(easy.tuning(for:.bottom,app:"*").tapMode.fresh)
        XCTAssertTrue(easy.tuning(for:.right,app:"com.apple.Safari").isEasy)
        XCTAssertNil(easy.profiles.first { $0.id == "com.apple.Music" }?.tuning)
    }

    func testLaterEditsSurviveTurningEasyOff() {
        let base = Config.factory
        var draft = base.settingEasy(true)
        draft.width = 0.15
        draft.haptics = true
        draft.update(.top,app:"*",action:.volume)
        var louder = draft.tuning(for:.right,app:"*")
        louder.gain = 1.5
        draft.update(.right,app:"*",tuning:louder)
        let chosen = Tuning(key:.shift,fresh:false,gain:1.2)
        draft.update(.left,app:"*",tuning:chosen)
        draft.profiles.append(Profile("com.example.New","New",draft.profiles[0].tools))
        XCTAssertNil(draft.error)
        var expected = base
        expected.width = 0.15
        expected.haptics = true
        expected.update(.top,app:"*",action:.volume)
        expected.update(.left,app:"*",tuning:chosen)
        expected.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1.5,inward:true))
        expected.profiles.append(Profile("com.example.New","New",draft.profiles[0].tools))
        XCTAssertEqual(draft.settingEasy(false),expected)
        // Switching on again must remember the newer choice, not the first one.
        let again = draft.settingEasy(true)
        XCTAssertTrue(again.tuning(for:.left,app:"*").isEasy)
        XCTAssertEqual(again.settingEasy(false),expected)
        // An app that takes over the easy movement falls back to Default.
        var narrowed = base.settingEasy(true)
        XCTAssertTrue(narrowed.narrowActivation(.right,to:"com.apple.Music",baseline:base))
        XCTAssertEqual(narrowed.settingEasy(false).tuning(for:.right,app:"com.apple.Music"),base.tuning(for:.right,app:"*"))
        // Removing an app also removes its saved movement.
        var removed = Config.factory
        removed.update(.right,app:"com.apple.Safari",tuning:chosen)
        removed = removed.settingEasy(true)
        removed.profiles.removeAll { $0.id == "com.apple.Safari" }
        XCTAssertNil(removed.error)
        XCTAssertFalse(removed.settingEasy(false).usesEasy)
    }

    func testOldFilesLoadAndExportsRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        for base in [Config.personal,Config()] {
            let bytes = try JSONEncoder().encode(base)
            XCTAssertFalse(String(decoding:bytes,as:UTF8.self).contains("easy"))
            XCTAssertEqual(try JSONDecoder().decode(Config.self,from:bytes),base)
            let store = Storage(folder.appendingPathComponent(UUID().uuidString))
            let easy = base.settingEasy(true)
            try store.save(easy,previous:base)
            XCTAssertEqual(try Storage.load(store.file),easy)
            var portable = easy
            portable.shortcut = false
            let imported = try Storage.reviewImport(store.file)
            XCTAssertEqual(imported,portable)
            XCTAssertNil(imported.settingEasy(false).error)
            XCTAssertTrue(easy.globalChanges(comparedTo:base).contains("Easy mode  ·  Off → On"))
        }
    }

    func testMalformedEasyFilesAreRejected() throws {
        let easy = Config.personal.settingEasy(true)
        let bottom = easy.tuning(for:.bottom,app:"*"), side = easy.tuning(for:.right,app:"*")
        for (edge,mode) in [(Trigger.corner,side),(.right,bottom)] {
            var bad = Config.personal
            bad.profiles[0].tuning?[edge] = mode
            XCTAssertNotNil(bad.error)
        }
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(side)) as? [String:Any])
        for (key,value) in [("fresh",true as Any),("inward",true),("key",Key.option.rawValue),("holdMS",150)] {
            var changed = fields
            changed[key] = value
            let mode = try JSONDecoder().decode(Tuning.self,from:JSONSerialization.data(withJSONObject:changed))
            var bad = Config.personal
            bad.profiles[0].tuning?[.right] = mode
            XCTAssertNotNil(bad.error,key)
        }
        // The saved way back is checked as strictly as the active rules.
        for before in [side,Tuning(key:nil,fresh:false,gain:9),Tuning(key:.option,fresh:false,gain:1,inward:true)] {
            var bad = easy
            bad.easy = EasyMode(saved:[EasyMode.Saved(app:"*",edge:.right,before:before,gain:1)])
            XCTAssertNotNil(bad.error)
        }
        var twice = easy
        twice.easy = EasyMode(saved:easy.easy!.saved + easy.easy!.saved)
        XCTAssertNotNil(twice.error)
        // Without a record there is still a safe way back.
        var lost = easy
        lost.easy = nil
        XCTAssertNil(lost.error)
        XCTAssertEqual(lost.settingEasy(false).tuning(for:.top,app:"*"),Config.factory.tuning(for:.top,app:"*"))
    }

    /// Easy trades accidental starts for simplicity. Keep the size of that trade visible.
    func testModeledPointingCollisionsAreMeasured() {
        let precise = Config.personal, easy = precise.settingEasy(true)
        var wide = precise
        for edge in Studio.edges { wide.update(edge,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1)) }
        let audits = [precise,easy,wide].map { GestureAudit($0.profiles[0],config:$0) }
        let models = [precise,easy,wide].map(pointing)
        XCTAssertEqual(audits.map(\.matched),audits.map(\.intended))
        XCTAssertEqual(audits.map(\.ordinary),[34,34,34])
        // The audit points along the edge itself. No strip width can avoid that one.
        XCTAssertEqual(audits.map(\.collisions),[0,4,4])
        for row in audits[1].rows { XCTAssertEqual(row.collisions,row.id.doubleTap ? [] : ["Point without a key"]) }
        // Strokes from anywhere on the pad: none, 1.8% and 3.4%.
        XCTAssertEqual(models.map(\.total),[82_484,82_484,82_484])
        XCTAssertEqual(models[0].hits,0)
        XCTAssertEqual(Double(models[1].hits)/82_484,0.0177,accuracy:0.0005)
        XCTAssertEqual(Double(models[2].hits)/82_484,0.0340,accuracy:0.0005)
    }

    func testRepeatedSlidesRecoverFromEveryInterruption() {
        let easy = Config.factory.settingEasy(true)
        var audit = SequenceAudit()
        for profile in easy.profiles { audit.check(profile,config:easy) }
        XCTAssertEqual(audit.issues,[])
        XCTAssertEqual(audit.matched,audit.expected)
        XCTAssertEqual(audit.blocked,audit.interruptions)
        XCTAssertGreaterThan(audit.expected,0)
    }

    func testZonesDescribeTheNarrowStart() {
        let zones = PhysicalZones(Config.personal.settingEasy(true),app:"*")
        XCTAssertEqual(zones.start(x:0.97,y:0.5)?.slide,true)
        XCTAssertEqual(zones.start(x:0.92,y:0.5)?.slide,false)
        XCTAssertEqual(zones.start(x:0.5,y:0.10),.init(owner:.bottom,slide:false,tap:.media))
    }

    func testPresetsFollowEasyModeAndKeepTheirOwnMovements() {
        let easy = Config.factory.settingEasy(true)
        for preset in ProfilePreset.allCases {
            let draft = preset.draft(in:easy)
            XCTAssertNil(draft.error)
            for edge in Studio.edges { XCTAssertTrue(draft.tuning(for:edge,app:preset.apps[0].target).isEasy) }
            XCTAssertEqual(draft.settingEasy(false),preset.draft(in:Config.factory))
        }
    }
}
