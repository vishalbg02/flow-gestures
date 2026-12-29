import XCTest
@testable import Flow

final class HardwareInventoryTests:XCTestCase {
    func testBuiltInTrackpadIsUsableBesideOtherDevices() {
        XCTAssertTrue(HardwareInventory("devices=1 builtIn=1\n").usable)
        XCTAssertEqual(HardwareInventory("devices=3 builtIn=1"),.found(3,1))
        for line in ["devices=1 builtIn=2","devices=0 builtIn=0","devices=2 builtIn=2","READY","devices=0 builtIn=-1","devices=1 builtIn=1 F 1"] {
            XCTAssertFalse(HardwareInventory(line).usable)
        }
    }
    func testExternalTrackpadsAreUsableAloneOrBesideTheBuiltInOne() {
        for (line,inventory,summary) in [
            ("devices=1 builtIn=0 external=1",HardwareInventory.found(1,0,external:1),"External trackpad detected"),
            ("devices=3 builtIn=0 external=2",.found(3,0,external:2),"External trackpads detected"),
            ("devices=2 builtIn=1 external=1",.found(2,1,external:1),"Built-in and external trackpads detected")
        ] {
            XCTAssertEqual(HardwareInventory(line),inventory)
            XCTAssertTrue(inventory.usable)
            XCTAssertEqual(inventory.summary,summary)
        }
        // A mouse counts as a device, never as a trackpad.
        XCTAssertEqual(HardwareInventory("devices=1 builtIn=0"),.found(1,0))
        XCTAssertTrue(HardwareInventory.found(1,0).summary.hasPrefix("No trackpad found"))
        XCTAssertFalse(HardwareInventory("devices=3 builtIn=2 external=1").usable)
        XCTAssertFalse(HardwareInventory("devices=9 builtIn=0 external=9").usable)
        for line in ["devices=1 builtIn=1 external=1","devices=1 builtIn=0 external=0","devices=2 builtIn=1 external=-1",
                     "devices=2 builtIn=1 other=1","devices=2 builtIn=1 external=1 F"] {
            XCTAssertEqual(HardwareInventory(line),.failed)
        }
    }
    func testMissingHelper() async {
        let result = await HardwareInventory.check(URL(fileURLWithPath:"/no-such-flow-helper"))
        XCTAssertEqual(result,.missing)
    }
}
