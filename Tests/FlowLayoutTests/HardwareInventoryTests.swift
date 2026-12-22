import XCTest
@testable import Flow

final class HardwareInventoryTests:XCTestCase {
    func testOnlyOneBuiltInDeviceIsUsable() {
        XCTAssertTrue(HardwareInventory("devices=1 builtIn=1\n").usable)
        XCTAssertEqual(HardwareInventory("devices=3 builtIn=1"),.found(3,1))
        for line in ["devices=1 builtIn=2","devices=0 builtIn=0","devices=2 builtIn=2","READY","devices=0 builtIn=-1","devices=1 builtIn=1 F 1"] {
            XCTAssertFalse(HardwareInventory(line).usable)
        }
    }
    func testMissingHelper() async {
        let result = await HardwareInventory.check(URL(fileURLWithPath:"/no-such-flow-helper"))
        XCTAssertEqual(result,.missing)
    }
}
