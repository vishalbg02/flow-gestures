import Foundation

extension Storage {
    /// Imported profiles are drafts. Local permission grants, active sessions and
    /// keyboard registrations never transfer between installations.
    package static func reviewImport(_ file: URL) throws -> Config {
        var draft = try load(file)
        draft.shortcut = false
        var ids = Set<String>()
        for profile in draft.profiles {
            guard ids.insert(profile.id.lowercased()).inserted,
                  !profile.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  profile.name.rangeOfCharacter(from:.controlCharacters) == nil else {
                throw NSError(domain:"FLOW",code:2,userInfo:[NSLocalizedDescriptionKey:"Check for duplicate app identifiers or invalid profile names."])
            }
            // A stale "fresh" flag without a key must not be presented as a safety gate.
            if profile.tuning?.values.contains(where: { $0.key == nil && $0.fresh }) == true {
                throw NSError(domain:"FLOW",code:4,userInfo:[NSLocalizedDescriptionKey:"\(profile.name) requests a fresh key press without specifying a key. Choose a modifier in the source profile and export again."])
            }
            guard profile.tuning?[.shortcut] == nil, profile.tuning?[.media] == nil else {
                throw NSError(domain:"FLOW",code:3,userInfo:[NSLocalizedDescriptionKey:"\(profile.name) has unsupported tuning. Bottom double tap shares the bottom edge settings, and Quick Tools has no separate tuning."])
            }
        }
        return draft
    }
}

/// Templates change a draft for one application only. Nothing here launches a tool.
package enum ProfilePreset: String, Identifiable, CaseIterable {
    case study = "Study", browsing = "Browsing", development = "Development"
    case presentation = "Presentation", editing = "Video editing", media = "Media"
    package var id: String { rawValue }
    package var symbol: String {
        switch self {
        case .study: "book.fill"
        case .browsing: "safari.fill"
        case .development: "chevron.left.forwardslash.chevron.right"
        case .presentation: "play.rectangle.fill"
        case .editing: "film.fill"
        case .media: "music.note"
        }
    }
    /// Apps this preset is written for, preferred first. A profile matches one
    /// exact identifier, so renamed and versioned apps are listed separately.
    package var apps: [Tool] {
        switch self {
        case .study: [Tool("Preview","com.apple.Preview")]
        case .browsing: [Tool("Safari","com.apple.Safari")]
        case .development: [Tool("Xcode","com.apple.dt.Xcode")]
        case .presentation: [Tool("Keynote","com.apple.Keynote"),Tool("Keynote (older)","com.apple.iWork.Keynote")]
        case .editing:
            [Tool("Final Cut Pro","com.apple.FinalCut"),Tool("Final Cut Pro (subscription)","com.apple.FinalCutApp"),
             Tool("DaVinci Resolve","com.blackmagic-design.DaVinciResolve"),
             Tool("DaVinci Resolve (App Store)","com.blackmagic-design.DaVinciResolveLite")] +
                [26,25,24].map { Tool("Premiere 20\($0)","\(Self.premiere)\($0)") }
        case .media: [Tool("Music","com.apple.Music")]
        }
    }
    private static let premiere = "com.adobe.PremierePro."
    package var template: Profile { template(for:apps[0]) }
    package func template(for app: Tool) -> Profile {
        let notes = Tool("Notes","com.apple.Notes")
        let timer = Tool("Clock","com.apple.clock")
        let dictionary = Tool("Dictionary","com.apple.Dictionary"), calculator = Tool("Calculator","com.apple.calculator")
        // Arrows, page keys and Space are the same keys on every keyboard layout.
        let slides = ActionDetail(forward:KeyStroke(124),backward:KeyStroke(123))
        var result: Profile
        switch self {
        case .study:
            result = Profile(app.target,app.title,[notes,dictionary,calculator],
                             [.right:.tools,.top:.zoom,.bottom:.keys,.media:.off])
            result.details = [.bottom:ActionDetail(forward:KeyStroke(121),backward:KeyStroke(116))]
        case .browsing:
            result = Profile(app.target,app.title,[notes,dictionary,calculator],[.right:.tools,.shortcut:.tools])
        case .development:
            result = Profile(app.target,app.title,[Tool("Terminal","com.apple.Terminal"),Tool("Simulator","com.apple.iphonesimulator"),Tool("Documentation","https://developer.apple.com/documentation/")],
                             [.right:.tools,.top:.window,.bottom:.desktops])
        case .presentation:
            // Only the slide keys and the microphone respond while presenting.
            result = Profile(app.target,app.title,[timer,notes],
                             [.left:.off,.right:.off,.top:.off,.bottom:.keys,.corner:.mic,.media:.off,.shortcut:.tools])
            result.details = [.bottom:slides]
        case .editing:
            // Left and right step one frame. Up and down jump between edits.
            result = Profile(app.target,app.title,[notes,calculator],
                             [.right:.zoom,.left:.keys,.bottom:.keys,.media:.keys])
            result.details = [.left:ActionDetail(forward:KeyStroke(126),backward:KeyStroke(125)),
                              .bottom:slides,.media:ActionDetail(forward:KeyStroke(49))]
            // Premiere zooms its timeline with = and −, which move between layouts.
            if app.target.hasPrefix(Self.premiere) { result.bindings[.right] = nil }
        case .media:
            result = Profile(app.target,app.title,[Tool("Music","com.apple.Music"),timer,notes],
                             [.right:.tracks,.bottom:.tracks,.media:.play,.top:.tools])
        }
        return result
    }
    /// Gaming requires an explicit app selection, so it has no fixed template.
    /// Never overwrite existing tools or rules. Removing the exclusion restores them.
    package static func gaming(excluding app: Tool, in baseline: Config) -> Config? {
        guard baseline.error == nil, app.valid, app.target != "*", !app.target.contains(":") else { return nil }
        var draft = baseline
        if let index = draft.profiles.firstIndex(where:{ $0.id == app.target }) {
            draft.profiles[index].excluded = true
        } else {
            guard draft.profiles.count < 100 else { return nil }
            var game = Profile(app.target,app.title,baseline.profiles[0].tools)
            game.excluded = true
            draft.profiles.append(game)
        }
        return draft
    }

    package func draft(in baseline: Config, app: Tool? = nil) -> Config {
        var result = baseline
        let sample = template(for:app ?? apps[0])
        if let index = result.profiles.firstIndex(where: { $0.id == sample.id }) {
            result.profiles[index].tools = sample.tools
            for (trigger,action) in sample.bindings { result.assign(action,to:trigger,app:sample.id) }
        } else { result.profiles.append(sample) }
        // A gesture the preset replaces must not keep keys chosen for the old rule.
        for trigger in sample.bindings.keys { result.setDetail(sample.details?[trigger],for:trigger,app:sample.id) }
        for (trigger, action) in sample.bindings where Studio.edges.contains(trigger) && action != .off {
            result.update(trigger,app:sample.id,tuning:Tuning(key:.option,fresh:trigger.vertical,gain:1,inward:!trigger.vertical))
        }
        // The preset's own movements are kept for when Easy mode goes off.
        return baseline.usesEasy ? result.settingEasy(true) : result
    }
}

