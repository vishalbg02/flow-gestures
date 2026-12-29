import AppKit
import SwiftUI
import XCTest
@testable import Flow
@testable import FlowCore

final class ProfileSearchTests: XCTestCase {
    func testSearchByAppToolAndSingleEffectiveBinding() {
        let config = Config()
        func matches(_ text: String, _ trigger: Trigger? = nil) -> [String] {
            ProfileSearch(query:text,trigger:trigger).results(in:config,pinned:nil).map(\.profile.name)
        }
        XCTAssertEqual(matches("  APPLE.dt.XCODE  "),["Xcode"])
        XCTAssertEqual(matches("documentation"),["Xcode"])
        XCTAssertEqual(matches("safari  calculator",.right),["Safari"])
        XCTAssertEqual(matches("calculator",.right),["Safari"])
        XCTAssertEqual(matches("  TRACKS right "),["Music"])
        XCTAssertEqual(matches("finder right SOUND"),["Finder"])
        XCTAssertEqual(matches("option   tap twice play",.media),config.profiles.map(\.name))
        XCTAssertTrue(matches("right brightness").isEmpty)
        XCTAssertEqual(matches("top-right mute"),config.profiles.map(\.name))
        XCTAssertEqual(matches("bottom play/pause"),config.profiles.map(\.name))
        XCTAssertTrue(matches("---").isEmpty)
        XCTAssertTrue(matches("documentation",.left).isEmpty)
        XCTAssertTrue(matches("developer.apple.com").isEmpty)
    }

    func testPinDoesNotOverrideSavedRulesOrExclusions() {
        var config = Config()
        config.profiles[1].excluded = true
        let pin = config.profiles[4].id
        func matches(_ scope: ProfileSearch.Scope, _ edge: Trigger? = nil) -> [ProfileSearch.Result] {
            ProfileSearch(trigger:edge,scope:scope).results(in:config,pinned:pin)
        }
        XCTAssertEqual(matches(.excluded).map(\.profile.name),["Safari"])
        XCTAssertEqual(matches(.pinned).map(\.id),[pin])
        XCTAssertEqual(matches(.custom,.right).map(\.profile.name),["Xcode","Music"])
        let inherited = matches(.inherited,.right)
        XCTAssertEqual(inherited.map(\.profile.name),["Finder"])
        XCTAssertEqual(inherited.first?.preview?.action,.volume)
        XCTAssertEqual(inherited.first?.preview?.origin,"Inherited")
        XCTAssertTrue(matches(.disabled).isEmpty)
        XCTAssertTrue(ProfileSearch(query:"Safari brightness").results(in:config,pinned:pin).isEmpty)
        config.update(.right,app:"*",action:.off)
        XCTAssertEqual(matches(.disabled,.right).map(\.profile.name),["Default","Finder"])
        XCTAssertEqual(matches(.all,.right).map(\.profile.name),["Default","Xcode","Finder","Music"])
    }

    func testPreviewUsesSavedActivationAndWarnsAboutPracticeAndShortcut() {
        var config = Config()
        config.update(.bottom,app:"*",tuning:.bottomCenter(from:config.tuning(for:.bottom,app:"*")))
        config.update(.left,app:"*",action:.zoom)
        func preview(_ query: String, _ trigger: Trigger) -> ProfileSearch.Rule? {
            ProfileSearch(query:query,trigger:trigger).results(in:config,pinned:nil).first?.preview
        }
        XCTAssertEqual(preview("center turn",.bottom)?.action,.tracks)
        XCTAssertNil(preview("center turn",.media))
        XCTAssertEqual(preview("option",.media)?.action,.play)
        XCTAssertTrue(preview("zoom",.left)?.instruction.contains("Needs permission in System Settings") == true)
        XCTAssertEqual(preview("shortcut",.shortcut)?.instruction,"Off in settings")
        config.shortcut = true
        XCTAssertEqual(preview("shortcut",.shortcut)?.instruction,"Enabled in settings")
    }

    private func library() -> Config {
        var config = Config()
        for index in config.profiles.count..<100 {
            let app = Profile("org.example.reader\(index)","Reader \(index)",
                              [Tool("Shelf","org.example.shelf"),Tool("Guide","https://example.org")])
            config.profiles.append(app)
        }
        return config
    }

    func testMaximumLibraryKeepsStableOrderAndResetRestoresAll() {
        let config = library()
        XCTAssertNil(config.error)
        var search = ProfileSearch(query:"reader 99",trigger:.corner,scope:.inherited)
        XCTAssertEqual(search.results(in:config,pinned:nil).map(\.id),["org.example.reader99"])
        search.query = "mute"
        XCTAssertEqual(search.results(in:config,pinned:nil).count,99)
        search = ProfileSearch()
        XCTAssertEqual(search.results(in:config,pinned:nil).map(\.id),config.profiles.map(\.id))
    }

    @MainActor func testCompactAndWideResultsLeaveSettingsUntouched() async throws {
        _ = NSApplication.shared
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = Workspace(file:file,appearance:false)
        let config = library()
        model.config = config
        model.pinned = config.profiles[1].id
        let selected = model.selected
        for dark in [false,true] {
            let width:CGFloat = dark ? 548 : 920
            let search = ProfileSearch(query:dark ? "mute" : "reader 99",trigger:.corner,scope:.inherited)
            let root = ScrollView {
                ProfileResultsView(search:search,expanded:dark ? nil : "org.example.reader99")
                    .frame(width:width).padding(12)
            }
            .environmentObject(model).environment(\.colorScheme,dark ? .dark : .light)
            .frame(width:width+24,height:740)
            .background(Color(rgb:dark ? 0x121620:0xf8faff))
            let host = NSHostingView(rootView:root)
            let frame = CGRect(x:0,y:0,width:width+24,height:740)
            let window = NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.contentView = host
            defer { window.contentView = nil }
            window.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
            host.frame = frame
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.fittingSize,frame.size)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in:frame))
            host.cacheDisplay(in:frame,to:bitmap)
            if let path = ProcessInfo.processInfo.environment["FLOW_RENDER_DIR"] {
                let target = URL(fileURLWithPath:path).appendingPathComponent(dark ? "ProfileSearchDark.png":"ProfileSearchLight.png")
                try XCTUnwrap(bitmap.representation(using:.png,properties:[:])).write(to:target)
            }
        }
        XCTAssertEqual(model.config,config)
        XCTAssertEqual(model.pinned,config.profiles[1].id)
        XCTAssertEqual(model.selected,selected)
        XCTAssertNil(model.draft)
        XCTAssertFalse(model.live || model.runtime.running)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
