import XCTest
@testable import FlowCore

final class EverydayMonitorTests: XCTestCase {
    private let app = "org.example.Editor"
    private let rightTurn = Tuning(key:nil,fresh:false,gain:1,inward:true)

    private func send(_ monitor:inout EverydayMonitor, _ frame:Frame, in context:String? = nil,
                      key:Press = .clear, button:Bool = false) {
        monitor.receive(frame,app:context ?? app,key:key,button:button,elapsed:frame.time)
    }

    private func stroke(_ monitor:inout EverydayMonitor, config:Config, edge:Trigger, time:Double,
                        in context:String? = nil, key:Press = .clear) {
        for f in Movement.turn.frames(edge:edge,up:true,config:config) {
            send(&monitor,Frame(time+f.time,f.x,f.y),in:context,key:key)
        }
        send(&monitor,Frame(time+0.82,0,0,count:0),in:context,key:key)
    }

    func testRecommendedTurnsFindRealProposalsOncePerLiftAndUseActualAppBindings() throws {
        let initial = Config()
        let reports = initial.profiles.map { GestureAudit($0,config:initial) }
        let c = try XCTUnwrap(GestureAudit.compareDefaults(initial,reports:reports)).draft
        var monitor = EverydayMonitor(config:c)
        // A volume slide would preview on multiple frames, but is one episode.
        for f in Movement.turn.frames(edge:.right,up:true,config:c) {
            send(&monitor,f)
            XCTAssertEqual(monitor.counts.matches,0)
        }
        XCTAssertEqual(monitor.counts.previews,1)
        send(&monitor,Frame(0.82,0,0,count:0))
        send(&monitor,Frame(0.83,0,0,count:0))
        XCTAssertEqual(monitor.counts.proposals,["Right edge":1])
        stroke(&monitor,config:c,edge:.right,time:1,in:"com.apple.Safari")
        XCTAssertEqual(monitor.counts.previews,1) // Safari maps this to Quick Tools.
        stroke(&monitor,config:c,edge:.left,time:60)
        XCTAssertEqual(monitor.counts.previews,2)
        stroke(&monitor,config:c,edge:.bottom,time:61) // No fresh key.
        monitor.sample(.one(.option),at:61.95,button:false)
        stroke(&monitor,config:c,edge:.bottom,time:62,key:.one(.option))
        XCTAssertEqual(monitor.counts.proposals,["Right edge":2,"Left edge":1,"Bottom edge":1])
        XCTAssertEqual(monitor.counts.starts,["Right edge":2,"Left edge":1,"Bottom edge":2])
        XCTAssertEqual(monitor.counts.episodes,5)
        XCTAssertEqual(monitor.counts.activeMinutes,2)
        XCTAssertEqual(monitor.counts.matches,4)

        let data = try JSONEncoder().encode(monitor.counts)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        XCTAssertEqual(Set(object.keys),["episodes","multi","activeMinutes","starts","proposals","previews"])
        XCTAssertEqual(try JSONDecoder().decode(EverydayCounts.self,from:data),monitor.counts)
        for privateValue in [app,"Safari","Option","Quick Tools","Volume","https://"] {
            XCTAssertFalse(String(decoding:data,as:UTF8.self).contains(privateValue))
        }
    }

    func testMultiAndMinutesAreCountedByEpisodeWithoutRearming() {
        var c = Config()
        c.update(.right,app:"*",tuning:rightTurn)
        var monitor = EverydayMonitor(config:c)
        for (i,count) in [2,3,1,2,1,0,0].enumerated() {
            send(&monitor,Frame(59.98+Double(i)*0.01,0.98,0.5,count:count))
        }
        XCTAssertEqual(monitor.counts.episodes,1)
        XCTAssertEqual(monitor.counts.multi,1)
        XCTAssertEqual(monitor.counts.activeMinutes,2)
        XCTAssertTrue(monitor.counts.starts.isEmpty)
        stroke(&monitor,config:c,edge:.right,time:180)
        XCTAssertEqual(monitor.counts.matches,1)
        XCTAssertEqual(monitor.counts.activeMinutes,3)
        XCTAssertEqual(monitor.counts.episodes,2)
    }

    func testExclusionsDisabledEdgesAndAppChangesCannotCommitAnAction() {
        var c = Config()
        c.update(.right,app:"*",tuning:rightTurn)
        c.profiles[1].excluded = true
        c.update(.right,app:c.profiles[2].id,action:.off)
        var monitor = EverydayMonitor(config:c)
        for context in ["", "com.apple.loginwindow", c.profiles[1].id] {
            stroke(&monitor,config:c,edge:.right,time:0,in:context)
        }
        XCTAssertEqual(monitor.counts,EverydayCounts())
        stroke(&monitor,config:c,edge:.right,time:1,in:c.profiles[2].id)
        XCTAssertEqual(monitor.counts.matches,0)
        send(&monitor,Frame(2,0.97,0.5))
        stroke(&monitor,config:c,edge:.right,time:2.01,in:"org.example.Other")
        XCTAssertEqual(monitor.counts.episodes,2)
        XCTAssertEqual(monitor.counts.matches,0)
        stroke(&monitor,config:c,edge:.right,time:3)
        XCTAssertEqual(monitor.counts.matches,1)
    }

    func testLateInputFaultsPreservePreviewCountAndDiscardRelease() {
        var c = Config()
        c.update(.right,app:"*",tuning:rightTurn)
        var monitor = EverydayMonitor(config:c)
        for i in 0..<6 {
            let time = Double(i)
            for f in Movement.turn.frames(edge:.right,up:true,config:c) {
                send(&monitor,Frame(time+f.time,f.x,f.y))
            }
            let lift = Frame(time+0.84,0,0,count:0)
            switch i {
            case 0: monitor.sample(.clear,at:time+0.81,button:true)
            case 1: monitor.sample(.one(.option),at:time+0.81,button:false)
            case 2: monitor.interrupt()
            case 3: send(&monitor,Frame(time+0.81,0.88,0.7,count:2))
            case 4: send(&monitor,lift,in:"org.example.Other")
            default: send(&monitor,Frame(time+0.96,0,0,count:0))
            }
            if i < 4 { send(&monitor,lift) }
        }
        XCTAssertEqual(monitor.counts.episodes,6)
        XCTAssertEqual(monitor.counts.previews,6)
        XCTAssertEqual(monitor.counts.multi,1)
        XCTAssertEqual(monitor.counts.matches,0)
        stroke(&monitor,config:c,edge:.right,time:6)
        XCTAssertEqual(monitor.counts.matches,1)
    }

    func testPendingTapsDoNotCrossAnInterruptionOrAppBoundary() {
        var monitor = EverydayMonitor(config:Config())
        let key = Press.one(.option)
        func fresh(_ time:Double) {
            monitor.sample(.clear,at:time-0.03,button:false)
            monitor.sample(key,at:time-0.01,button:false)
        }
        func tap(_ time:Double,_ context:String) {
            send(&monitor,Frame(time,0.5,0.03),in:context,key:key)
            send(&monitor,Frame(time+0.04,0,0,count:0),in:context,key:key)
        }
        fresh(1)
        tap(1,app)
        monitor.interrupt()
        fresh(1.1)
        tap(1.1,app)
        tap(1.2,"org.example.Other")
        XCTAssertEqual(monitor.counts.matches,0)
        monitor.interrupt()
        fresh(2)
        tap(2,app)
        tap(2.15,app)
        XCTAssertEqual(monitor.counts.proposals,["Bottom double tap":1])
        XCTAssertEqual(monitor.counts.starts,["Bottom edge":5])
    }
}