/// A read-only snapshot for reviewing a draft, independent of runtime settings.
/// No component of this snapshot enters a portable profile.
package struct RuleReadiness {
    package enum Sound { case off, unavailable, volumeOnly, volumeAndMute }
    package let helper: Bool
    package let display: Bool
    package let playback: Bool
    package let sound: Sound
    package let access: Bool
    package let keyboard: Bool

    package init(helper: Bool, display: Bool, playback: Bool, sound: Sound, access: Bool = true, keyboard: Bool = true) {
        self.access = access
        self.keyboard = keyboard
        self.helper = helper
        self.display = display
        self.playback = playback
        self.sound = sound
    }

    package func warnings(for row: BindingChange, in draft: Config) -> [String] {
        guard row.after.action != .off, row.trigger != .shortcut else { return [] }
        var notices = [String]()
        if !helper { notices.append("Trackpad input needs the bundled helper. Reinstall FLOW to use this gesture.") }
        // A corner tap that uses the same keys as the slide keeps its corner.
        if row.trigger == .right && draft.start >= 1 - draft.width &&
            PhysicalZones(draft,app:row.app).sideLimits(.right) == nil {
            notices.append("The top-right corner covers the entire start zone. Extend the zone lower in Gestures.")
        }
        switch row.after.action {
        case .keys where row.after.detail?.forward == nil, .shortcut where row.after.detail?.shortcut == nil:
            notices.append("Choose what this gesture runs in Gestures.")
        case .seek:
            notices.append(playback ? "Some players ignore 15-second skips." : "Media controls are unavailable. Choose another action.")
        case let action where action.needsAccess && !access:
            notices.append("Allow FLOW in System Settings › Privacy & Security › Accessibility to use this gesture.")
        case .keylight where !keyboard:
            notices.append("No adjustable keyboard light found. Choose another action.")
        case .brightness where !display:
            notices.append("No adjustable display. Check brightness in Controls.")
        case .tracks, .play:
            if !playback { notices.append("Media controls are unavailable. Choose another action.") }
        case .volume, .mute:
            switch sound {
            case .off: notices.append("Enable Sound in Controls to use this gesture.")
            case .unavailable: notices.append("Choose a sound output with adjustable volume.")
            case .volumeOnly where row.after.action == .mute:
                notices.append("This output supports volume changes but lacks mute. Choose another output.")
            default: break
            }
        default: break
        }
        return notices
    }
}

