import XCTest
import AppKit
@testable import Flow

final class PanelPlacementTests:XCTestCase {
    func testPickerKeepsPointerOffLaunchTargetsAcrossDisplaysAndMenuBar() throws {
        let screens = [
            CGRect(x:0,y:80,width:1440,height:792),
            CGRect(x:-1720,y:0,width:1664,height:920),
            CGRect(x:0,y:-906,width:1200,height:840)
        ]
        for visible in screens {
            for height:CGFloat in [240,370,589] {
                let size = CGSize(width:390,height:height)
                for x in [visible.minX,visible.midX,visible.maxX-1] {
                    for y in [visible.minY,visible.midY,visible.maxY-1,visible.maxY+20] {
                        let pointer = CGPoint(x:x,y:y)
                        let p = try XCTUnwrap(PanelPlacement.picker(size:size,at:pointer,visible:visible))
                        let frame = CGRect(origin:p,size:size)
                        XCTAssertTrue(visible.insetBy(dx:8,dy:8).contains(frame))
                        XCTAssertFalse(frame.contains(pointer))
                    }
                }
            }
        }
    }

    func testNarrowDisplayUsesSpaceAboveOrBelowPointer() throws {
        let visible = CGRect(x:-550,y:0,width:540,height:810)
        let size = CGSize(width:390,height:318)
        for y:CGFloat in [90,745] {
            let pointer = CGPoint(x:visible.midX,y:y)
            let origin = try XCTUnwrap(PanelPlacement.picker(size:size,at:pointer,visible:visible))
            let frame = CGRect(origin:origin,size:size)
            XCTAssertFalse(frame.contains(pointer))
            XCTAssertTrue(visible.contains(frame))
        }
    }

    func testLevelPositionRespectsDockAndMenuAndRejectsImpossibleGeometry() throws {
        let frame = CGRect(x:-1200,y:-30,width:1100,height:750)
        let level = CGSize(width:330,height:52)
        let top = try XCTUnwrap(PanelPlacement.level(size:level,position:.top,visible:frame))
        let bottom = try XCTUnwrap(PanelPlacement.level(size:level,position:.bottom,visible:frame))
        XCTAssertEqual(top.x + 165,frame.midX)
        XCTAssertEqual(top.x,bottom.x)
        XCTAssertEqual(top.y + 52,frame.maxY - 38)
        XCTAssertEqual(bottom.y,frame.minY + 38)
        XCTAssertNil(PanelPlacement.level(size:level,position:.top,visible:.zero))
        XCTAssertNil(PanelPlacement.picker(size:level,at:CGPoint(x:CGFloat.nan,y:1),visible:frame))
        XCTAssertNil(PanelPlacement.picker(size:CGSize(width:420,height:900),at:.zero,visible:frame))
        XCTAssertNil(PanelPlacement.picker(size:.zero,at:.zero,visible:frame))
    }
}
