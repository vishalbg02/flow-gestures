import XCTest
@testable import FlowCore

final class PrecisionTests: XCTestCase {
    func testFineSlidesByEdgeModifierAndAssignment() {
        for edge in Studio.edges {
            let start: Frame, slide: Frame
            switch edge {
            case .left,.right:
                let x = edge == .left ? 0.05 : 0.95
                start = Frame(1,x,0.35)
                slide = Frame(1.04,x,0.55)
            default:
                let y = edge == .bottom ? 0.05 : 0.95
                start = Frame(1,0.35,y)
                slide = Frame(1.04,0.55,y)
            }
            for key in Key.allCases {
                for action in edge.choices {
                    for enabled in [true,false] {
                        var c = Config()
                        c.precisionChord = enabled
                        c.update(edge,app:"*",action:action,tuning:Tuning(key:key,fresh:true,gain:1))
                        let shouldMatch = enabled && [.option,.shift].contains(key) && [.volume,.brightness].contains(action)
                        var r = LiveRouter()
                        r.sample(.clear,at:0.5,button:false)
                        r.sample(.precision,at:0.95,button:false)
                        for frame in [start,slide] {
                            XCTAssertNil(r.receive(frame,config:c,app:"*",current:.precision,soundEnabled:true))
                        }
                        XCTAssertEqual(r.preview != nil,shouldMatch)
                        let result = r.receive(Frame(1.08,0,0,count:0),config:c,app:"*",current:.precision,soundEnabled:true)
                        XCTAssertEqual(result != nil,shouldMatch)
                        XCTAssertEqual(r.precise,shouldMatch)
                        XCTAssertEqual(r.matched,shouldMatch ? edge : nil)
                    }
                }
            }
        }
    }

    func testFineAdjustmentCannotDispatchBottomTapActions() {
        let taps = [Frame(1,0.5,0.04), Frame(1.04,0,0,count:0),
                    Frame(1.17,0.5,0.04), Frame(1.21,0,0,count:0)]
        for level in [Action.volume,.brightness] {
            for tap in [Action.play,.tools,.mute] {
                for key in [Key.option,.shift] {
                    for chord in [true,false] {
                        var c = Config()
                        c.precisionChord = true
                        c.update(.bottom,app:"*",action:level,tuning:Tuning(key:key,fresh:true,gain:1))
                        c.update(.media,app:"*",action:tap)
                        let press = chord ? Press.precision : .one(key)
                        var r = LiveRouter()
                        r.sample(.clear,at:0,button:false)
                        r.sample(press,at:0.92,button:false)
                        let effects = taps.compactMap { r.receive($0,config:c,app:"*",current:press,soundEnabled:true) }
                        XCTAssertEqual(effects.count,chord ? 0 : 1)
                        XCTAssertEqual(r.matched,chord ? nil : .media)
                    }
                }
            }
        }
    }
}
