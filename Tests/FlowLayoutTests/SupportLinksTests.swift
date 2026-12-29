import XCTest
@testable import Flow

final class SupportLinksTests: XCTestCase {
    func testProjectAndIssueFormsUseOnlyFixedGitHubLinks() throws {
        XCTAssertEqual(SupportLinks.repo.absoluteString, "https://github.com/vishalbg02/flow-gestures")
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        for (url,form) in [(SupportLinks.bug,"bug"),(SupportLinks.feature,"feature"),(SupportLinks.feedback,"feedback")] {
            XCTAssertEqual(url.absoluteString,SupportLinks.repo.absoluteString + "/issues/new?template=\(form).yml")
            // Issue templates live only in the Git checkout, not the source archive.
            guard FileManager.default.fileExists(atPath:root.appendingPathComponent(".git").path) else { continue }
            let file = root.appendingPathComponent(".github/ISSUE_TEMPLATE/\(form).yml")
            let content = try String(contentsOf:file,encoding:.utf8)
            XCTAssertTrue(content.contains("may become public"))
            XCTAssertTrue(content.contains("required: true"))
        }
    }
}
