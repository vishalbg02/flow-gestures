import XCTest
@testable import FlowCore

final class StudioTests: XCTestCase {
    let safari = "com.apple.Safari"

    func testReplayFinishesAtExactStart() {
        for base in [0.0,0.29,0.58,0.68,1] {
            XCTAssertEqual(Studio.replay(0,base:base),base)
            XCTAssertEqual(Studio.replay(1.05,base:base),base > 0.58 ? 0.25:0.9,accuracy:0.00001)
            XCTAssertEqual(Studio.replay(2.10,base:base),base > 0.58 ? 0.88:0.27,accuracy:0.00001)
            XCTAssertEqual(Studio.replay(3.16,base:base),base)
            for i in 0...200 {
                XCTAssertTrue((0...1).contains(Studio.replay(Double(i)/60,base:base)))
            }
        }
    }
    func testAllEdgesAndCenter() {
        XCTAssertEqual(Studio.select(x:0.5,y:0.95,current:.top),.bottom)
        XCTAssertEqual(Studio.select(x:0.5,y:0.04,current:.left),.top)
        XCTAssertEqual(Studio.select(x:0.95,y:0.5,current:.bottom),.right)
        XCTAssertEqual(Studio.select(x:0.02,y:0.45,current:.right),.left)
        XCTAssertEqual(Studio.select(x:0.45,y:0.45,current:.bottom),.bottom)
    }
    func testSensitivityAndBounds() {
        XCTAssertEqual(Studio.projected(0.5,delta:0.084,gain:1),0.6,accuracy:0.0001)
        XCTAssertEqual(Studio.projected(0.5,delta:0.084,gain:2),0.7,accuracy:0.0001)
        XCTAssertEqual(Studio.projected(0.5,delta:1,gain:2),1)
        XCTAssertEqual(Studio.projected(0.5,delta:-1,gain:2),0)
    }
    func testStoredOverridesAndFallback() throws {
        var c = Config()
        let initial = c.tuning(for:.right,app:"*")
        let slide = Tuning(key:nil,fresh:false,gain:1.7)
        c.update(.right,app:safari,action:.zoom,tuning:slide)
        let d = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(c))
        XCTAssertNil(d.error)
        XCTAssertEqual(d.resolve(.right,app:safari).action,.zoom)
        XCTAssertEqual(d.tuning(for:.right,app:safari),slide)
        XCTAssertEqual(d.tuning(for:.left,app:safari),initial)
        XCTAssertEqual(d.tuning(for:.right,app:"*"),initial)
        c.update(.right,app:safari,inherit:true)
        XCTAssertEqual(c.resolve(.right,app:safari).action,.volume)
        XCTAssertEqual(c.tuning(for:.right,app:safari),initial)
        c.update(.right,app:"*",tuning:slide)
        XCTAssertEqual(c.tuning(for:.right,app:safari),slide)
        c.update(.right,app:"*",tuning:Tuning(key:.option,fresh:true,gain:20))
        XCTAssertNotNil(c.error)
    }
    func testReadouts() {
        let config = Config()
        XCTAssertEqual(Studio.readout(config.resolve(.right,app:"*"),level:0.68),"68%")
        XCTAssertEqual(Studio.readout(config.resolve(.bottom,app:"*"),level:0.68),"Next")
        XCTAssertEqual(Studio.readout(config.resolve(.bottom,app:"*"),level:0.68,reverse:true),"Previous")
        XCTAssertEqual(Studio.readout(config.resolve(.right,app:safari),level:1),"Calculator")
        XCTAssertEqual(Studio.readout(Match(.zoom,"test"),level:0.5),"Zoom in")
        XCTAssertEqual(Studio.readout(Match(.off,"test"),level:0.5),"Off")
    }
}
