import SwiftUI
import FlowCore

struct ProfileSnapshotView:View {
    @EnvironmentObject private var m:Workspace
    let review:(Config) -> Void
    @State var expanded = false
    @State private var rows:[ProfileSnapshots.Entry] = []
    @State private var pending:ProfileSnapshots.Entry?
    @State private var note:String?
    @State private var unavailable = false
    private var snapshots:ProfileSnapshots { ProfileSnapshots(settings:m.store.file) }
    private var busy:Bool {
        m.paused || m.needsRecovery || m.runtime.running || m.live || m.draft != nil || m.picker != nil
    }

    var body:some View {
        Card {
            DisclosureGroup(isExpanded:$expanded) {
                VStack(alignment:.leading,spacing:12) {
                    Text("Keep up to five copies of profiles and gesture settings on this Mac. Copies include app IDs, links and Shortcut names. Nothing is saved here automatically.")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button("Create snapshot",systemImage:"plus") { create() }
                            .help("Save a copy of your profiles and gesture settings on this Mac.")
                            .disabled(busy || unavailable || rows.count >= ProfileSnapshots.capacity)
                        Text("\(rows.count) of \(ProfileSnapshots.capacity)").foregroundStyle(.secondary)
                        Spacer()
                        Button("Refresh") { refresh() }.help("Check this Mac for saved copies.")
                    }
                    if busy { Text("Resume FLOW and stop live gestures and practice before managing snapshots.") }
                    if let note { Text(note).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
                    if rows.count >= ProfileSnapshots.capacity { Text("Delete a copy to make room for another.") }
                    ForEach(rows) { row in
                        Divider()
                        HStack {
                            Text("Copy \(row.id)").font(.headline)
                            Text(row.saved.formatted(date:.abbreviated,time:.standard)).foregroundStyle(.secondary)
                            Spacer()
                            Button("Review") { open(row) }
                                .help("Compare this copy with your current settings before saving any changes.")
                            Button("Delete…",role:.destructive) { pending = row }
                                .help("Remove this saved copy only. Your current settings stay in place.")
                        }.disabled(busy)
                    }
                    if !rows.isEmpty {
                        Text("Review keeps current app exclusions and turns off the global shortcut in the draft. Only Save settings applies the changes.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }.padding(.top,10)
            } label: {
                Label("Local snapshots",systemImage:"clock.arrow.circlepath").font(.headline)
            }.onChange(of:expanded,initial:true) { _,visible in
                if visible { refresh() }
                else { pending = nil; rows = [] }
            }
        }
        .confirmationDialog("Delete copy \(pending?.id ?? 0) from this Mac?",
            isPresented:Binding(get:{pending != nil},set:{ if !$0 { pending = nil } }),presenting:pending) { entry in
            Button("Delete copy",role:.destructive) { remove(entry) }
            Button("Cancel",role:.cancel) {}
        }
    }

    private func refresh(_ message:String? = nil) {
        do { rows = try snapshots.list(); unavailable = false; note = message }
        catch { rows = []; unavailable = true; note = "Couldn’t read the snapshots folder. Check local storage and refresh." }
    }
    private func create() {
        guard !busy else { return }
        do { try snapshots.create(m.config); refresh("Snapshot saved on this Mac.") }
        catch { refresh("Couldn’t save a new copy. Check your profiles and local storage.") }
    }
    private func open(_ entry:ProfileSnapshots.Entry) {
        guard !busy else { return }
        do { review(try snapshots.review(entry,local:m.config)) }
        catch ProfileSnapshots.Problem.exclusions { refresh("This copy can’t preserve all current exclusions. Your settings are unchanged.") }
        catch { refresh("That copy changed or couldn’t pass import review. Your settings are unchanged.") }
    }
    private func remove(_ entry:ProfileSnapshots.Entry) {
        guard !busy else { return }
        do { try snapshots.remove(entry); refresh("Copy deleted.") }
        catch { refresh("Couldn’t delete that copy. Review the current list and try again.") }
    }
}