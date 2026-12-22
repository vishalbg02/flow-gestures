import Foundation
import Security
import XCTest
@testable import Flow

final class UpdateTests: XCTestCase {
    private typealias Check = LocalUpdateCheck
    private let installed = Check.Identity(identifier:"local.flow.studio",build:"7",team:"AB12345678")

    func testLaunchRequiresOptInAndCurrentSelectionWhileManualChecksRemainAvailable() {
        let path = "/tmp/FLOW.app"
        XCTAssertFalse(Check.canCheck(path,selected:path,automatic:true,optedIn:false))
        XCTAssertTrue(Check.canCheck(path,selected:path,automatic:true,optedIn:true))
        XCTAssertTrue(Check.canCheck(path,selected:path,automatic:false,optedIn:false))
        for automatic in [false,true] {
            XCTAssertFalse(Check.canCheck(path,selected:nil,automatic:automatic,optedIn:true))
            XCTAssertFalse(Check.canCheck(path,selected:"/tmp/New.app",automatic:automatic,optedIn:true))
            XCTAssertFalse(Check.canCheck("",selected:"",automatic:automatic,optedIn:true))
        }
    }

    func testHomebrewInstructionsRequireTheFormulaLayoutAndCannotConferTrust() {
        let brew = SourceMaintenance(bundle:URL(fileURLWithPath:"/opt/homebrew/Cellar/flow-macos-source/0.5.8/libexec/FLOW.app"))
        XCTAssertTrue(brew.homebrew)
        XCTAssertTrue(brew.update.contains("brew upgrade flow-macos-source"))
        XCTAssertTrue(brew.remove.contains("brew uninstall flow-macos-source"))
        for path in ["/Applications/FLOW.app","/Cellar/another/1/libexec/FLOW.app",
                     "/Cellar/flow-macos-source/1/FLOW.app","/Cellar/flow-macos-source/1/libexec/Test.app"] {
            let direct = SourceMaintenance(bundle:URL(fileURLWithPath:path))
            XCTAssertFalse(direct.homebrew)
            XCTAssertTrue(direct.update.contains("Scripts/build.sh"))
            XCTAssertFalse(direct.remove.contains("brew uninstall"))
        }
        let local = Check.Identity(identifier:installed.identifier,build:"1",team:nil)
        XCTAssertEqual(Check.compare(local,installed),.noPublisher)
    }

    func testNewerBuildRequiresSeparateTrustConfirmation() {
        let newer = Check.Identity(identifier:installed.identifier,build:"8",team:installed.team)
        XCTAssertEqual(Check.compare(installed,newer),.newer("8"))
        var checks = 0
        let offline = Check.assess(installed,newer) { checks += 1; return false }
        XCTAssertEqual(offline,.unconfirmed)
        XCTAssertTrue(offline.message.contains("Keep your installed copy"))
        let verified = Check.assess(installed,newer) { checks += 1; return true }
        XCTAssertEqual(verified,.verified("8"))
        XCTAssertTrue(verified.message.contains("Nothing was installed"))
        XCTAssertEqual(checks,2)
    }

    func testMismatchesStopBeforeNotarizationAndNeverOfferUpdate() {
        let cases: [(Check.Identity,Check.Outcome)] = [
            (.init(identifier:"different",build:"8",team:installed.team),.wrongApp),
            (.init(identifier:installed.identifier,build:"8",team:"OTHER"),.differentPublisher),
            (.init(identifier:installed.identifier,build:"8",team:nil),.differentPublisher),
            (.init(identifier:installed.identifier,build:"8beta",team:installed.team),.badVersion),
            (.init(identifier:installed.identifier,build:"6",team:installed.team),.older),
            (installed,.current)
        ]
        for (other,expected) in cases {
            XCTAssertEqual(Check.assess(installed,other) {
                XCTFail("A non-update reached notarization")
                return true
            },expected)
        }
        let local = Check.Identity(identifier:installed.identifier,build:"1",team:nil)
        XCTAssertEqual(Check.assess(local,installed) { XCTFail("Missing publisher"); return true },.noPublisher)
    }

    func testLocalRequirementCompilesAndFailsClosedOnInvalidInput() {
        let policy = "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"AB12345678\""
        XCTAssertNotNil(Check.notarizedRequirement(policy))
        XCTAssertNil(Check.notarizedRequirement("("))
        XCTAssertTrue(Check.checkFlags.contains(.noNetworkAccess))
        XCTAssertNotEqual(Check.checkFlags.rawValue & kSecCSCheckAllArchitectures,0)
        XCTAssertNotEqual(Check.checkFlags.rawValue & kSecCSCheckNestedCode,0)
        XCTAssertNotEqual(Check.checkFlags.rawValue & kSecCSStrictValidate,0)
    }

    func testUnavailableLocalFileAndRemoteURLAreDistinct() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".app")
        XCTAssertEqual(Check.verify(path,installed:path),.missingFile)
        XCTAssertEqual(Check.verify(try XCTUnwrap(URL(string:"https://example.invalid/FLOW.app")),installed:path),.invalid)
        XCTAssertEqual(Check.verify(try XCTUnwrap(URL(string:"file://example.invalid/FLOW.app")),installed:path),.invalid)
    }
}
