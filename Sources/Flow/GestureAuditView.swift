import SwiftUI
import FlowCore

struct GestureAuditView: View {
    @EnvironmentObject var m:Workspace
    @State private var reports:[GestureAudit] = []
    @State private var sequence = SequenceAudit()
    @State private var proposal:GestureAudit.Proposal?
    @State private var candidate:GestureAudit.Proposal?
    @State private var chosen = Set<Trigger>()
    @State private var centerBottom = false
    private struct Selection:Equatable { let edges:Set<Trigger>; let center:Bool }
    @State private var calculating = false
    @State private var source:Snapshot?
    @State private var trial = false
    @State private var bottomOnly:GestureAudit.Proposal?
    @State private var tryingBottom = false
    @State private var history = EverydayHistory()
    @State private var lastPractice = DraftReport.absent
    @State private var reviewOnly = false
    @State private var open:String?
    private struct Snapshot:Equatable { let config:Config; let pin:String? }
    var body:some View {
        let snapshot = Snapshot(config:m.config,pin:m.pinned)
        let review = reports.filter { $0.rows.contains(where:\.needsReview) }
        VStack(alignment:.leading,spacing:18) {
            Heading("Check all gestures","Simulations run automatically. Only Start in the everyday test turns on trackpad observation. Actions stay off.")
            if let bottomOnly, source == snapshot {
                BottomTurnReview(proposal:bottomOnly,current:snapshot.config) {
                    guard m.canTryAuditDraft, m.config == snapshot.config else { return }
                    // Keep the detailed comparison aligned when the guide closes.
                    chosen = [.bottom]
                    centerBottom = true
                    proposal = bottomOnly
                    calculating = false
                    tryingBottom = true
                    trial = true
                } review: {
                    m.reviewAuditDraft(bottomOnly,from:snapshot.config)
                }
                .disabled(!m.canTryAuditDraft)
            }
            Button("Everyday use test · 30 minutes",systemImage:"timer") { m.showEveryday() }
                .controlSize(.large)
                .disabled(!m.canTryAuditDraft || m.sound.pending || m.volumeStrip.visible)
            EverydayHistoryView(history:history,config:m.config)
            DraftResultsView(report:lastPractice)
            if let pinned = m.config.profiles.first(where:{ $0.id == m.pinned }) {
                Label("Using your \(pinned.name) pin. Excluded apps stay off.",systemImage:"pin")
            }
            if reports.count < snapshot.config.profiles.count {
                ProgressView("Checking app rules…")
            } else {
                HStack(spacing:16) {
                    metric("Intended matches",reports.map(\.matched).reduce(0,+),reports.map(\.intended).reduce(0,+))
                    Divider().frame(height:44)
                    metric("Unintended matches",reports.map(\.collisions).reduce(0,+),reports.map(\.ordinary).reduce(0,+))
                }.padding(20).foregroundStyle(.white).background(LinearGradient(colors:[Color(rgb:0x0b182d),Color(rgb:0x133c61)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:18))
                if source == snapshot { SequenceResults(result:sequence) }
                if let candidate, source == snapshot {
                    Card {
                        Label("Try a turn before the slide",systemImage:"arrow.turn.up.left").font(.headline)
                        Text("Choose the edges to try. Only the selected Default rules and apps inheriting them would change.")
                            .fixedSize(horizontal:false,vertical:true)
                        ForEach(candidate.changed) { edge in
                            HStack {
                                Toggle(edge.rawValue,isOn:Binding(get:{ chosen.contains(edge) },set:{ on in
                                    if on { chosen.insert(edge) } else { chosen.remove(edge) }
                                    proposal = nil
                                    calculating = !chosen.isEmpty
                                })).toggleStyle(.checkbox)
                                Spacer()
                                if edge == .bottom {
                                    Picker("Bottom activation",selection:Binding(get:{centerBottom},set:{ enabled in
                                        centerBottom = enabled; proposal = nil; calculating = true
                                    })) {
                                        Text(candidate.draft.tuning(for:edge,app:"*").caption).tag(false)
                                        Text("Center turn · No key").tag(true)
                                    }.labelsHidden().frame(maxWidth:210).disabled(!chosen.contains(.bottom))
                                } else {
                                    Text(candidate.draft.tuning(for:edge,app:"*").caption)
                                }
                            }
                        }
                        if centerBottom && chosen.contains(.bottom) {
                            Text("Start at the very bottom center. Move up a little, then slide left or right by a fifth of the pad. Double taps need a fresh \(candidate.draft.tuning(for:.bottom,app:"*").key?.rawValue ?? "Option") press. Try this experimental mode before saving.")
                                .font(.callout).fixedSize(horizontal:false,vertical:true)
                        }
                        Group {
                            if let proposal {
                                Text("Unintended matches fall from \(reports.map(\.collisions).reduce(0,+)) to \(proposal.conflicts) in these examples. \(proposal.matches) intended matches remain.")
                            } else if chosen.isEmpty { Text("Select one or more edges to compare.") }
                            else if calculating { Text("Checking your selection across apps…") }
                            else { Text("This selection did not pass the comparison. Choose a different combination.") }
                        }
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        HStack(spacing:14) {
                            Button("Try without saving",systemImage:"hand.draw") {
                                guard m.canTryAuditDraft, m.config == snapshot.config else { return }
                                trial = true
                            }.buttonStyle(PrimaryButton())
                            Button("Review changes") {
                                if let proposal { m.reviewAuditDraft(proposal,from:snapshot.config) }
                            }.controlSize(.large)
                        }.disabled(proposal == nil || !m.canTryAuditDraft)
                    }.task(id:Selection(edges:chosen,center:centerBottom)) { [selected = chosen, center = centerBottom, reports] in
                        guard !selected.isEmpty else { return }
                        let result:GestureAudit.Proposal?
                        if selected == Set(candidate.changed) && !center { result = candidate }
                        else {
                            result = await Task.detached(priority:.userInitiated) {
                                GestureAudit.compareDefaults(snapshot.config,reports:reports,selecting:selected,centerBottom:center)
                            }.value
                        }
                        guard !Task.isCancelled, source == snapshot, selected == chosen, center == centerBottom else { return }
                        proposal = result
                        calculating = false
                    }
                }
                HStack {
                    Text("\(reports.count) profiles").font(.headline)
                    Spacer()
                    Toggle("Only show issues (\(review.count))",isOn:$reviewOnly).toggleStyle(.switch)
                }
                if reviewOnly && review.isEmpty { Text("No issues in these examples.") }
                ForEach(reviewOnly ? review:reports) { app in
                    Card {
                        DisclosureGroup(isExpanded:Binding(get:{open == app.id},set:{ open = $0 ? app.id:nil })) {
                            ForEach(app.rows) { row in
                                Divider()
                                detail(row,app:app)
                            }
                        } label: {
                            HStack {
                                Text(app.name).font(.headline)
                                Spacer()
                                let issues = app.rows.filter(\.needsReview).count
                                if issues > 0 {
                                    Label("Review \(issues)",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                                } else {
                                    Text(app.intended == 0 ? "All off" : "No issues found").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                Text("Each active edge gets two slides and six other movements. Double taps get one pair and five other examples. The simulation assumes sound, display and playback controls are available. It cannot predict everyday accuracy.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
        .onChange(of:m.showingEveryday,initial:true) { _,showing in
            if !showing { history = EverydayHistory.load(from:m.everyday.folder) }
        }
        .onChange(of:trial,initial:true) { _,showingTrial in
            if !showingTrial { tryingBottom = false; lastPractice = DraftReport.load(from:Session.folder) }
        }
        .sheet(isPresented:$trial,onDismiss:{ m.runtime.dismissDraftPractice() }) {
            if let selectedTrial = tryingBottom ? bottomOnly : proposal {
                DraftTrialView(proposal:selectedTrial,session:m.runtime).environmentObject(m)
            }
        }
        .task(id:snapshot) {
            trial = false; centerBottom = false; bottomOnly = nil; tryingBottom = false
            reports = []; proposal = nil; candidate = nil; source = nil; calculating = false
            var completed = [GestureAudit]()
            var repeated = SequenceAudit()
            for profile in snapshot.config.profiles {
                let pair = await Task.detached(priority:.userInitiated) { [repeated] in
                    var next = repeated
                    next.check(profile,config:snapshot.config,pinned:snapshot.pin)
                    return (GestureAudit(profile,config:snapshot.config,pinned:snapshot.pin),next)
                }.value
                guard !Task.isCancelled else { return }
                completed.append(pair.0)
                repeated = pair.1
            }
            if snapshot.pin == nil {
                let (comparison, single) = await Task.detached(priority:.userInitiated) { [completed] in
                    (GestureAudit.compareDefaults(snapshot.config,reports:completed),
                     GestureAudit.compareDefaults(snapshot.config,reports:completed,selecting:[.bottom],centerBottom:true))
                }.value
                guard !Task.isCancelled else { return }
                bottomOnly = single
                candidate = comparison
                chosen = Set(comparison?.changed ?? [])
                proposal = comparison
            }
            sequence = repeated
            source = snapshot
            reports = completed
            if m.consumeTrialLaunch(available:proposal != nil) { trial = true }
            open = completed.first(where: { $0.rows.contains(where:\.needsReview) })?.id
        }
    }
    private func metric(_ name:String,_ value:Int,_ total:Int) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(name).font(.headline).foregroundStyle(.cyan)
            Text(total == 0 ? "No active rules" : "\(value) of \(total)").font(.title.bold()).monospacedDigit()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func detail(_ row:GestureAudit.Row,app:GestureAudit) -> some View {
        HStack(alignment:.center) {
            VStack(alignment:.leading,spacing:5) {
                Text(row.id.rawValue+" · "+row.action.rawValue).font(.headline)
                Text(row.rule).foregroundStyle(.secondary)
                if row.action == .zoom { Text("Zoom is preview only.").foregroundStyle(.orange) }
                if !row.misses.isEmpty { Text("Missed " + row.misses.joined(separator:", ")).foregroundStyle(.orange) }
                if !row.collisions.isEmpty {
                    Text("Also matched " + row.collisions.joined(separator:", ")).foregroundStyle(.orange)
                    if let draft = GestureAudit.turnDraft(m.config,app:m.pinned ?? app.id,edge:row.id) {
                        let action = draft.tuning(for:row.id,app:m.pinned ?? app.id)
                        Button("Compare “" + action.caption + "”") {
                            m.selected = m.pinned ?? app.id
                            m.edge = row.id
                            m.editorTab = 3
                            m.draft = draft
                        }.buttonStyle(.link)
                    }
                }
            }.font(.callout).fixedSize(horizontal:false,vertical:true)
            Spacer()
            if row.action != .off {
                Button(row.id.doubleTap ? "Practice" : "Edit") {
                    m.selected = m.pinned ?? app.id
                    m.edge = row.id
                    m.guided = false
                    m.page = row.id.doubleTap ? .test:.gestures
                }
            }
        }.padding(.vertical,6)
    }
}
