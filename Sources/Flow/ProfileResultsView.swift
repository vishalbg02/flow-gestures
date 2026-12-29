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
                Image(systemName:"magnifyingglass").foregroundStyle(.soft).accessibilityHidden(true)
                TextField("Find an app, tool, gesture or action",text:$search.query)
                    .textFieldStyle(.plain).font(.system(size:14))
                    .help("Search by app name or combine a gesture and action, like “right volume”.")
                Text("\(results.count) of \(m.config.profiles.count)").monospacedDigit()
                    .foregroundStyle(.soft)
                    .accessibilityLabel("\(results.count) of \(m.config.profiles.count) profiles")
            }.padding(.horizontal,13).frame(height:38).background { FlowSurface(radius:9) }
            HStack {
                Picker("Gesture",selection:$search.trigger) {
                    Text("All gestures").tag(nil as Trigger?)
                    ForEach(Trigger.allCases) { trigger in
                        Text(ProfileSearch.Rule.title(trigger)).tag(Optional(trigger))
                    }
                }.labelsHidden().fixedSize().paperMenu().disabled(search.scope == .excluded)
                    .help("Choose a gesture to see what it does in each profile.")
                Picker("Filter profiles",selection:$search.scope) {
                    ForEach(ProfileSearch.Scope.allCases,id:\.self) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }.labelsHidden().fixedSize().paperMenu()
                    .help("Custom actions are set for one app. Inherited actions follow Default. Excluded apps have gestures and the Quick Tools shortcut turned off.")
                    .onChange(of:search.scope) { _,scope in
                        if scope == .excluded { search.trigger = nil }
                    }
                Spacer(minLength:0)
                Button("Clear filters") { search = ProfileSearch() }.buttonStyle(.quietSmall)
                    .disabled(search == ProfileSearch())
                    .help("Show every profile again. Your saved settings stay the same.")
            }
            }
            if let pin = m.config.profiles.first(where:{ $0.id == m.pinned }) {
                Label("Showing saved rules. Your \(pin.name) pin overrides them except in excluded apps.",systemImage:"pin")
                    .font(.callout).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
            }
            if results.isEmpty {
                VStack(alignment:.leading,spacing:6) {
                    Text("No matching profiles").font(Ink.title(16))
                    Text("Try an app name or clear the filters to see every profile.").foregroundStyle(.soft)
                }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(FlowSurface())
            } else {
                // One sheet of rows, so apps compare at a glance.
                LazyVStack(spacing:0) {
                    ForEach(results) { result in
                        if result.id != results.first?.id { PaperLine() }
                        row(result)
                    }
                }.background(FlowSurface())
            }
        }
    }

    private func row(_ result: ProfileSearch.Result) -> some View {
        let profile = result.profile
        let pinned = m.pinned == profile.id
        let open = expanded == profile.id
        let app = profile.id == "*" ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:profile.id)
        return VStack(alignment:.leading,spacing:12) {
            HStack(spacing:12) {
                Group {
                    if profile.id == "*" { FlowMark().padding(3) }
                    else if let app { Image(nsImage:NSWorkspace.shared.icon(forFile:app.path)).resizable().scaledToFit() }
                    else { Image(systemName:"app.dashed").font(.title2).foregroundStyle(.soft) }
                }.frame(width:32,height:32).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:7) {
                        Text(profile.name).font(.system(size:15,weight:.bold)).lineLimit(1).help(profile.name)
                            .accessibilityAddTraits(.isHeader)
                        if pinned {
                            Image(systemName:"pin.fill").font(.system(size:11)).foregroundStyle(.ink).accessibilityLabel("Pinned")
                        }
                    }
                    if profile.id == "*" {
                        Text("Used in apps without their own profile").font(.callout)
                            .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                    } else if app == nil {
                        Text("Missing app").font(.callout).foregroundStyle(.warning)
                            .help("FLOW can’t find this app on your Mac, so it can’t switch to this profile automatically.")
                    } else if !profile.tools.isEmpty {
                        let names = profile.tools.map(\.title).joined(separator:", ")
                        Text(names).font(.callout).foregroundStyle(.soft).lineLimit(1).help(names)
                            .accessibilityLabel("Quick Tools, " + names)
                    }
                }
                Spacer(minLength:8)
                if m.config.profiles.count > 1 || pinned {
                    Button(pinned ? "Unpin" : "Pin") {
                        m.pinned = pinned ? nil : profile.id
                    }.buttonStyle(.quietSmall).disabled(profile.excluded || m.runtime.running || m.live)
                        .accessibilityLabel((pinned ? "Unpin " : "Pin ") + profile.name)
                        .help(pinned ? "Use each app’s own profile again." : "Use this profile everywhere except in excluded apps.")
                }
                Button("Edit") { m.selected = profile.id; m.edit() }.buttonStyle(.quietSmall)
                    .accessibilityLabel("Edit " + profile.name)
                    .help(profile.id == "*" ? "Set gestures and Quick Tools for apps without profiles. Apps that inherit an action follow your changes too." :
                        "Adjust this app’s gestures and Quick Tools or turn FLOW off for this app.")
            }
            if profile.excluded {
                Label("Gestures and the keyboard shortcut are off in this app.",systemImage:"nosign")
                    .font(.system(size:12)).foregroundStyle(.soft)
            } else {
                DisclosureGroup(isExpanded:Binding(get:{ open },set:{ expanded = $0 ? profile.id : "" })) {
                    VStack(alignment:.leading,spacing:9) {
                        ForEach(Trigger.allCases) { trigger in
                            PaperLine()
                            binding(ProfileSearch.Rule(trigger,profile:profile,config:m.config))
                        }
                        if profile.id != "*" {
                            Text(profile.id).font(.caption).foregroundStyle(.soft).textSelection(.enabled)
                        }
                    }.padding(.top,8)
                } label: {
                    if let preview = result.preview, !open, search != ProfileSearch() {
                        binding(preview)
                    } else {
                        EdgeSummary(profile:profile,config:m.config)
                            .help(open ? "Hide this profile’s actions." : "See what each gesture and the keyboard shortcut do in this profile.")
                    }
                }.disclosureGroupStyle(PaperDisclosure())
                if profile.id == "*" && m.config.profiles.count == 1 {
                    HStack(spacing:10) {
                        Button("Change gestures",systemImage:"hand.draw") {
                            m.selected = profile.id
                            m.page = .gestures
                        }.help("Choose what each trackpad gesture does across your apps.")
                        Button("Manage tools",systemImage:"square.grid.2x2") {
                            m.selected = profile.id
                            m.page = .tools
                        }.help("Choose the apps, links and shortcuts that appear in Quick Tools.")
                    }.buttonStyle(.quiet).padding(.top,2)
                }
            }
        }.padding(.horizontal,18).padding(.vertical,14)
    }

    private func binding(_ rule: ProfileSearch.Rule) -> some View {
        HStack {
            EdgeGlyph(edge:rule.trigger,action:rule.action).frame(width:32,alignment:.leading)
            VStack(alignment:.leading,spacing:3) {
                Text("\(ProfileSearch.Rule.title(rule.trigger)) → \(rule.title)").fontWeight(.medium)
                if !rule.instruction.isEmpty {
                    Text(rule.instruction.replacingOccurrences(of:"Fresh ",with:"Press ")).font(.callout).foregroundStyle(.soft)
                }
            }
            Spacer()
            if rule.origin != "Default" {
                Text(rule.origin).font(.callout).foregroundStyle(.soft)
                    .help(rule.origin == "Inherited" ? "This action follows Default. Changing the Default action changes it here too." :
                        "This action is set for this app. Changes to the Default action won’t affect it.")
            }
        }.accessibilityElement(children:.combine)
    }
}
