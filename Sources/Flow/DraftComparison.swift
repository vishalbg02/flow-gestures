import SwiftUI
import FlowCore

/// Compare saved rules independently of session permissions or pins. Every
/// adjustment is confined to one assignment in the editor's unsaved draft.
struct DraftComparison {
    struct Row:Identifiable {
        let impact:ProfileImpact
        let change:BindingChange
        var id:String { impact.id }

        var changed:Bool {
            if impact.old?.excluded == true && impact.new?.excluded == true { return false }
            return change.changed
        }
        var retargeted:Bool {
            change.before.action == .tools && change.after.action == .tools &&
                change.before.tools != change.after.tools &&
                change.before.tools.map(\.title) == change.after.tools.map(\.title)
        }
        var explanation:String {
            if impact.new == nil { return "Removed · uses Default" }
            if impact.new?.excluded == true { return "Excluded" }
            if impact.old?.excluded == true { return "Exclusion removed" }
            if retargeted { return "Target changed" }
            if impact.old == nil { return "New profile" }
            if change.before.action != change.after.action { return change.after.reason }
            if change.before.tools != change.after.tools { return "Tools changed" }
            if change.trigger != .shortcut && (change.oldTuning != change.newTuning || change.tuningChanged) { return "Activation or gain" }
            if change.zoneChanged { return "Start area changed" }
            if change.actionChanged { return change.after.reason }
            if id != "*" && impact.new?.bindings[change.trigger] != nil {
                return change.after.action == .off ? "Disabled in app" : "App override"
            }
            return "Unchanged"
        }

        func label(saved:Bool) -> String {
            let match = saved ? change.before : change.after
            if match.action == .tools {
                let tools = match.tools.map(\.title)
                if tools.isEmpty { return "Empty picker" }
                let extra = tools.count - 2
                return tools.prefix(2).joined(separator:", ") + (extra > 0 ? " +\(extra)" : "")
            }
            return match.action.rawValue
        }

        func detail(saved:Bool) -> String? {
            let match = saved ? change.before : change.after
            if retargeted { return saved ? "Saved destination" : "Review destination" }
            guard match.action != .off, change.trigger != .shortcut else { return nil }
            if change.oldTuning != change.newTuning {
                let mode = saved ? change.oldTuning : change.newTuning
                if change.trigger.doubleTap {
                    return mode.key.map { (mode.fresh ? "Fresh " : "") + $0.rawValue } ?? "No key"
                }
                if change.oldTuning.gain != change.newTuning.gain {
                    let gain = "\(Int((mode.gain * 100).rounded()))%"
                    return mode.caption + " · " + gain
                }
                return mode.caption
            }
            if change.actionChanged && change.before.action == change.after.action { return match.reason }
            return nil
        }

        func fullLabel(saved:Bool) -> String {
            let match = saved ? change.before : change.after
            let name = match.action == .tools ? "Quick Tools · " + match.tools.map(\.title).joined(separator:", ") : match.action.rawValue
            return name + (detail(saved:saved).map { " · " + $0 } ?? "")
        }
    }

    let trigger:Trigger
    let rows:[Row]
    var changedCount:Int { rows.filter(\.changed).count }

    init(_ impacts:[ProfileImpact],selected:String,filter:Trigger?) {
        let preferred = impacts.first { $0.id == selected }
        let first = preferred?.rows.first(where:\.changed)?.trigger
            ?? impacts.lazy.compactMap { $0.rows.first(where:\.changed)?.trigger }.first
        let edge = filter ?? first ?? .right
        trigger = edge
        let items = impacts.compactMap { impact -> Row? in
            guard let change = impact.rows.first(where:{ $0.trigger == edge }) else { return nil }
            return Row(impact:impact,change:change)
        }
        // Compare the selected app first, then Default, followed by affected apps.
        let top = items.filter { $0.id == selected } + items.filter { $0.id == "*" && selected != "*" }
        let rest = items.filter { $0.id != selected && $0.id != "*" }
        rows = top + rest.filter { $0.changed } + rest.filter { !$0.changed }
    }

