import SwiftUI
import FlowCore

struct ProfileResultsView: View {
    @EnvironmentObject private var m: Workspace
    @State var search = ProfileSearch()
    @State var expanded: String?

    var body: some View {
        let results = search.results(in:m.config,pinned:m.pinned)
        VStack(alignment:.leading,spacing:12) {
            if m.config.profiles.count > 4 || search != ProfileSearch() {
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Find an app, tool, gesture or action",text:$search.query)
                    .textFieldStyle(.plain).font(.system(size:14))
                    .help("Search by app name or combine a gesture and action, like “right volume”.")
                Text("\(results.count) of \(m.config.profiles.count)").monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(results.count) of \(m.config.profiles.count) profiles")
            }.padding(.horizontal,13).frame(height:40).background { FlowSurface(radius:11) }
            HStack {
                Picker("Gesture",selection:$search.trigger) {
                    Text("All gestures").tag(nil as Trigger?)
                    ForEach(Trigger.allCases) { trigger in
                        Text(ProfileSearch.Rule.title(trigger)).tag(Optional(trigger))
                    }
                }.labelsHidden().disabled(search.scope == .excluded)
                    .help("Choose a gesture to see what it does in each profile.")
                Picker("Filter profiles",selection:$search.scope) {
                    ForEach(ProfileSearch.Scope.allCases,id:\.self) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }.labelsHidden()
                    .help("Custom actions are set for one app. Inherited actions follow Default. Excluded apps have gestures and the Quick Tools shortcut turned off.")
                    .onChange(of:search.scope) { _,scope in
                        if scope == .excluded { search.trigger = nil }
                    }
                Button("Clear filters") { search = ProfileSearch() }
                    .disabled(search == ProfileSearch())
                    .help("Show every profile again. Your saved settings stay the same.")
            }
            }
            if let pin = m.config.profiles.first(where:{ $0.id == m.pinned }) {
                Label("Showing saved rules. Your \(pin.name) pin overrides them except in excluded apps.",systemImage:"pin")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if results.isEmpty {
                Card {
                    Label("No matching profiles",systemImage:"magnifyingglass").font(.headline)
                    Text("Try an app name or clear the filters to see every profile.").foregroundStyle(.secondary)
                }
            }
            LazyVStack(spacing:10) {
                ForEach(results) { result in
                    row(result)
                }
            }
        }
    }

    private func row(_ result: ProfileSearch.Result) -> some View {
        let profile = result.profile
        let pinned = m.pinned == profile.id
        let app = profile.id == "*" ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:profile.id)
        return Card {
            HStack(spacing:10) {
                if profile.id == "*" {
                    Image(nsImage:Brand.icon).resizable().scaledToFit().frame(width:33,height:33).accessibilityHidden(true)
                } else if let app {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:app.path)).resizable().scaledToFit()
                        .frame(width:33,height:33).accessibilityHidden(true)
                } else {
                    Image(systemName:"app.dashed").font(.title2).frame(width:33,height:33).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                if pinned {
                    Image(systemName:"pin.fill").foregroundStyle(Color.accentColor).accessibilityLabel("Pinned")
                }
                VStack(alignment:.leading,spacing:3) {
                    Text(profile.name).font(.system(size:16,weight:.semibold)).lineLimit(1).help(profile.name)
                        .accessibilityAddTraits(.isHeader)
                    if profile.id == "*" {
                        Text("Used in apps without their own profile").font(.callout)
                            .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }
                if profile.id != "*" && app == nil {
                    Text("Missing app").foregroundStyle(.orange)
                        .help("FLOW can’t find this app on your Mac, so it can’t switch to this profile automatically.")
                }
                Spacer()
                if m.config.profiles.count > 1 || pinned {
                Button(pinned ? "Unpin" : "Pin") {
                    m.pinned = pinned ? nil : profile.id
                }.disabled(profile.excluded || m.runtime.running || m.live)
                    .accessibilityLabel((pinned ? "Unpin " : "Pin ") + profile.name)
                    .help(pinned ? "Use each app’s own profile again." : "Use this profile everywhere except in excluded apps.")
                }
                Button("Edit") { m.selected = profile.id; m.edit() }.controlSize(.large)
                    .accessibilityLabel("Edit " + profile.name)
                    .help(profile.id == "*" ? "Set gestures and Quick Tools for apps without profiles. Apps that inherit an action follow your changes too." :
                        "Adjust this app’s gestures and Quick Tools or turn FLOW off for this app.")
            }
            Divider()
            if profile.excluded {
                Label("Gestures and the keyboard shortcut are off in this app.",systemImage:"pause.circle")
                    .foregroundStyle(.secondary)
            } else {
                DisclosureGroup(isExpanded:Binding(get:{ expanded == profile.id },set:{ expanded = $0 ? profile.id : "" })) {
                    ForEach(Trigger.allCases) { trigger in
                        Divider()
                        binding(ProfileSearch.Rule(trigger,profile:profile,config:m.config))
                    }
                    if profile.id != "*" {
                        Text(profile.id).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                } label: {
                    if let preview = result.preview, expanded != profile.id {
                        binding(preview)
                    } else {
                        Text("Gestures and shortcuts").font(.body.weight(.medium))
                            .help(expanded == profile.id ? "Hide this profile’s actions." : "See what each gesture and the keyboard shortcut do in this profile.")
                    }
                }
                if !profile.tools.isEmpty {
                    let names = profile.tools.map(\.title).joined(separator:"  ·  ")
                    Label(names,systemImage:Action.tools.icon).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(expanded == profile.id ? nil : 1).help(names)
                        .accessibilityLabel("Quick Tools, " + names)
                }
                if profile.id == "*" && m.config.profiles.count == 1 {
                    HStack(spacing:20) {
                        Button("Change gestures",systemImage:"hand.draw") {
                            m.selected = profile.id
                            m.page = .gestures
                        }.help("Choose what each trackpad gesture does across your apps.")
                        Button("Manage tools",systemImage:"square.grid.2x2") {
                            m.selected = profile.id
                            m.page = .tools
                        }.help("Choose the apps, links and shortcuts that appear in Quick Tools.")
                    }.buttonStyle(.link).padding(.top,6)
                }
            }
        }
    }

    private func binding(_ rule: ProfileSearch.Rule) -> some View {
        HStack {
            Image(systemName:rule.action.icon).foregroundStyle(Color.accentColor)
                .frame(width:22).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:3) {
                Text("\(ProfileSearch.Rule.title(rule.trigger)) → \(rule.action.rawValue)").fontWeight(.medium)
                if !rule.instruction.isEmpty {
                    Text(rule.instruction.replacingOccurrences(of:"Fresh ",with:"Press ")).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if rule.origin != "Default" {
                Text(rule.origin).font(.callout).foregroundStyle(.secondary)
                    .help(rule.origin == "Inherited" ? "This action follows Default. Changing the Default action changes it here too." :
                        "This action is set for this app. Changes to the Default action won’t affect it.")
            }
        }.accessibilityElement(children:.combine)
    }
}
