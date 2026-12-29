import XCTest
@testable import Flow

final class OneCopyTests: XCTestCase {
    func testOnlyEarlierCopiesAreReplaced() {
        let start = Date(timeIntervalSince1970:1000)
        let own = OneCopy.Copy(pid:20,opened:start)
        let copies = [own,.init(pid:30,opened:start.addingTimeInterval(-60)),.init(pid:10,opened:start.addingTimeInterval(1))]
        XCTAssertEqual(OneCopy.older(than:own,among:copies),[30])
        XCTAssertEqual(OneCopy.older(than:own,among:[own]),[])
    }

    func testCopiesThatStartTogetherNeverCloseEachOther() {
        for opened in [Date(timeIntervalSince1970:5),nil] {
            let a = OneCopy.Copy(pid:1,opened:opened), b = OneCopy.Copy(pid:2,opened:opened)
            let closed = OneCopy.older(than:a,among:[a,b]) + OneCopy.older(than:b,among:[a,b])
            XCTAssertLessThanOrEqual(Set(closed).count,1)
        }
    }
}
