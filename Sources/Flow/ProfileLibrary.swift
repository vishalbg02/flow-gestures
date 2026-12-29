import SwiftUI
import ApplicationServices
import FlowCore

struct Profiles: View {
    @EnvironmentObject var m: Workspace

    enum Section:String,CaseIterable {
        case apps = "Apps", presets = "Presets", copies = "Snapshots"
    }
    @State var section = Section.apps
    @State private var installed = Set<String>()
    var body: some View {
        HStack(spacing:12) {
            CutTabs("Profile library",Section.allCases.map { ($0,$0.rawValue) },selection:$section)
                .help("Browse profiles by app, try suggested gestures in Presets or save a copy in Snapshots.")
            Spacer(minLength:0)
            Menu {
                Button("Review backup",systemImage:"clock.arrow.circlepath") { reviewBackup() }
                    .disabled(!m.canUndo)
                Divider()
                Button("Import…",systemImage:"square.and.arrow.down") { m.importFile() }
                Button("Export…",systemImage:"square.and.arrow.up") { m.exportFile() }
            } label: {
                Image(systemName:"ellipsis").font(.system(size:14,weight:.bold)).frame(width:18)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().paperMenu()
                .accessibilityLabel("Backup, import and export")
                .help("Review your previous settings, import a file or export your profiles. Exports include links and shortcuts.")
            Button("Add app…",systemImage:"plus") { m.addProfile() }.buttonStyle(PrimaryButton())
                .help("Choose a Mac app to give it custom gestures or turn FLOW off there. You can review changes before saving.")
        }
        switch section {
        case .apps:
            if m.config.profiles.count == 1 {
                VStack(alignment:.leading,spacing:6) {
                    Text("One profile for all your apps")
                        .font(Ink.title(19)).accessibilityAddTraits(.isHeader)
                    Text("A profile saves your gestures and Quick Tools. Choose Add app to customize one app or turn FLOW off there.")
                        .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                }.padding(.horizontal,3).padding(.top,4)
            } else if m.pinned == nil {
                Text("Each profile saves gestures and Quick Tools. FLOW switches profiles when you switch apps.")
                    .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            }
            ProfileResultsView()
        case .presets:
            VStack(alignment:.leading,spacing:6) {
                Text("Start with a preset").font(Ink.title(19)).accessibilityAddTraits(.isHeader)
                Text("A preset suggests gestures for an app. Pick one to review and adjust it before saving.")
                    .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            }.padding(.horizontal,3).padding(.top,4)
            presets
        case .copies:
            Text("A snapshot saves a copy of your profiles on this Mac. Make one before editing so you can go back later.")
                .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            ProfileSnapshotView(review:{ value in review(value,selected:"*") },expanded:true)
        }
        if section == .copies {
            Text("Exports include app names, links and shortcuts. Only share them with people you trust.")
                .foregroundStyle(.soft)
        }
    }

    private var presets: some View {
        VStack(alignment:.leading,spacing:14) {
            VStack(spacing:0) {
                ForEach(ProfilePreset.allCases) { preset in
                    let found = preset.apps.filter { installed.contains($0.target) }
                    let app = found.first ?? preset.apps[0]
                    if found.count > 1 {
                        Menu {
                            ForEach(found) { app in
                                Button(app.title) { review(preset.draft(in:m.config,app:app),selected:app.target) }
                            }
                        } label: {
                            presetRow(preset.rawValue,subtitle:"Choose an app…",preview:preset,app:app)
                        }.menuStyle(.button).buttonStyle(PaperPress(shape:Rectangle())).menuIndicator(.hidden)
                            .help("Choose an app and preview its changes")
                    } else {
                        Button { review(preset.draft(in:m.config,app:app),selected:app.target) } label: {
                            presetRow(preset.rawValue,subtitle:app.title,preview:preset,app:app)
                        }.buttonStyle(PaperPress(shape:Rectangle()))
                            .help(found.isEmpty ? "Preview changes for \(app.title), which wasn’t found on this Mac" : "Preview \(app.title) changes")
                    }
                    PaperLine()
                }
                Button { reviewGame() } label: { presetRow("Gaming",subtitle:"Choose a game…") }
                    .buttonStyle(PaperPress(shape:Rectangle()))
                    .help("Choose an app to exclude from gestures and the Quick Tools shortcut")
            }.background(FlowSurface()).clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
            Text("Study, Presentation and Video editing press the app’s standard keys. These and Development need permission in System Settings.")
                .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true).padding(.horizontal,3)
        }.onAppear {
            installed = Set(ProfilePreset.allCases.flatMap(\.apps).map(\.target).filter {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) != nil
            })
        }
    }

    /// Shows what the preset would do before anything is opened for review.
    private func presetRow(_ title: String, subtitle: String, preview: ProfilePreset? = nil, app: Tool? = nil) -> some View {
        let draft = app.flatMap { preview?.draft(in:m.config,app:$0) }
        return HStack(spacing:16) {
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(Ink.title(14)).lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle).font(.callout).foregroundStyle(.soft).lineLimit(1)
            }.frame(width:132,alignment:.leading)
            if let draft, let profile = draft.profiles.first(where:{ $0.id == app?.target }) {
                EdgeSummary(profile:profile,config:draft)
            } else {
                Text("Gaming turns off gestures and the keyboard shortcut for the game you choose.")
                    .font(.system(size:12)).foregroundStyle(.soft).multilineTextAlignment(.leading)
                    .frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
            }
            Image(systemName:"chevron.right").font(.system(size:12,weight:.bold)).foregroundStyle(.soft).accessibilityHidden(true)
        }.padding(.horizontal,18).frame(minHeight:62).contentShape(Rectangle())
    }

    private func reviewGame() {
        guard let app = m.chooseApp() else { return }
        guard let draft = ProfilePreset.gaming(excluding:app,in:m.config) else {
            m.issue = m.config.profiles.count >= 100 ? "Remove a profile before adding another app." : "Choose a Mac app with a valid bundle identifier."
            return
        }
        guard draft != m.config else {
            m.notice = "\(app.title) is already excluded. Its saved rules are unchanged."
            return
        }
        review(draft,selected:app.target)
    }

    private func review(_ value: Config, selected: String) {
        m.stop()
        m.picker = nil
        m.selected = selected
        m.editorTab = 3
        m.draft = value
    }

    private func reviewBackup() {
        do {
            let previous = try Storage.load(m.store.backup)
            review(previous,selected:"*")
        } catch {
            m.issue = "Couldn’t read the previous settings. \(error.localizedDescription)"
        }
    }
}