package struct BindingChange: Identifiable {
    package let trigger: Trigger
    let app: String
    package var id: String { trigger.rawValue }
    package let before: Match
    package let after: Match
    package let oldTuning: Tuning
    package let newTuning: Tuning
    package let actionChanged: Bool
    package let tuningChanged: Bool
    package let zoneChanged: Bool
    package var changed: Bool { zoneChanged || before != after || actionChanged || (trigger != .shortcut && (oldTuning != newTuning || tuningChanged)) }
    package init(trigger: Trigger, app: String, old: Config, new: Config) {
        self.trigger = trigger; self.app = app
        before = old.resolve(trigger,app:app)
        after = new.resolve(trigger,app:app)
        zoneChanged = trigger != .shortcut && after.action != .off &&
            (old.width != new.width || (trigger.vertical && (old.start != new.start || old.end != new.end)) ||
             (!trigger.isSpot && !trigger.needsKey && (old.excludeCorners == true) != (new.excludeCorners == true)))
        let source: Trigger = trigger == .media ? .bottom : trigger
        // A bottom double tap shares the swipe's key, but never its bend or gain.
        // Compare only the settings that can change this trigger's behavior.
        func effective(_ config:Config) -> Tuning {
            let mode = config.tuning(for:source,app:app)
            guard trigger.doubleTap else { return mode }
            let tap = mode.tapMode
            return Tuning(key:tap.key,fresh:tap.fresh,gain:1)
        }
        oldTuning = effective(old)
        newTuning = effective(new)
        let a = old.profiles.first { $0.id == app }
        let b = new.profiles.first { $0.id == app }
        actionChanged = a?.bindings[trigger] != b?.bindings[trigger]
        tuningChanged = trigger.doubleTap ? oldTuning != newTuning : a?.tuning?[source] != b?.tuning?[source]
    }
}

package struct ProfileImpact: Identifiable {
    package var id: String { profile.id }
    package let profile: Profile
    package let old: Profile?
    package let new: Profile?
    package let rows: [BindingChange]
    package let warnings: [String]
    package var changed: Bool { old != new || rows.contains(where:\.changed) }
    package var status: String {
        if old == nil { return new?.excluded == true ? "New · Excluded" : "New" }
        if new == nil { return "Removed" }
        if new?.excluded == true { return "Excluded" }
        return changed ? "Changes" : "Unchanged"
    }
    package init(_ profile: Profile, old baseline: Config, new draft: Config) {
        self.profile = profile
        old = baseline.profiles.first { $0.id == profile.id }
        new = draft.profiles.first { $0.id == profile.id }
        rows = Trigger.allCases.map { BindingChange(trigger:$0,app:profile.id,old:baseline,new:draft) }
        var notes = [String]()
        // Compare the destinations the picker will actually use, even when the
        // imported label changes only in case or whitespace.
        func label(_ tool: Tool) -> String {
            tool.title.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        }
        if let new {
            let previous = old?.tools ?? baseline.profiles[0].tools
            let groups = Dictionary(grouping:new.tools,by:label)
            for tool in new.tools {
                if let peers = groups[label(tool)], peers.count > 1, peers.first == tool {
                    notes.append("Multiple tools are named “\(tool.title)”. Give each a distinct name in Edit tools.")
                }
                if let prior = previous.first(where:{ label($0) == label(tool) && $0.target != tool.target }),
                   !previous.contains(tool) {
                    notes.append("“\(tool.title)” now opens a different target. Check \(prior.target) → \(tool.target) before saving.")
                }
            }
        }
        if old?.excluded == true && new?.excluded != true {
            notes.append("Removing this exclusion allows gestures in \(profile.name).")
        }
        if new == nil {
            notes.append("This app will use Default, including its tools.")
        } else if profile.excluded {
            notes.append("Gestures and the Quick Tools shortcut are off in this app, even with a pinned profile.")
        } else {
            let unguarded = rows.filter {
                Studio.edges.contains($0.trigger) && $0.after.action != .off &&
                $0.newTuning.key == nil && !$0.newTuning.usesTurn
            }
            if !unguarded.isEmpty {
                notes.append("Pointing can trigger " + unguarded.map { $0.trigger.rawValue.lowercased() }.joined(separator:", ") + ". Choose a modifier or inward turn in Gestures.")
            }
            if profile.id != "*" {
                let overrides = rows.filter { item in
                    baseline.profiles[0].bindings[item.trigger] != draft.profiles[0].bindings[item.trigger]
                        && profile.bindings[item.trigger] != nil
                }
                if !overrides.isEmpty {
                    notes.append("App rules override your Default edits for " + overrides.map { $0.trigger.rawValue }.joined(separator:", ") + ".")
                }
            }
            let blocked = rows.filter {
                profile.id != "*" && profile.bindings[$0.trigger] == .off &&
                draft.profiles[0].bindings[$0.trigger] != .off
            }
            if !blocked.isEmpty {
                notes.append("Disabled here despite Default rules for " + blocked.map { $0.trigger.rawValue }.joined(separator:", ") + ".")
            }
            if profile.tools.contains(where: { $0.shortcutName != nil }) {
                notes.append("Verify each shortcut in Shortcuts on this Mac. FLOW asks again before running it.")
            }
        }
        warnings = notes
    }
}

