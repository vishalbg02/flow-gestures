import XCTest
@testable import FlowCore

final class LiveSoundCancellationTests: XCTestCase {
    private let key = Press.one(.option)
    private let app = "com.apple.finder"
    private let config = Config()

    func testVolumePreviewIsCancelledByRevocationOrNewApproach() throws {
        for scenario in 0...4 {
            var router = LiveRouter()
            router.sample(.clear,at:0,button:false)
            let start = Frame(1,0.94,0.4)
            let move = Frame(1.03,0.94,0.61)
            let up = Frame(1.08,0,0,count:0)
            for frame in [start,move] {
                XCTAssertNil(router.receive(frame,config:config,app:app,current:key,soundEnabled:true))
            }
            XCTAssertNotNil(router.preview)
            if scenario == 2 {
                XCTAssertNil(router.receive(Frame(1.04,0.94,0.63),config:config,app:app,current:key,soundEnabled:false))
            } else if scenario >= 3 {
                let approaching = try XCTUnwrap(Frame(line:"F 3 1.045 1 8 \(scenario-2) 0.94 0.61 0"))
                XCTAssertNil(router.receive(approaching,config:config,app:app,current:key,soundEnabled:true))
            }
            let output = router.receive(up,config:config,app:app,current:key,soundEnabled:scenario != 1)
            if scenario == 0 {
                guard case .volume = output else { return XCTFail("Expected volume after uninterrupted lift") }
            } else { XCTAssertNil(output) }
            XCTAssertNil(router.preview)
            XCTAssertNil(router.receive(up,config:config,app:app,current:key,soundEnabled:true))
        }
    }

    func testCornerTapPairCannotCrossAnInterruption() {
        for scenario in 0...6 {
            var router = LiveRouter()
            router.sample(.clear,at:0,button:false)
            XCTAssertNil(router.receive(Frame(1,0.94,0.95),config:config,app:app,current:key,soundEnabled:true))
            XCTAssertNil(router.receive(Frame(1.04,0,0,count:0),config:config,app:app,current:key,soundEnabled:true))
            switch scenario {
            case 1: router.sample(.clear,at:1.06,button:false)
            case 2: router.sample(key,at:1.06,button:true)
            case 3: router.interrupt()
            case 4: router.sample(.mixed,at:1.06,button:false)
            default: break
            }
            let pin = scenario == 5 ? "com.apple.Safari" : nil
            let front = scenario == 6 ? "com.apple.Music" : app
            XCTAssertNil(router.receive(Frame(1.18,0.94,0.95),config:config,app:front,pinned:pin,current:key,soundEnabled:true))
            let effect = router.receive(Frame(1.21,0,0,count:0),config:config,app:front,pinned:pin,current:key,soundEnabled:true)
            XCTAssertEqual(effect,scenario == 0 ? .mute : nil)
        }
    }
}
