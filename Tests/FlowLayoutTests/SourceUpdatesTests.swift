import SwiftUI
import XCTest
import CryptoKit
@testable import Flow

final class SourceUpdatesTests:XCTestCase {
    private let sample = Data(repeating:42,count:140001)
    private func fixture(_ version:String = "0.10.0", adjust:(inout [String:Any],inout [String:Any]) -> Void = { _,_ in }) throws -> Data {
        let name = "FLOW-\(version)-source-abcdef123456.tar.gz"
        let sha = SHA256.hash(data:sample).map { String(format:"%02x",$0) }.joined()
        var asset:[String:Any] = ["state":"uploaded","name":name,"size":sample.count,"digest":"sha256:"+sha,
            "browser_download_url":SourceRelease.repo+"/releases/download/v\(version)/"+name]
        var release:[String:Any] = ["tag_name":"v"+version,"html_url":SourceRelease.repo+"/releases/tag/v"+version,
            "draft":false,"prerelease":false]
        adjust(&release,&asset)
        if release["assets"] == nil { release["assets"] = [asset] }
        return try JSONSerialization.data(withJSONObject:release)
    }

    private func review(_ data:Data) -> SourceRelease.Result {
        SourceRelease.assess(status:200,data:data,installed:"0.9.2")
    }

    func testOnlyStableCanonicalReleaseWithUnambiguousArchiveIsOffered() throws {
        guard case .newer(let release) = review(try fixture()) else { return XCTFail("Missing release") }
        XCTAssertEqual(release.page.absoluteString,SourceRelease.repo+"/releases/tag/v0.10.0")
        for version in ["0.9.2","0.9.1","0.8.100"] { XCTAssertEqual(review(try fixture(version)),.current) }
        for version in ["0.10","1.0.0-rc1","01.2.3","0.1.2.3","1.2.3/../../x","v0.1.2","0.0.0?"] {
            XCTAssertEqual(review(try fixture(version)),.invalid)
        }
        for (key,value) in ["draft":true,"prerelease":true,"html_url":"https://example.org"] as [String:Any] {
            XCTAssertEqual(review(try fixture { r,_ in r[key] = value }),.invalid)
        }
        for (key,value) in ["digest":"sha256:bad","state":"open","size":0,"name":"../abc.tar.gz",
                             "browser_download_url":"https://example.org/source.tar.gz"] as [String:Any] {
            XCTAssertEqual(review(try fixture { _,a in a[key] = value }),.invalid)
        }
        XCTAssertEqual(review(try fixture { r,a in r["assets"] = [a,a] }),.invalid)
        XCTAssertEqual(review(try fixture { _,a in a.removeValue(forKey:"digest") }),.invalid)
        XCTAssertEqual(review(Data(repeating:0,count:SourceRelease.maximum+1)),.invalid)
        XCTAssertEqual(review(Data()),.invalid)
    }

    func testTransientErrorsAndPrivateReleaseStatusAreNeverUpToDate() {
        for (status,result) in [(404,SourceRelease.Result.unavailable),(403,.limited),(429,.limited),(500,.offline)] {
            XCTAssertEqual(SourceRelease.assess(status:status,data:Data(),installed:"0.9.2"),result)
        }
        let config = SourceRelease.configuration()
        XCTAssertNil(config.urlCredentialStorage)
        XCTAssertNil(config.httpCookieStorage)
        XCTAssertFalse(config.httpShouldSetCookies)
        XCTAssertNil(config.urlCache)
        XCTAssertEqual(SourceRelease.endpoint.absoluteString,"https://api.github.com/repos/vishalbg02/flow-gestures/releases/latest")
    }

    func testIncrementalArchiveVerificationNeverChangesBytes() throws {
        guard case .newer(let release) = review(try fixture()) else { return XCTFail("Missing release") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let file = dir.appendingPathComponent(release.name)
        XCTAssertFalse(release.matches(file))
        try sample.write(to:file)
        XCTAssertTrue(release.matches(file))
        XCTAssertEqual(try Data(contentsOf:file),sample)
        let link = dir.appendingPathComponent("link.tar.gz")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:file)
        XCTAssertFalse(release.matches(link))
        var damaged = sample
        damaged[70000] = 0
        try damaged.write(to:file)
        XCTAssertFalse(release.matches(file))
        try sample.dropLast().write(to:file)
        XCTAssertFalse(release.matches(file))
        XCTAssertFalse(release.matches(release.page))
    }