    func matching(_ query:String) -> [Row] {
        let terms = query.lowercased().split(whereSeparator:\.isWhitespace)
        guard !terms.isEmpty else { return rows }
        return rows.filter { row in
            let text = (row.impact.profile.name + " " + row.id).lowercased()
            return terms.allSatisfy { text.contains($0) }
        }
    }

    struct Adjustment {
        let baseline:Config
        let original:Config
        let proposed:Config
        let title:String
        let name:String

        init?(_ row:Row,baseline:Config,draft:Config) {
            let trigger = row.change.trigger
            guard row.id != "*", trigger != .shortcut,
                  let old = row.impact.old, !old.excluded,
                  let profile = row.impact.new, !profile.excluded,
                  let index = draft.profiles.firstIndex(where:{ $0.id == row.id }),
                  draft.profiles[index] == profile, baseline.profiles.first(where:{ $0.id == row.id }) == old,
                  row.change.before == baseline.resolve(trigger,app:row.id),
                  row.change.after == draft.resolve(trigger,app:row.id),
                  let inherited = draft.profiles.first?.bindings[trigger],
                  inherited != baseline.profiles.first?.bindings[trigger] else { return nil }
            var proposed = draft
            if let local = profile.bindings[trigger] {
                guard local != inherited else { return nil }
                title = "Use Default (\(inherited.rawValue))"
                // Explicitly preserve app-specific activation and sensitivity.
                proposed.profiles[index].bindings[trigger] = nil
            } else {
                let prior = baseline.resolve(trigger,app:row.id).action
                guard prior != inherited else { return nil }
                title = "Keep \(prior.rawValue) here"
                proposed.profiles[index].bindings[trigger] = prior
            }
            guard proposed.error == nil else { return nil }
            self.baseline = baseline
            self.original = draft
            self.proposed = proposed
            self.name = profile.name + " · " + trigger.rawValue
        }

        func apply(to draft:inout Config,saved:Config) {
            guard saved == baseline, draft == original else { return }
            draft = proposed
        }

        func undo(in draft:inout Config,saved:Config) {
            guard saved == baseline, draft == proposed else { return }
            draft = original
        }
    }
}

struct DraftComparisonView:View {
    let impacts:[ProfileImpact]
    let baseline:Config
    @Binding var draft:Config
    @Binding var selected:String
    @Binding var tab:Int
    @Binding var filter:Trigger?
    let pinned:Bool
    @State private var search = ""
    @State private var adjustment:DraftComparison.Adjustment?
    @State private var page = 0
    private let size = 6
    @Environment(\.colorScheme) private var scheme
    private var accent:Color { Color(rgb:scheme == .dark ? 0x8edaff:0x075ab5) }

