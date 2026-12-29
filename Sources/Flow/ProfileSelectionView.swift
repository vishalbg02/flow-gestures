import SwiftUI
import FlowCore

/// Returns an unsaved proposal to Check changes. This view never commits settings.
struct ProfileSelectionView: View {
    let choices: ProfileSelection
    let pinned: String?
    let onReview: (Config,String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Set<String>()

    var body: some View {
        let proposal = choices.proposed(chosen)
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Choose app changes").font(Ink.title(19)).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(chosen.count) selected").foregroundStyle(.soft)
            }
            Text("Replace rules and Quick Tools only for the apps you select. Other apps, existing exclusions, Default rules and global settings stay as they are on this Mac.")
                .fixedSize(horizontal:false,vertical:true)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:8) {
                    ForEach(choices.entries) { entry in
                        option(entry)
                    }
                }
                .padding(3)
            }.frame(maxHeight:235)
            if !chosen.isEmpty && proposal == nil {
                Label("The limit is 100 profiles. Choose fewer new apps.",systemImage:"exclamationmark.triangle")
                    .foregroundStyle(.warning).font(.callout)
            } else {
                Text("Inherited gestures follow this Mac’s Default rules. Check the results before saving.")
                    .foregroundStyle(.soft).font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Review selection") {
                    guard let proposal, let first = choices.entries.first(where:{ chosen.contains($0.id) }) else { return }
                    onReview(proposal,first.id)
                    dismiss()
                }.buttonStyle(PrimaryButton()).disabled(proposal == nil)
                    .help("Check changes for the selected apps before saving.")
            }
        }.padding(22).frame(width:542).background(FlowCanvas())
    }

    private func option(_ entry:ProfileSelection.Entry) -> some View {
        let selected = chosen.contains(entry.id)
        return VStack(alignment:.leading,spacing:5) {
            Toggle(isOn:Binding(get:{ chosen.contains(entry.id) },set:{ checked in
                if checked { chosen.insert(entry.id) } else { chosen.remove(entry.id) }
            })) {
                HStack {
                    Text(entry.profile.name).font(.headline).lineLimit(1)
                    Spacer()
                    Text(entry.isNew ? "Add":"Replace").foregroundStyle(.soft)
                }
            }.toggleStyle(CutToggle()).disabled(entry.conflictsWithLocalID)
                .help("Include this app’s rules and Quick Tools in the draft. Existing exclusions stay in place.")
            Text(entry.id).font(.caption).foregroundStyle(.soft).textSelection(.enabled)
            if entry.conflictsWithLocalID {
                Label("Already on this Mac with different capitalization. Check the app identifier.",systemImage:"exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.warning)
            } else if entry.profile.excluded {
                Label(entry.keepsExclusion ? "Keeps your existing exclusion":"Excluded from FLOW",systemImage:"pause.circle")
                    .font(.callout).foregroundStyle(.soft)
            } else if entry.id == pinned {
                Label("Pinned. Its rules also affect other apps until unpinned.",systemImage:"pin")
                    .font(.callout).foregroundStyle(.warning)
            }
        }.fixedSize(horizontal:false,vertical:true)
            .padding(12).padding(.leading,4)
            .background(FlowSurface(radius:10)).overlay(alignment:.leading) { if selected { Ink.action.frame(width:5) } }
            .clipShape(RoundedRectangle(cornerRadius:10,style:.continuous))
    }
}