struct ExclusionReview:View {
    let baseline:Config
    @Binding var value:Config

    var body:some View {
        let affected = value.removedExclusions(from:baseline)
        if !affected.isEmpty {
            let restored = value.preservingExclusions(from:baseline)
            VStack(alignment:.leading,spacing:8) {
                Label(affected.count == 1 ? "One app would lose its exclusion" :
                    "\(affected.count) apps would lose their exclusions",systemImage:"exclamationmark.triangle.fill")
                    .font(.headline).foregroundStyle(.warning)
                Text("Gestures and the Quick Tools shortcut could work in these apps again. Removing a profile makes the app follow Default.")
                    .fixedSize(horizontal:false,vertical:true)
                ForEach(affected) { app in
                    VStack(alignment:.leading,spacing:2) {
                        Text(app.name).bold().fixedSize(horizontal:false,vertical:true)
                        Text(app.id).font(.caption).foregroundStyle(.soft)
                            .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                    }
                }
                Button(affected.count == 1 ? "Keep excluded" : "Keep all exclusions") {
                    if let restored { value = restored }
                }.buttonStyle(.quiet).disabled(restored == nil)
                    .help("Keep gestures and the Quick Tools shortcut off in these apps when you save.")
                if restored == nil {
                    Text("Check the draft and the 100-profile limit. You can restore individual exclusions below.")
                        .font(.callout).fixedSize(horizontal:false,vertical:true)
                }
            }.padding(12).padding(.leading,6).frame(maxWidth:.infinity,alignment:.leading)
                .background(FlowSurface(radius:12)).overlay(alignment:.leading) { Ink.amber.frame(width:5) }
                .clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
        }
    }
}

struct ProfileReviewView: View {
    @EnvironmentObject private var m: Workspace
    @Binding var value: Config
    @Binding var selected: String
    @Binding var tab: Int
    @State private var filter: Trigger?
    @State private var choosingApps = false
    private struct FullDraft {
        let original: Config
        let selection: Config
        let app: String
        var limit: String? = nil
    }
    @State private var fullDraft: FullDraft?
    @State private var replacement: FullDraft?
    @State private var repairError: String?

