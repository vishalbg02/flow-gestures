import XCTest
@testable import FlowCore

final class ProfileReviewTests: XCTestCase {
    func testTurnDraftShowsThreeEdgesAndSharedTapTimingAcrossProfiles() throws {
        var current = Config()
        current.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        let reports = current.profiles.map { GestureAudit($0,config:current) }
        let draft = try XCTUnwrap(GestureAudit.compareDefaults(current,reports:reports)).draft
        let impacts = draft.impacts(comparedTo:current)
        XCTAssertEqual(impacts.count,5)
        for profile in impacts {
            XCTAssertEqual(profile.rows.filter(\.changed).map(\.trigger),[.left,.top,.bottom,.media])
            let tap = try XCTUnwrap(profile.rows.first { $0.trigger == .media })
            XCTAssertTrue(tap.tuningChanged)
            XCTAssertTrue(tap.oldTuning.fresh)
            XCTAssertFalse(tap.newTuning.fresh)
            XCTAssertEqual(tap.oldTuning.key,tap.newTuning.key)
        }
    }

    func testTapReviewStillShowsKeyFreshnessAssignmentAndGeometry() {
        let baseline = Config()
        var config = baseline
        func tap(_ trigger:Trigger = .media) -> BindingChange {
            BindingChange(trigger:trigger,app:"*",old:baseline,new:config)
        }
        config.update(.bottom,app:"*",tuning:Tuning(key:.option,fresh:true,gain:1.5))
        XCTAssertFalse(tap().changed)
        config.update(.bottom,app:"*",tuning:Tuning(key:.option,fresh:false,gain:1.5))
        XCTAssertTrue(tap().changed)
        config.update(.bottom,app:"*",tuning:Tuning(key:.control,fresh:true,gain:1.5,inward:true))
        XCTAssertTrue(tap().tuningChanged)
        XCTAssertEqual(tap().newTuning.key,.control)
        config = baseline
        config.update(.media,app:"*",action:.off)
        XCTAssertTrue(tap().changed)
        config = baseline
        config.width = 0.16
        XCTAssertTrue(tap().changed)
        XCTAssertTrue(tap(.corner).changed)
    }

    func testShortcutNamesAreOneLiteralArgument() throws {
        for name in ["Project & Tea", "Été + x", "Desk#2?input=clipboard", "a%20b&x-success=sample://"] {
            let item = try XCTUnwrap(Tool.shortcut(name))
            XCTAssertTrue(item.valid)
            XCTAssertEqual(item.shortcutName,name)
            XCTAssertNil(item.url)
            let url = try XCTUnwrap(item.shortcutURL)
            XCTAssertFalse(url.absoluteString.contains("+"))
            let parts = try XCTUnwrap(URLComponents(url:url,resolvingAgainstBaseURL:false))
            XCTAssertEqual(parts.scheme,"shortcuts")
            XCTAssertEqual(parts.host,"run-shortcut")
            XCTAssertEqual(parts.queryItems,[URLQueryItem(name:"name",value:name)])
            XCTAssertNil(parts.fragment)
        }
    }

    func testRejectMalformedOrMislabeledShortcuts() {
        for name in ["", " a", "a\nb", "a\t",String(repeating:"x",count:61)] {
            XCTAssertNil(Tool.shortcut(name))
        }
        for item in [Tool("Safe title","flow-shortcut:Other"),Tool("Test","shortcuts://run-shortcut?name=Test"),
                     Tool("Test","shortcuts://x-callback-url/run-shortcut?name=Test"),Tool("Test","flow-shortcut:")] {
            XCTAssertFalse(item.valid)
            XCTAssertNil(item.shortcutURL)
            var bad = Config()
            bad.profiles[0].tools[0] = item
            XCTAssertNotNil(bad.error)
        }
    }