    @MainActor func testAutomaticChecksAreOptInThrottledAndCancellable() async throws {
        let suite = "flow-tests-"+UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let result = review(try fixture())
        var calls = 0, notices = 0
        let updates = SourceUpdates(defaults:defaults,installed:"0.9.2") { _ in calls += 1; return result }
        let start = Date(timeIntervalSince1970:1000)
        XCTAssertNil(updates.check(onLaunch:true,at:start))
        XCTAssertEqual(calls,0)
        updates.optIn(true)
        let task = try XCTUnwrap(updates.check(onLaunch:true,at:start) { _ in notices += 1 })
        XCTAssertNil(updates.check(onLaunch:false))
        await task.value
        XCTAssertEqual(calls,1)
        XCTAssertEqual(notices,1)
        let next = SourceUpdates(defaults:defaults,installed:"0.9.2") { _ in calls += 1; return result }
        XCTAssertNil(next.check(onLaunch:true,at:start.addingTimeInterval(86399)))
        let later = try XCTUnwrap(next.check(onLaunch:true,at:start.addingTimeInterval(86400)) { _ in notices += 1 })
        next.optIn(false)
        await later.value
        XCTAssertNil(next.result)
        XCTAssertEqual(notices,1)
        XCTAssertFalse(next.checking)
        await next.check(onLaunch:false)?.value
        XCTAssertEqual(next.result,result)
        XCTAssertFalse(next.automatic)
    }

    @MainActor func testLaunchCheckNeedsOptInAndNeverRunsWhilePausedOrWithoutPreferences() async throws {
        let suite = "flow-tests-"+UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let result = review(try fixture())
        var calls = 0
        let updates = SourceUpdates(defaults:defaults,installed:"0.9.2") { _ in calls += 1; return result }
        func workspace(_ stored:UserDefaults?) -> Workspace {
            Workspace(file:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),preferences:stored)
        }
        let m = workspace(defaults)
        XCTAssertNil(m.checkUpdatesAtLaunch(updates))
        updates.optIn(true)
        XCTAssertEqual(calls,0,"Turning the switch on must not contact GitHub by itself")
        m.paused = true
        XCTAssertNil(m.checkUpdatesAtLaunch(updates))
        XCTAssertNil(workspace(nil).checkUpdatesAtLaunch(updates))
        XCTAssertEqual(calls,0)
        m.paused = false
        await m.checkUpdatesAtLaunch(updates)?.value
        XCTAssertEqual(calls,1)
        XCTAssertEqual(m.notice,"FLOW 0.10.0 source is available. See Settings.")
        XCTAssertNil(m.checkUpdatesAtLaunch(updates))
        XCTAssertEqual(calls,1)
    }

    @MainActor func testPrivateOrUnreachableRepositoryNeverLooksUpToDate() async throws {
        let suite = "flow-tests-"+UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        for (status,expected) in [(404,"couldn’t be compared"),(301,"Couldn’t get an answer"),(503,"Couldn’t get an answer"),(403,"limited")] {
            let updates = SourceUpdates(defaults:defaults,installed:"0.9.2") {
                SourceRelease.assess(status:status,data:Data(),installed:$0)
            }
            var notices = 0
            await updates.check(onLaunch:false) { _ in notices += 1 }?.value
            XCTAssertTrue(try XCTUnwrap(updates.result).message.contains(expected),"\(status)")
            XCTAssertNotEqual(updates.result,.current)
            XCTAssertEqual(notices,0)
            XCTAssertFalse(updates.checking)
        }
        XCTAssertFalse(defaults.bool(forKey:"sourceUpdates.automatic"))
        let unversioned = SourceUpdates(defaults:defaults,installed:"") { _ in XCTFail("No version to compare"); return .current }
        XCTAssertFalse(unversioned.available)
        XCTAssertNil(unversioned.check(onLaunch:false))
    }

    @MainActor func testReleaseCardCompactLayout() async throws {
        _ = NSApplication.shared
        let suite = "flow-tests-"+UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let result = review(try fixture())
        let updates = SourceUpdates(defaults:defaults,installed:"0.9.2") { _ in result }
        await updates.check(onLaunch:false)?.value
        let root = SourceUpdatesView(updates:updates).frame(width:460).padding(20)
            .environment(\.colorScheme,.dark).background(Color(rgb:0x121620))
        let host = NSHostingView(rootView:root)
        let box = CGRect(origin:.zero,size:host.fittingSize)
        let window = NSWindow(contentRect:box,styleMask:[.borderless],backing:.buffered,defer:false)
        window.contentView = host
        defer { window.contentView = nil }
        host.frame = box
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(box.width,500)
        XCTAssertLessThan(box.height,420)
        if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
            let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
            host.cacheDisplay(in:host.bounds,to:image)
            try XCTUnwrap(image.representation(using:.png,properties:[:])).write(to:URL(fileURLWithPath:dir).appendingPathComponent("SourceUpdates.png"))
        }
    }
}