    var body:some View {
        let comparison = DraftComparison(impacts,selected:selected,filter:filter)
        let rows = comparison.matching(search)
        let last = max(0,(rows.count - 1) / size)
        let active = min(last,page)
        let shown = rows.dropFirst(active * size).prefix(size)
        let affected = comparison.changedCount
        VStack(alignment:.leading,spacing:9) {
            HStack {
                VStack(alignment:.leading,spacing:2) {
                    Text("Before and after").font(.headline)
                    Text(affected == 1 ? "1 changed assignment" : "\(affected) changed assignments")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Compare",selection:Binding(get:{ comparison.trigger },set:{ filter = $0; page = 0 })) {
                    ForEach(Trigger.allCases) { edge in
                        Text(edge == .shortcut ? "Keyboard shortcut" : edge.rawValue).tag(edge)
                    }
                }.frame(maxWidth:228)
                    .help("Compare one gesture or shortcut across apps. Saving still applies the whole draft.")
            }
            if comparison.trigger == .shortcut && !draft.shortcut {
                Text("The global shortcut is off in this draft. These assignments apply when it’s enabled.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if impacts.count > size || !search.isEmpty {
                HStack {
                    TextField("Filter by app name or identifier",text:$search).textFieldStyle(.roundedBorder)
                        .onChange(of:search) { _,_ in page = 0 }
                        .help("Filter this comparison by app. Hidden changes will still be saved.")
                    Text("\(rows.count) of \(impacts.count)").font(.callout).monospacedDigit()
                    if !search.isEmpty { Button("Clear") { search = "" } }
                }
            }
            HStack(spacing:8) {
                Text("App").frame(width:128,alignment:.leading)
                Text("Saved").frame(maxWidth:.infinity,alignment:.leading)
                    .help("The action saved for this app before your edits.")
                Image(systemName:"arrow.right").frame(width:14).hidden()
                Text("Draft").frame(maxWidth:.infinity,alignment:.leading)
                    .help("The action this app will use after you save.")
                Text("Rule").frame(width:35)
                    .help("Use the menu in a row to edit that profile before saving.")
            }.font(.callout.weight(.medium)).foregroundStyle(.secondary)
            if rows.isEmpty { Text("No matching apps. Clear the filter to compare all profiles.") }
            ForEach(shown) { row in
                Divider()
                line(row)
            }
            if last > 0 {
                HStack {
                    Text("Page \(active + 1) of \(last + 1)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Previous") { page = max(0,active-1) }.disabled(active == 0)
                    Button("Next") { page = min(last,active+1) }.disabled(active == last)
                }
            }
            if let adjustment, adjustment.proposed == draft, adjustment.baseline == baseline {
                HStack {
                    Text(adjustment.name + " updated in draft").lineLimit(2)
                    Spacer()
                    Button("Undo") { adjustment.undo(in:&draft,saved:baseline) }
                        .help("Revert the last rule change in this draft.")
                }
            }
            if pinned {
                Label("Showing automatic rules. Your pin overrides them except in excluded apps.",systemImage:"pin")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(14).background { FlowSurface(radius:14) }
        .onChange(of:selected) { _,_ in page = 0; search = "" }
    }

    private func cell(_ row:DraftComparison.Row, saved:Bool) -> some View {
        VStack(alignment:.leading,spacing:2) {
            Text(row.label(saved:saved)).fontWeight(!saved && row.changed ? .semibold:.regular).lineLimit(2)
                .foregroundStyle(saved ? Color.secondary : row.changed ? accent:Color.primary)
            if let detail = row.detail(saved:saved) {
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .help(row.fullLabel(saved:saved))
            .accessibilityElement(children:.ignore)
            .accessibilityLabel((saved ? "Saved, " : "Draft, ") + row.fullLabel(saved:saved))
    }

    private func line(_ row:DraftComparison.Row) -> some View {
        let change = row.change
        let label = row.impact.profile.name
        return HStack(spacing:8) {
            VStack(alignment:.leading,spacing:2) {
                Text(label).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Text(row.explanation).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }.frame(width:128,alignment:.leading).help(label + " · " + row.id + " · " + row.explanation)
            cell(row,saved:true)
            Image(systemName:row.changed ? "arrow.right":"equal").frame(width:14)
                .foregroundStyle(row.changed ? accent:Color.secondary)
                .accessibilityLabel(row.changed ? "Changes to":"Unchanged")
            cell(row,saved:false)
            if row.impact.new != nil {
                Menu {
                    Button("Edit \(label)") { selected = row.id; tab = 0 }
                    if let fix = DraftComparison.Adjustment(row,baseline:baseline,draft:draft) {
                        Button(fix.title) {
                            fix.apply(to:&draft,saved:baseline)
                            adjustment = fix
                            filter = change.trigger
                        }
                    }
                } label: {
                    Image(systemName:"ellipsis.circle").font(.title3)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:35)
                    .accessibilityLabel("Review \(label) rule").help("Edit this app or change its assignment")
            } else {
                Text("—").frame(width:35).accessibilityLabel("Removed")
            }
        }
    }
}