    private func replace(_ repair: ProfileRepair) {
        let original = value
        let baseline = m.config
        guard let app = m.chooseApp() else { return }
        guard value == original, m.config == baseline else {
            repairError = ProfileRepair.Failure.stale.rawValue
            return
        }
        let result = repair.replacing(with:app,in:value,local:baseline,installed:{
            NSWorkspace.shared.urlForApplication(withBundleIdentifier:$0) != nil
        })
        switch result {
        case .failure(let issue): repairError = issue.rawValue
        case .success(let proposal):
            replacement = FullDraft(original:value,selection:proposal,app:selected,
                                    limit:"\(repair.source.title) → \(app.title)")
            value = proposal
            switch repair {
            case .app: selected = app.target
            case .tool(let profile,_): selected = profile.id
            }
            filter = nil
        }
    }

    private var readiness: RuleReadiness {
        let sound: RuleReadiness.Sound
        if !m.sound.enabled { sound = .off }
        else if let current = m.sound.current { sound = current.canMute ? .volumeAndMute : .volumeOnly }
        else { sound = .unavailable }
        return RuleReadiness(
            helper:FileManager.default.isExecutableFile(atPath:Bundle.main.bundlePath+"/Contents/Helpers/ContactSource"),
            display:m.light != nil,playback:Playback.available,sound:sound,
            access:SystemAccess.trusted(),keyboard:KeyboardLight.available
        )
    }

    private func appChecks(_ device: RuleReadiness) -> [String] {
        var checks = [String]()
        if !device.helper {
            checks.append("Trackpad helper missing. Use Quick Tools from the menu bar.")
        }
        if !device.display { checks.append("Brightness unavailable.") }
        if !device.playback { checks.append("Media controls unavailable.") }
        switch device.sound {
        case .off: checks.append("Sound controls are off for this session.")
        case .unavailable: checks.append("No writable sound output detected.")
        case .volumeOnly: checks.append("Mute unavailable on the selected output.")
        case .volumeAndMute: break
        }
        if m.stabilize && !SystemAccess.trusted() { checks.append("Pointer stabilization needs permission in System Settings.") }
        if value.shortcut && m.shortcutState == .unavailable {
            checks.append("Keyboard shortcut unavailable. Open Quick Tools from the menu bar.")
        }
        if m.pinned != nil { checks.append("A pinned profile overrides automatic selection until you unpin it. Exclusions still apply.") }
        return checks
    }

    var body: some View {
        let device = readiness
        let impacts = value.impacts(comparedTo:m.config)
        let changes = value.globalChanges(comparedTo:m.config)
        let shortcuts = value.addedShortcuts(comparedTo:m.config)
        let choices = ProfileSelection(draft:value,local:m.config)
        VStack(alignment:.leading,spacing:12) {
            DraftComparisonView(impacts:impacts,baseline:m.config,draft:$value,selected:$selected,
                                tab:$tab,filter:$filter,pinned:m.pinned != nil)
            Text("Saving applies all changes. You can undo them in Settings.").foregroundStyle(.soft)
                .fixedSize(horizontal:false,vertical:true)
            ExclusionReview(baseline:m.config,value:$value)
            if let last = replacement, last.selection == value {
                HStack {
                    Label(last.limit ?? "Replacement ready for review",systemImage:"arrow.triangle.2.circlepath")
                        .fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button("Undo replacement") {
                        value = last.original
                        selected = last.app
                        replacement = nil
                        filter = nil
                    }.buttonStyle(.quietSmall)
                }
            }
            if let previous = fullDraft, previous.selection == value {
                HStack {
                    Label(previous.limit ?? "Reviewing selected apps only",systemImage:"checkmark.circle")
                        .fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button(previous.limit == nil ? "Restore full draft" : "Undo limit") {
                        value = previous.original
                        selected = previous.app
                        fullDraft = nil
                        filter = nil
                    }.buttonStyle(.quietSmall)
                }
            } else if !choices.entries.isEmpty {
                HStack {
                    Button("Choose apps…") { choosingApps = true }.buttonStyle(.quietSmall)
                        .help("Apply only the app changes you select. Your current Default profile and other apps stay as they are.")
                    Text("Keep your local defaults and other apps.").foregroundStyle(.soft)
                }
            }
            if value.error == nil {
                ForEach(Studio.edges) { edge in
                    let targets = value.activationTargets(edge,baseline:m.config)
                    if !targets.isEmpty { activationScope(edge,targets:targets) }
                }
            }
            if value == m.config { Text("No changes to save. Choose a gesture to compare apps.") }
            if !shortcuts.isEmpty {
                Text("Review in Apple Shortcuts").font(.headline)
                ForEach(shortcuts.indices,id:\.self) { i in Text(shortcuts[i]).textSelection(.enabled) }
                Text("A local shortcut with the same name can perform different actions. Check each one before saving.").foregroundStyle(.soft)
            }
            if !changes.isEmpty {
                Text("Across all apps").font(.headline)
                ForEach(changes,id:\.self) { Text($0) }
            }
            VStack(alignment:.leading,spacing:9) {
                PaperLine().padding(.bottom,3)
                Text("On this Mac").font(Ink.title(14)).accessibilityAddTraits(.isHeader)
                Text("Top-right double tap takes priority. Device access and macOS permissions stay local.").foregroundStyle(.soft)
                    .fixedSize(horizontal:false,vertical:true)
                ForEach(appChecks(device),id:\.self) { text in
                    Label(text,systemImage:"info.circle").font(.callout)
                }
            }
            HStack {
                Text(filter.map { $0.rawValue + " details" } ?? "All changes").font(Ink.title(14))
                Spacer()
                if filter != nil { Button("Show all changes") { filter = nil }.buttonStyle(.quietSmall) }
            }
            let ordered = impacts.filter { $0.id == selected } + impacts.filter { $0.id != selected }
            LazyVStack(alignment:.leading,spacing:12) {
                ForEach(ordered) { impact in
                    review(impact,device:device)
                }
            }
        }
        .alert("Couldn’t replace app",isPresented:Binding(get:{ repairError != nil },set:{ if !$0 { repairError = nil } })) {
            Button("OK") { repairError = nil }
        } message: { Text(repairError ?? "") }
        .sheet(isPresented:$choosingApps) {
            ProfileSelectionView(choices:choices,pinned:m.pinned) { proposal,app in
                fullDraft = FullDraft(original:value,selection:proposal,app:selected)
                value = proposal
                selected = app
                filter = nil
            }
        }
    }

