import XCTest
import SwiftUI
@testable import Flow
@testable import FlowCore

final class SetupTests: XCTestCase {
    @MainActor func testShortcutConflictAndFailedWriteCannotLeaveShortcutArmed() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        let file = root.appendingPathComponent("settings.json")
        let model = Workspace(file:file)
        model.page = .setup
        let original = model.config
        var releases = 0
        XCTAssertFalse(model.saveSetupShortcut(reserve:{ false },cancel:{ releases += 1 }))
        XCTAssertEqual(model.config,original)
        XCTAssertFalse(fm.fileExists(atPath:file.path))
        XCTAssertEqual(releases,1)
        let bad = Workspace(file:file.appendingPathComponent("child"))
        try Data("fixture".utf8).write(to:file)
        XCTAssertFalse(bad.saveSetupShortcut(reserve:{ true },cancel:{ releases += 1 }))
        XCTAssertFalse(bad.config.shortcut)
        XCTAssertEqual(releases,2)
        try fm.removeItem(at:file)
        XCTAssertTrue(model.saveSetupShortcut(reserve:{ true },cancel:{ releases += 1 }))
        XCTAssertEqual(releases,2)
        XCTAssertTrue(try Storage.load(file).shortcut)
        XCTAssertEqual(try Storage.load(model.store.backup),original)
        XCTAssertFalse(model.saveSetupShortcut(reserve:{ XCTFail(); return true },cancel:{ releases += 1 }))
        XCTAssertFalse(model.live || model.stabilize || model.sound.enabled)
    }

    func testFirstRunOnlyWhenUnconfigured() async {
        await MainActor.run {
            XCTAssertTrue(SetupCoordinator.needsSetup(finished:false,existing:false,diagnostics:false))
            XCTAssertFalse(SetupCoordinator.needsSetup(finished:true,existing:false,diagnostics:false))
            XCTAssertFalse(SetupCoordinator.needsSetup(finished:false,existing:true,diagnostics:false))
            XCTAssertFalse(SetupCoordinator.needsSetup(finished:false,existing:false,diagnostics:true))
        }
    }

    func testThemeMigrationAndSystemChanges() {
        XCTAssertEqual(FlowTheme.preference(nil,legacyDark:nil),.system)
        XCTAssertEqual(FlowTheme.preference(nil,legacyDark:true),.dark)
        XCTAssertEqual(FlowTheme.preference(nil,legacyDark:false),.light)
        XCTAssertEqual(FlowTheme.preference("System",legacyDark:true),.system)
        XCTAssertEqual(FlowTheme.preference("corrupt",legacyDark:nil),.system)
        XCTAssertTrue(FlowTheme.system.dark(system:true))
        XCTAssertFalse(FlowTheme.system.dark(system:false))
        XCTAssertTrue(FlowTheme.dark.dark(system:false))
        XCTAssertFalse(FlowTheme.light.dark(system:true))
    }

    func testSignedBuildOrdering() {
        let installed = LocalUpdateCheck.Identity(identifier:"flow",build:"2.9",team:"TEAM")
        for (build,expected) in [("2.10", LocalUpdateCheck.Outcome.newer("2.10")),
                                ("2.9.0", .current), ("2.8.99", .older), ("2.9.1", .newer("2.9.1")),
                                ("2..0", .badVersion), ("+3", .badVersion), ("3beta", .badVersion),
                                ("3.4.5.6", .badVersion), ("", .badVersion)] {
            let candidate = LocalUpdateCheck.Identity(identifier:"flow",build:build,team:"TEAM")
            XCTAssertEqual(LocalUpdateCheck.compare(installed,candidate),expected,build)
        }
    }

    func testFailClosedWhenIdentityDiffersOrDeveloperIDIsMissing() {
        let local = LocalUpdateCheck.Identity(identifier:"flow",build:"1",team:nil)
        let trusted = LocalUpdateCheck.Identity(identifier:"flow",build:"2",team:"TEAM")
        let other = LocalUpdateCheck.Identity(identifier:"flow",build:"3",team:"OTHER")
        let unrelated = LocalUpdateCheck.Identity(identifier:"elsewhere",build:"3",team:"TEAM")
        XCTAssertEqual(LocalUpdateCheck.compare(local,trusted),.noPublisher)
        XCTAssertEqual(LocalUpdateCheck.compare(local,local),.noPublisher)
        XCTAssertEqual(LocalUpdateCheck.compare(trusted,local),.differentPublisher)
        XCTAssertEqual(LocalUpdateCheck.compare(trusted,other),.differentPublisher)
        XCTAssertEqual(LocalUpdateCheck.compare(trusted,unrelated),.wrongApp)
    }

    func testCheckRejectsRemoteLinksAndUnsignedBundles() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("FLOW.app")
        let link = root.appendingPathComponent("Alias.app")
        try manager.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? manager.removeItem(at:root) }
        try manager.createSymbolicLink(at:link,withDestinationURL:folder)
        XCTAssertTrue(LocalUpdateCheck.isLocal(folder))
        XCTAssertFalse(LocalUpdateCheck.isLocal(link))
        XCTAssertFalse(LocalUpdateCheck.isLocal(try XCTUnwrap(URL(string:"https://example.invalid/FLOW.app"))))
        XCTAssertEqual(LocalUpdateCheck.verify(folder,installed:folder),.invalid)
    }

    @MainActor func testEverySettingsSectionFitsAndRespectsMotionAndCommandRouting() async throws {
        _ = NSApplication.shared
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let m = Workspace(file:url,appearance:true)
        m.reduce = true
        let snapshot = m.config
        XCTAssertFalse(PreferencePane.visible.contains(.updates))
        for pane in PreferencePane.visible.reversed() {
            let target:FlowCommand.Destination = pane == .general ? .page(.settings) : .settings(pane)
            let command = try XCTUnwrap(FlowCommand.results("",in:m).first { $0.id == target })
            command.perform(in:m)
            XCTAssertEqual(m.page,.settings)
            XCTAssertEqual(m.preferencesPane,pane)
            for dark in [true,false] {
                m.dark = dark
                let rect = NSRect(x:0,y:0,width:dark ? 1112:790,height:dark ? 758:565)
                let view = NSHostingView(rootView:Dashboard().environmentObject(m)
                    .environment(\.colorScheme,dark ? .dark:.light)
                    .environment(\.dynamicTypeSize,.xxxLarge)
                    .frame(width:rect.width,height:rect.height))
                let window = NSWindow(contentRect:rect,styleMask:[.borderless],backing:.buffered,defer:false)
                window.contentView = view
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
                view.frame = rect
                view.layoutSubtreeIfNeeded()
                XCTAssertEqual(view.fittingSize,rect.size)
                let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in:view.bounds))
                view.cacheDisplay(in:view.bounds,to:bitmap)
                if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                    let name = "Pane" + pane.rawValue + (dark ? "Dark":"Light") + ".png"
                    let path = URL(fileURLWithPath:dir).appendingPathComponent(name)
                    try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:path)
                }
                XCTAssertFalse(m.live || m.runtime.running || m.sound.enabled || m.stabilize)
                XCTAssertEqual(m.config,snapshot)
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }

    func testSetupAndMaintenanceFitWithoutChangingSettings() async throws {
        try await MainActor.run {
            _ = NSApplication.shared
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let defaults = UserDefaults.standard
            let keys = ["dark","menuOnly","setup.finished","theme.mode","update.checkOnLaunch","update.path"]
            let before = keys.map { defaults.string(forKey:$0) }
            for page in [Page.setup,.settings] {
                for dark in [true,false] {
                    let m = Workspace(file:url,appearance:dark)
                    m.page = page
                    let size = dark ? CGSize(width:1080,height:718) : CGSize(width:790,height:565)
                    let host = NSHostingView(rootView:Dashboard().environmentObject(m)
                        .environment(\.colorScheme,dark ? .dark:.light)
                        .frame(width:size.width,height:size.height))
                    let window = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
                    window.contentView = host
                    window.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
                    host.frame = NSRect(origin:.zero,size:size)
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(host.fittingSize,size)
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:host.bounds))
                    host.cacheDisplay(in:host.bounds,to:bitmap)
                    if let dir = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                        let url = URL(fileURLWithPath:dir).appendingPathComponent(page.rawValue+(dark ? "Wide":"Compact")+".png")
                        try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:url)
                    }
                    window.contentView = nil
                    XCTAssertFalse(m.live)
                    XCTAssertFalse(m.config.shortcut)
                }
            }
            XCTAssertEqual(before,keys.map { defaults.string(forKey:$0) })
            XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        }
    }
}