extension Config {
    package func addedShortcuts(comparedTo baseline: Config) -> [String] {
        profiles.flatMap { profile -> [String] in
            let saved = baseline.profiles.first { $0.id == profile.id }?.tools ?? []
            return profile.tools.compactMap { tool in
                guard let name = tool.shortcutName, !saved.contains(tool) else { return nil }
                return "\(profile.name)  ·  \(name)"
            } + addedCommands(profile,comparedTo:baseline)
        }
    }

    /// Direct shortcuts and key presses act without Quick Tools, so an import
    /// or restored backup must show each one before it can be saved.
    private func addedCommands(_ profile: Profile, comparedTo baseline: Config) -> [String] {
        // Compare what each rule runs. Saved keys can become active again when
        // only the action changes.
        func active(_ owner: Profile?, _ trigger: Trigger) -> ActionDetail? {
            guard let owner, let action = owner.bindings[trigger] else { return nil }
            return owner.details?[trigger]?.used(by:action)
        }
        let saved = baseline.profiles.first { $0.id == profile.id }
        return Trigger.allCases.compactMap { trigger in
            guard let detail = active(profile,trigger), detail != active(saved,trigger), let name = detail.caption else { return nil }
            return "\(profile.name)  ·  \(trigger.rawValue)  ·  \(detail.shortcut == nil ? "Press " : "")\(name)"
        }
    }

    package func globalChanges(comparedTo old: Config) -> [String] {
        var changes = [String]()
        func percent(_ x: Double) -> String { "\(Int((x * 100).rounded()))%" }
        func add(_ label: String, _ a: String, _ b: String) {
            if a != b { changes.append("\(label)  ·  \(a) → \(b)") }
        }
        func toggle(_ label: String, _ a: Bool, _ b: Bool) {
            add(label,a ? "On" : "Off",b ? "On" : "Off")
        }
        add("Default key",old.key.rawValue,key.rawValue)
        toggle("Fresh key",old.fresh,fresh)
        toggle("Easy mode",old.usesEasy,usesEasy)
        add("Edge width",percent(old.width),percent(width))
        add("Side zone","\(percent(old.start))–\(percent(old.end))","\(percent(start))–\(percent(end))")
        add("Sensitivity",percent(old.sensitivity),percent(sensitivity))
        toggle("Exclude three corners",old.excludeCorners == true,excludeCorners == true)
        toggle("Fine steps",old.precise,precise)
        toggle("Precision key",old.precisionChord == true,precisionChord == true)
        toggle("Flip vertical direction",old.flip,flip)
        toggle("Reverse tracks",old.reverse,reverse)
        toggle("Haptics",old.haptics,haptics)
        add("Haptic strength",old.effectiveHapticStyle,effectiveHapticStyle)
        add("Volume and brightness",old.applyOnLift == true ? "On lift" : "Live",
            applyOnLift == true ? "On lift" : "Live")
        toggle("Level meter",old.hud,hud)
        add("Meter style",old.hudStyle ?? "system",hudStyle ?? "system")
        toggle("Global shortcut",old.shortcut,shortcut)
        return changes
    }