    func testShortcutBackupRoundTripAndDuplicateCheck() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let store = Storage(folder.appendingPathComponent("profiles.json"))
        let baseline = Config()
        let item = try XCTUnwrap(Tool.shortcut("Start project"))
        var new = baseline
        new.profiles[0].tools.append(item)
        try store.save(new,previous:baseline)
        XCTAssertEqual(try Storage.load(store.backup),baseline)
        XCTAssertEqual(try Storage.load(store.file),new)
        new.profiles[0].tools.append(item)
        XCTAssertNotNil(new.error)
        XCTAssertThrowsError(try store.save(new,previous:baseline))
    }

    func testPresetsChangeOnlyTheirOwnAppAndStayValid() {
        let base = Config()
        for preset in ProfilePreset.allCases {
            let draft = preset.draft(in:base)
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.impacts(comparedTo:base).filter(\.changed).map(\.id),[preset.template.id])
            XCTAssertEqual(preset.draft(in:draft),draft)
            XCTAssertFalse(draft.shortcut)
            for (key,action) in preset.template.bindings {
                let match = draft.resolve(key,app:preset.template.id)
                XCTAssertEqual(match.action,action)
                if action.needsDetail { XCTAssertNotNil(match.detail?.forward) }
                if Studio.edges.contains(key), action != .off {
                    XCTAssertEqual(draft.tuning(for:key,app:preset.template.id).key,.option)
                    let mode = draft.tuning(for:key,app:preset.template.id)
                    XCTAssertEqual(mode.fresh,key.vertical)
                    XCTAssertEqual(mode.usesTurn,!key.vertical)
                }
            }
        }
    }

    func testBrowsingAddsSafariQuickToolsWithoutEnablingGlobalShortcut() {
        let base = Config()
        let draft = ProfilePreset.browsing.draft(in:base)
        let app = "com.apple.Safari"
        let right = draft.resolve(.right,app:app)
        XCTAssertEqual(right.action,.tools)
        XCTAssertEqual(right.tools.map(\.title),["Notes","Dictionary","Calculator"])
        XCTAssertEqual(draft.resolve(.shortcut,app:app).tools,right.tools)
        XCTAssertFalse(draft.shortcut)
        XCTAssertEqual(base.resolve(.right,app:app).tools.map(\.title),["Notes","Calculator"])
    }

    func testGamingExcludesOnlyChosenAppAndPreservesAllItsRules() throws {
        var base = Config()
        base.shortcut = true
        let app = Tool("Chosen game","com.example.arcade")
        base.profiles.append(Profile(app.target,"My game",base.profiles[2].tools,[.right:.tools,.left:.off]))
        base.update(.right,app:app.target,tuning:Tuning(key:nil,fresh:false,gain:1.5,inward:true))
        let draft = try XCTUnwrap(ProfilePreset.gaming(excluding:app,in:base))
        XCTAssertNil(draft.error)
        XCTAssertTrue(draft.shortcut)
        XCTAssertEqual(draft.impacts(comparedTo:base).filter(\.changed).map(\.id),[app.target])
        for trigger in Trigger.allCases {
            XCTAssertEqual(draft.resolve(trigger,app:app.target,pinned:"com.apple.Safari").action,.off)
        }
        XCTAssertEqual(draft.resolve(.shortcut,app:"com.apple.Safari").action,.tools)
        XCTAssertEqual(ProfilePreset.gaming(excluding:app,in:draft),draft)
        var restored = draft
        restored.profiles[restored.profiles.count-1].excluded = false
        XCTAssertEqual(restored,base)
    }

    func testGamingCreatesReviewedExclusionOnlyForAnAppAndHonorsProfileLimit() throws {
        var base = Config()
        let game = Tool("Chosen game","com.example.arcade")
        let draft = try XCTUnwrap(ProfilePreset.gaming(excluding:game,in:base))
        XCTAssertNil(draft.error)
        XCTAssertEqual(draft.profiles.last?.id,game.target)
        XCTAssertTrue(draft.profiles.last?.excluded == true)
        XCTAssertTrue(draft.profiles.last?.bindings.isEmpty == true)
        XCTAssertEqual(draft.profiles.last?.tools,base.profiles[0].tools)
        XCTAssertEqual(draft.impacts(comparedTo:base).last?.status,"New · Excluded")
        XCTAssertNil(ProfilePreset.gaming(excluding:Tool("Default","*"),in:base))
        XCTAssertNil(ProfilePreset.gaming(excluding:Tool("Site","https://example.org"),in:base))
        XCTAssertNil(ProfilePreset.gaming(excluding:try XCTUnwrap(Tool.shortcut("My Shortcut")),in:base))
        for i in base.profiles.count..<100 {
            base.profiles.append(Profile("com.example.game\(i)","Game \(i)",base.profiles[0].tools))
        }
        XCTAssertNil(ProfilePreset.gaming(excluding:game,in:base))
        XCTAssertNotNil(ProfilePreset.gaming(excluding:Tool("Music","com.apple.Music"),in:base))
    }

    func testPresentationKeepsOnlySlidesMicrophoneAndManualToolsAndPreservesExclusion() throws {
        let app = ProfilePreset.presentation.template.id
        var base = ProfilePreset.presentation.draft(in:Config())
        let kept: [Trigger:Action] = [.bottom:.keys,.corner:.mic,.shortcut:.tools]
        for trigger in Trigger.allCases {
            XCTAssertEqual(base.resolve(trigger,app:app).action,kept[trigger] ?? .off)
        }
        let i = try XCTUnwrap(base.profiles.firstIndex { $0.id == app })
        base.profiles[i].excluded = true
        let draft = ProfilePreset.presentation.draft(in:base)
        XCTAssertEqual(draft.resolve(.shortcut,app:app).action,.off)
        XCTAssertEqual(draft.impacts(comparedTo:base).first { $0.id == app }?.status,"Excluded")
    }

    func testEveryPresetAppIsValidAndListsEachKeyPressForReview() {
        XCTAssertEqual(Set(ProfilePreset.allCases.flatMap(\.apps).map(\.target)).count,ProfilePreset.allCases.flatMap(\.apps).count)
        for base in [Config(),.factory,.personal] {
            for preset in ProfilePreset.allCases {
                for app in preset.apps {
                    let draft = preset.draft(in:base,app:app)
                    XCTAssertNil(draft.error,app.target)
                    XCTAssertEqual(draft.impacts(comparedTo:base).filter(\.changed).map(\.id),[app.target])
                    let sample = preset.template(for:app)
                    let keys = Trigger.allCases.filter { sample.bindings[$0] == .keys }
                    XCTAssertEqual(Set(sample.details.map { Array($0.keys) } ?? []),Set(keys))
                    XCTAssertEqual(draft.addedShortcuts(comparedTo:base).count,keys.count,app.target)
                    for trigger in keys {
                        let detail = draft.resolve(trigger,app:app.target).detail
                        XCTAssertEqual(detail,sample.details?[trigger])
                        XCTAssertEqual(detail?.backward == nil,trigger.doubleTap)
                        // Letters and symbols move between keyboard layouts.
                        for stroke in [detail?.forward,detail?.backward].compactMap({ $0 }) {
                            XCTAssertTrue([49,116,121,123,124,125,126].contains(stroke.code))
                        }
                    }
                }
            }
        }
    }

    func testPresetLeavesOtherSettingsAloneAndReplacesOnlyItsOwnGestures() throws {
        for preset in ProfilePreset.allCases {
            for app in preset.apps {
                var base = Config()
                base.width = 0.16; base.reverse = true; base.haptics = true; base.shortcut = true
                base.setDetail(ActionDetail(forward:KeyStroke(36)),for:.corner,app:"*")
                if !base.profiles.contains(where:{ $0.id == app.target }) {
                    base.profiles.append(Profile(app.target,"My name",base.profiles[0].tools))
                }
                let i = try XCTUnwrap(base.profiles.firstIndex { $0.id == app.target })
                for trigger in Trigger.allCases where trigger != .shortcut {
                    base.profiles[i].bindings[trigger] = .keys
                    base.setDetail(ActionDetail(forward:KeyStroke(53)),for:trigger,app:app.target)
                }
                let sample = preset.template(for:app), draft = preset.draft(in:base,app:app)
                XCTAssertNil(draft.error)
                let new = draft.profiles[i], old = base.profiles[i]
                XCTAssertEqual(new.name,old.name)
                for trigger in Trigger.allCases {
                    if let action = sample.bindings[trigger] {
                        XCTAssertEqual(new.bindings[trigger],action)
                        XCTAssertEqual(new.details?[trigger],sample.details?[trigger])
                    } else {
                        XCTAssertEqual(new.bindings[trigger],old.bindings[trigger])
                        XCTAssertEqual(new.details?[trigger],old.details?[trigger])
                        XCTAssertEqual(new.tuning?[trigger],old.tuning?[trigger])
                    }
                }
                var rest = draft
                rest.profiles[i] = old
                XCTAssertEqual(rest,base)
            }
        }
    }

    func testEditingStepsFramesAndPremiereKeepsItsOwnZoom() {
        let editing = ProfilePreset.editing
        for app in editing.apps {
            let draft = editing.draft(in:Config(),app:app)
            let step = draft.resolve(.bottom,app:app.target).detail
            XCTAssertEqual(step?.caption,"→ / ←")
            XCTAssertEqual(draft.resolve(.media,app:app.target).detail?.caption,"Space")
            XCTAssertEqual(draft.resolve(.right,app:app.target).action,app.title.hasPrefix("Premiere") ? .volume : .zoom)
        }
    }

    func testInheritedAndOverriddenActionsCompareWithRuntime() throws {
        let base = Config()
        var draft = base
        draft.update(.right,app:"*",action:.off)
        let changes = draft.impacts(comparedTo:base)
        let safari = try XCTUnwrap(changes.first { $0.id == "com.apple.Safari" })
        let finder = try XCTUnwrap(changes.first { $0.id == "com.apple.finder" })
        XCTAssertTrue(safari.warnings.contains { $0.contains("override") })
        XCTAssertFalse(safari.changed)
        XCTAssertTrue(finder.changed)
        for row in finder.rows {
            XCTAssertEqual(row.before,base.resolve(row.trigger,app:finder.id))
            XCTAssertEqual(row.after,draft.resolve(row.trigger,app:finder.id))
        }
    }

    func testNarrowDefaultToOneAppAndLeaveUnrelatedChangesAlone() {
        let base = Config()
        var draft = base
        draft.update(.right,app:"*",action:.off)
        draft.profiles[2].excluded = true
        XCTAssertFalse(draft.narrow(.right,to:"*",baseline:base))
        XCTAssertFalse(draft.narrow(.right,to:"missing",baseline:base))
        XCTAssertFalse(draft.narrow(.right,to:"com.apple.Safari",baseline:base))
        XCTAssertFalse(draft.narrow(.right,to:"com.apple.dt.Xcode",baseline:base))
        XCTAssertTrue(draft.narrow(.right,to:"com.apple.finder",baseline:base))
        XCTAssertEqual(draft.resolve(.right,app:"unknown"),base.resolve(.right,app:"unknown"))
        XCTAssertEqual(draft.resolve(.right,app:"com.apple.finder").action,.off)
        XCTAssertTrue(draft.profiles[2].excluded)
        XCTAssertFalse(draft.narrow(.right,to:"com.apple.finder",baseline:base))
        XCTAssertNil(draft.error)
    }

    func testRemovalRevealsInheritedActionsAndLostExclusion() throws {
        var old = Config()
        old.profiles[1].excluded = true
        var new = old
        let app = new.profiles.remove(at:1).id
        let change = try XCTUnwrap(new.impacts(comparedTo:old).first { $0.id == app })
        XCTAssertEqual(change.status,"Removed")
        XCTAssertTrue(change.warnings.contains { $0.contains("exclusion") })
        let row = try XCTUnwrap(change.rows.first { $0.trigger == .right })
        XCTAssertEqual(row.before.action,.off)
        XCTAssertEqual(row.after.action,.volume)
    }

    func testPortableDraftHasNoGlobalShortcutAndListsNewNamesForReview() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        let old = Config()
        var draft = old
        draft.shortcut = true
        draft.profiles[1].tools.append(try XCTUnwrap(Tool.shortcut("Focus mode")))
        draft.profiles[3].excluded = true
        try JSONEncoder().encode(draft).write(to:file)
        let imported = try Storage.reviewImport(file)
        XCTAssertFalse(imported.shortcut)
        XCTAssertTrue(imported.profiles[3].excluded)
        XCTAssertEqual(imported.addedShortcuts(comparedTo:old),["Safari  ·  Focus mode"])
        XCTAssertEqual(imported.addedShortcuts(comparedTo:imported),[])
        XCTAssertEqual(try Storage.load(file),draft)
    }

    func testPortableDraftRejectsAmbiguousProfilesAndIgnoredTuning() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        var ambiguous = Config()
        var duplicate = ambiguous.profiles[1]
        duplicate.id = duplicate.id.lowercased()
        ambiguous.profiles.append(duplicate)
        var invalidName = Config()
        invalidName.profiles[0].name = "Default\nFoo"
        var badTuning = Config()
        badTuning.update(.media,app:"*",tuning:Tuning(key:.command,fresh:true,gain:1))
        var badScheme = Config()
        badScheme.profiles[0].tools[0] = Tool("Example","shortcuts://run-shortcut?name=Example")
        for draft in [ambiguous,invalidName,badTuning,badScheme] {
            try JSONEncoder().encode(draft).write(to:file)
            XCTAssertThrowsError(try Storage.reviewImport(file))
        }
        try Data(repeating:0,count:1_000_001).write(to:file)
        XCTAssertThrowsError(try Storage.reviewImport(file))
    }

    func testKeepExclusionWithNewMatchingProfileAndWhenRemoved() {
        var saved = Config()
        let id = saved.profiles[1].id
        saved.profiles[1].excluded = true
        for removed in [false,true] {
            var new = Config()
            new.profiles[1].bindings[.left] = .off
            if removed { new.profiles.remove(at:1) }
            XCTAssertTrue(new.keepExclusion(for:id,baseline:saved))
            if !removed { XCTAssertEqual(new.profiles[1].bindings[.left],.off) }
            for trigger in Trigger.allCases {
                for pinned in [nil,"*","com.apple.Music"] {
                    let match = new.resolve(trigger,app:id,pinned:pinned)
                    XCTAssertEqual(match.action,.off)
                    XCTAssertTrue(match.tools.isEmpty)
                }
            }
            XCTAssertNil(new.error)
            XCTAssertFalse(new.keepExclusion(for:"*",baseline:saved))
            XCTAssertFalse(new.keepExclusion(for:"com.apple.Music",baseline:saved))
        }
    }

    func testFeedbackAndZonesShowUpInGlobalReview() {
        let saved = Config()
        var draft = saved
        draft.precisionChord = true
        draft.excludeCorners = true
        draft.hudStyle = "dark"
        draft.hapticStyle = "light"
        XCTAssertEqual(draft.globalChanges(comparedTo:saved).count,4)
        XCTAssertEqual(draft.globalChanges(comparedTo:draft),[])
    }

    func testLevelTimingDefaultsToLiveAndSurvivesSettingsAndBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let store = Storage(dir.appendingPathComponent("settings.json"))
        XCTAssertNil(Config().hapticStyle)
        XCTAssertEqual(Config.personal.hapticStyle,"strong")
        let old = try JSONDecoder().decode(Config.self,from:JSONEncoder().encode(Config()))
        XCTAssertNil(old.applyOnLift)
        XCTAssertEqual(old.effectiveHapticStyle,"strong")
        var live = old
        live.applyOnLift = false
        XCTAssertTrue(live.globalChanges(comparedTo:old).isEmpty)
        var deferred = Config.personal
        XCTAssertNotEqual(deferred.applyOnLift,true)
        deferred.applyOnLift = true
        XCTAssertEqual(deferred.globalChanges(comparedTo:.personal),["Volume and brightness  ·  Live → On lift"])
        try store.save(deferred,previous:live)
        XCTAssertEqual(try Storage.load(store.file),deferred)
        XCTAssertEqual(try Storage.reviewImport(store.file).applyOnLift,true)
        XCTAssertEqual(try Storage.load(store.backup),live)
    }

    func testUnguardedEdgeWarnsUnlessTurnRequired() throws {
        let old = Config()
        var new = old
        new.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1))
        XCTAssertTrue(new.impacts(comparedTo:old)[0].warnings.contains { $0.contains("Pointing") })
        new.update(.right,app:"*",tuning:Tuning(key:nil,fresh:false,gain:1,inward:true))
        XCTAssertFalse(new.impacts(comparedTo:old)[0].warnings.contains { $0.contains("Pointing") })
    }

    func testRuleReviewUsesEffectiveActionAndLocalCapabilities() {
        var draft = Config()
        draft.profiles[1].excluded = true
        func row(_ edge:Trigger, _ app:String = "*") -> BindingChange {
            BindingChange(trigger:edge,app:app,old:Config(),new:draft)
        }
        let local = RuleReadiness(helper:true,display:false,playback:false,sound:.volumeOnly)
        XCTAssertTrue(local.warnings(for:row(.right),in:draft).isEmpty)
        XCTAssertEqual(local.warnings(for:row(.corner),in:draft).count,1)
        XCTAssertEqual(local.warnings(for:row(.left,"com.apple.finder"),in:draft).count,1)
        XCTAssertEqual(local.warnings(for:row(.right,"com.apple.Music"),in:draft).count,1)
        XCTAssertEqual(local.warnings(for:row(.media),in:draft).count,1)
        XCTAssertTrue(local.warnings(for:row(.left,"com.apple.Safari"),in:draft).isEmpty)
        let off = RuleReadiness(helper:false,display:true,playback:true,sound:.off)
        XCTAssertEqual(off.warnings(for:row(.right),in:draft).count,2)
        XCTAssertTrue(off.warnings(for:row(.shortcut),in:draft).isEmpty)
        XCTAssertTrue(off.warnings(for:row(.corner,"com.apple.Safari"),in:draft).isEmpty)
        draft.profiles[0].bindings[.right] = .keys
        XCTAssertEqual(local.warnings(for:row(.right),in:draft).count,1)
    }

    func testGeometryOnlyImportWarnsWhenACornerTapCoversTheRightEdge() throws {
        let old = Config()
        var draft = old
        draft.start = 0.8
        draft.width = 0.2
        XCTAssertNil(draft.error)
        let local = RuleReadiness(helper:true,display:true,playback:true,sound:.volumeAndMute)
        let impact = try XCTUnwrap(draft.impacts(comparedTo:old).first { $0.id == "com.apple.finder" })
        let right = try XCTUnwrap(impact.rows.first { $0.trigger == .right })
        XCTAssertTrue(impact.changed && right.changed && right.zoneChanged)
        XCTAssertFalse(right.actionChanged || right.tuningChanged)
        XCTAssertEqual(local.warnings(for:right,in:draft).count,1)
        let left = try XCTUnwrap(impact.rows.first { $0.trigger == .left })
        XCTAssertTrue(local.warnings(for:left,in:draft).isEmpty)
        var free = draft
        free.profiles[0].bindings[.corner] = .off
        XCTAssertTrue(local.warnings(for:right,in:free).isEmpty)
        draft.start = 0.6
        XCTAssertTrue(local.warnings(for:right,in:draft).isEmpty)
    }

    func testImportHighlightsRenamedDestinationAndConflictingPickerLabels() {
        let old = Config()
        var draft = old
        draft.profiles[0].tools[0] = Tool(" notes ","https://example.org/")
        draft.profiles[0].tools.append(Tool("Notes","com.example.other"))
        let notes = draft.impacts(comparedTo:old)[0].warnings
        XCTAssertEqual(notes.filter { $0.contains("Multiple tools") }.count,1)
        XCTAssertTrue(notes.contains { $0.contains("com.apple.Notes → https://example.org/") })
        XCTAssertFalse(old.impacts(comparedTo:old)[0].warnings.contains { $0.contains("different target") })
    }

    func testImportRejectsFreshPressWithoutAKeyAndLeavesFileAlone() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        var draft = Config()
        draft.update(.right,app:"*",tuning:Tuning(key:nil,fresh:true,gain:1))
        let data = try JSONEncoder().encode(draft)
        try data.write(to:file)
        XCTAssertThrowsError(try Storage.reviewImport(file))
        XCTAssertEqual(try Data(contentsOf:file),data)
    }
}