    private func activationScope(_ edge: Trigger, targets: [Profile]) -> some View {
        let mode = value.tuning(for:edge,app:"*")
        return VStack(alignment:.leading,spacing:5) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("Default · \(edge.rawValue)").font(.headline)
                    Text(detail(mode,for:edge)).foregroundStyle(.soft)
                }
                Spacer()
                Menu("Limit activation to…") {
                    ForEach(targets) { app in
                        Button(targets.contains(where:{ $0.id != app.id && $0.name == app.name }) ?
                               "\(app.name) · \(app.id)" : app.name) {
                            var proposal = value
                            guard proposal.narrowActivation(edge,to:app.id,baseline:m.config) else { return }
                            fullDraft = FullDraft(original:value,selection:proposal,app:selected,
                                                  limit:"\(edge.rawValue) activation limited to \(app.name)")
                            value = proposal
                            selected = app.id
                            filter = nil
                        }
                    }
                }.fixedSize().paperMenu()
                    .help("Change how this gesture starts and how sensitive it is for one app. Keep the previous Default settings for this edge.")
            }
            Text("Choose one app for this activation and sensitivity. Other edits stay in the draft.")
                .font(.callout).fixedSize(horizontal:false,vertical:true)
            if edge == .bottom {
                Text("Bottom double taps share this edge’s key setting.")
                    .font(.callout).foregroundStyle(.soft)
            }
        }.padding(12).background(FlowSurface(radius:12))
    }

    private func review(_ impact: ProfileImpact, device: RuleReadiness) -> some View {
        let profile = impact.profile
        let rows = impact.rows.filter { row in
            if let filter { return row.trigger == filter }
            return row.changed
        }
        return VStack(alignment:.leading,spacing:8) {
            PaperLine()
            HStack {
                Text(profile.name).font(Ink.title(14))
                Text(impact.status).foregroundStyle(.soft)
                Spacer()
                if impact.old?.excluded == true && impact.new?.excluded != true {
                    Button("Keep excluded") {
                        value.keepExclusion(for:profile.id,baseline:m.config)
                    }.buttonStyle(.quietSmall).disabled(impact.new == nil && value.profiles.count == 100)
                        .help("Keep gestures and the Quick Tools shortcut off in this app.")
                }
                if impact.new != nil {
                    Button("Edit gestures") { selected = profile.id; tab = 0 }.buttonStyle(.ink)
                        .help("Change the gestures in this profile before saving the draft.")
                }
            }
            if profile.id != "*" {
                Text(profile.id).font(.caption).foregroundStyle(.soft).textSelection(.enabled)
                if let incoming = impact.new, NSWorkspace.shared.urlForApplication(withBundleIdentifier:profile.id) == nil {
                    Label("Missing app. The profile won’t match automatically.",systemImage:"exclamationmark.triangle").foregroundStyle(.warning)
                    let repair = ProfileRepair.app(incoming)
                    if repair.canReplace(in:m.config) {
                        Button("Choose another app…") { replace(repair) }.buttonStyle(.quietSmall)
                            .accessibilityLabel("Choose another app for \(incoming.name)")
                        Text("Move this profile’s rules and Quick Tools to an app without a profile. Review the new target before saving.")
                            .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }
            ForEach(impact.warnings,id:\.self) { message in
                Label(message,systemImage:"info.circle").font(.callout).foregroundStyle(.soft)
            }
            if let new = impact.new, impact.old?.tools != new.tools {
                if let old = impact.old {
                    Text("Was  ·  " + old.tools.map(\.title).joined(separator:"  ·  ")).foregroundStyle(.soft)
                }
                ForEach(new.tools.indices,id:\.self) { i in
                    let item = new.tools[i]
                    HStack {
                        Text(item.title).bold()
                        Text(item.shortcutName == nil ? item.target : "Apple Shortcut").foregroundStyle(.soft).textSelection(.enabled)
                        if m.target(item) == nil { missingTool(item,in:new) }
                    }.font(.callout)
                }
                Button("Edit tools") { selected = profile.id; tab = 1 }.buttonStyle(.ink)
                    .help("Choose what appears in Quick Tools for this profile.")
            } else if let new = impact.new {
                ForEach(new.tools.indices,id:\.self) { i in
                    if m.target(new.tools[i]) == nil {
                        HStack {
                            Text(new.tools[i].title).bold()
                            Text(new.tools[i].target).foregroundStyle(.soft).textSelection(.enabled)
                            missingTool(new.tools[i],in:new)
                        }.font(.callout)
                    }
                }
            }
            ForEach(rows) { row in
                binding(row,profile:profile,device:device)
            }
        }
    }

    @ViewBuilder private func missingTool(_ item:Tool, in profile:Profile) -> some View {
        let repair = ProfileRepair.tool(profile,item)
        Text("Unavailable").foregroundStyle(.warning).fixedSize()
        if repair.canReplace(in:m.config) {
            Button("Replace…") { replace(repair) }.buttonStyle(.quietSmall)
                .accessibilityLabel("Replace \(item.title) in \(profile.name) Quick Tools")
                .help("Choose a local app for this slot in the draft.")
                .fixedSize()
        }
    }

    private func binding(_ row: BindingChange, profile: Profile, device: RuleReadiness) -> some View {
        let options = value.profiles.filter { $0.id != "*" && !$0.excluded && $0.bindings[row.trigger] == nil }
        return VStack(alignment:.leading,spacing:4) {
            HStack {
                Text(row.trigger.rawValue)
                Spacer()
                Text(row.before.title).foregroundStyle(.soft)
                Image(systemName:"arrow.right")
                Text(row.after.title).bold()
            }
            HStack {
                Text(row.before.reason == row.after.reason ? row.after.reason : row.before.reason + " → " + row.after.reason)
                    .font(.callout).foregroundStyle(.soft)
                Spacer()
                if row.actionChanged && profile.id == "*" && !options.isEmpty {
                    Menu("Limit action to…") {
                        ForEach(options) { app in
                            Button(app.name) {
                                if value.narrow(row.trigger,to:app.id,baseline:m.config) { selected = app.id }
                            }
                        }
                    }.fixedSize().paperMenu().help("Restore the Default action and apply the change only to an app that inherits it.")
                }
            }
            if row.trigger != .shortcut, row.oldTuning != row.newTuning || row.tuningChanged {
                Text("\(detail(row.oldTuning,for:row.trigger)) → \(detail(row.newTuning,for:row.trigger))").font(.callout)
            }
            if row.zoneChanged {
                Text("The starting area changed for this gesture.").font(.callout).foregroundStyle(.soft)
            }
            ForEach(device.warnings(for:row,in:value),id:\.self) { message in
                Label(message,systemImage:"exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.warning).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(10).background(FlowSurface(radius:10))
    }

    private func detail(_ tuning: Tuning, for trigger: Trigger) -> String {
        if trigger.doubleTap {
            return tuning.key.map { (tuning.fresh ? "Fresh " : "") + $0.rawValue + " + Tap twice" } ?? "Tap twice"
        }
        return "\(tuning.caption) · \(Int((tuning.gain * 100).rounded()))%"
    }
}