    package func impacts(comparedTo baseline: Config) -> [ProfileImpact] {
        let ids = Set(profiles.map(\.id))
        return (profiles + baseline.profiles.filter { !ids.contains($0.id) }).map {
            ProfileImpact($0,old:baseline,new:self)
        }
    }
    /// A missing app falls back to Default and therefore loses its exclusion.
    /// Use the old names and identifiers so a renamed import stays recognizable.
    package func removedExclusions(from baseline:Config) -> [Profile] {
        let protected = Set(profiles.filter(\.excluded).map(\.id))
        return baseline.profiles.filter { $0.id != "*" && $0.excluded && !protected.contains($0.id) }
    }

    /// Keep a batch atomic when an import is near the 100-profile limit.
    package func preservingExclusions(from baseline:Config) -> Config? {
        var copy = self
        for profile in removedExclusions(from:baseline) {
            guard copy.keepExclusion(for:profile.id,baseline:baseline) else { return nil }
        }
        return copy.error == nil ? copy : nil
    }

    /// Reinstate a removed exclusion without reverting any other app or field.
    @discardableResult package mutating func keepExclusion(for app: String, baseline: Config) -> Bool {
        guard app != "*", let old = baseline.profiles.first(where:{ $0.id == app && $0.excluded }) else { return false }
        if let index = profiles.firstIndex(where:{ $0.id == app }) {
            profiles[index].excluded = true
        } else {
            guard profiles.count < 100 else { return false }
            profiles.append(old)
        }
        return true
    }

    /// Restrict a Default edge edit to an inheriting app, independently of its action.
    /// Global edits are separate. Restoring an inherited Default must restore the
    /// original behavior without freezing a global preference into a local override.
    package func activationTargets(_ edge: Trigger, baseline: Config) -> [Profile] {
        guard Studio.edges.contains(edge), profiles.first?.id == "*",
              baseline.profiles.first?.id == "*",
              profiles[0].tuning?[edge] != baseline.profiles[0].tuning?[edge],
              tuning(for:edge,app:"*") != baseline.tuning(for:edge,app:"*") else { return [] }
        if baseline.profiles[0].tuning?[edge] == nil &&
            (key != baseline.key || fresh != baseline.fresh || sensitivity != baseline.sensitivity) {
            return []
        }
        return profiles.dropFirst().filter { app in
            !app.excluded && app.tuning?[edge] == nil &&
                (app.bindings[edge] ?? profiles[0].bindings[edge] ?? .off) != .off
        }
    }

    @discardableResult package mutating func narrowActivation(_ edge: Trigger, to app: String, baseline: Config) -> Bool {
        guard activationTargets(edge,baseline:baseline).contains(where:{ $0.id == app }) else { return false }
        let desired = tuning(for:edge,app:"*")
        var result = self
        if let original = baseline.profiles[0].tuning?[edge] {
            result.update(edge,app:"*",tuning:original)
        } else {
            result.profiles[0].tuning?[edge] = nil
            if result.profiles[0].tuning?.isEmpty == true && baseline.profiles[0].tuning == nil {
                result.profiles[0].tuning = nil
            }
        }
        result.update(edge,app:app,tuning:desired)
        guard result.error == nil else { return false }
        self = result
        return true
    }

    /// Move only a changed Default action to one narrower scope. Other edits survive.
    @discardableResult package mutating func narrow(_ trigger: Trigger, to app: String, baseline: Config) -> Bool {
        guard app != "*", let index = profiles.firstIndex(where: { $0.id == app }),
              !profiles[index].excluded, profiles[index].bindings[trigger] == nil,
              let desired = profiles.first?.bindings[trigger],
              let original = baseline.profiles.first?.bindings[trigger], original != desired else { return false }
        let detail = profiles[0].details?[trigger]
        profiles[0].bindings[trigger] = original
        setDetail(baseline.profiles.first?.details?[trigger],for:trigger,app:"*")
        profiles[index].bindings[trigger] = desired
        setDetail(detail,for:trigger,app:app)
        return true
    }
}
