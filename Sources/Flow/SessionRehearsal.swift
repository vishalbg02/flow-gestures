import SwiftUI
import FlowCore

/// A dashboard session follows apps, even when the user is editing just one.
/// The menu additionally requires its original foreground app to still match.
struct SessionScope: Equatable {
    let config: Config
    let pin: String?
    let sound: SoundSnapshot?
    let display: CGDirectDisplayID?
    let playback: Bool
    let stabilize: Bool

    @MainActor static func dashboard(_ m: Workspace, playback: Bool) -> Self? {
        guard m.page == .controls, !m.live, m.canUseTools, m.picker == nil,
              !m.sound.pending, !m.sound.enabled || m.sound.current != nil,
              m.config.error == nil,
              m.pinned == nil || m.config.profiles.contains(where:{ $0.id == m.pinned && !$0.excluded })
        else { return nil }
        return Self(config:m.config,pin:m.pinned,sound:m.sound.enabled ? m.sound.current:nil,
                    display:m.light?.display,playback:playback,stabilize:m.stabilize)
    }

    func issue(_ action: Action) -> String? {
        if action == .mute, sound?.canMute == false { return "Mute unavailable" }
        return MenuSession.issue(action,sound:sound != nil,display:display != nil,playback:playback)
    }
}

struct SessionRehearsal {
    let scope: SessionScope
    private(set) var profiles = 0
    private(set) var matched = 0
    private(set) var intended = 0
    private(set) var ordinary = 0
    private(set) var unexpected = 0
    private(set) var flagged: [String:[Trigger]] = [:]
    private(set) var sequence = SequenceAudit()

    var passed: Bool {
        intended > 0 && matched == intended && sequence.blocked == sequence.interruptions
            && sequence.matched == sequence.expected
    }
    var title: String {
        if intended == 0 { return "No gestures available. Check the assignments and device controls." }
        if !passed { return "A slide or tap failed the simulation. Review the flagged rules." }
        if unexpected > 0 { return "Ordinary movement also triggered a gesture in simulation." }
        return "No accidental matches in these simulations."
    }
    var details: String {
        let count = profiles == 1 ? "1 profile" : "\(profiles) profiles"
        return "\(count)  ·  \(matched)/\(intended) intended  ·  \(unexpected)/\(ordinary) accidental  ·  \(sequence.blocked)/\(sequence.interruptions) interruptions blocked"
    }
    var firstFlag: String? {
        for profile in scope.config.profiles {
            if let triggers = flagged[profile.id], !triggers.isEmpty {
                return profile.name + "  ·  " + triggers.map(\.rawValue).joined(separator:", ")
                    + (flagged.count > 1 ? "  ·  +\(flagged.count - 1) other profile\(flagged.count == 2 ? "" : "s")" : "")
            }
        }
        return nil
    }
    func canStart(_ current:SessionScope?, inventory:HardwareInventory?) -> Bool {
        scope == current && inventory?.usable == true && passed
    }

    /// No device APIs or effects. Run the same trials as Gesture check, scoped
    /// to available actions. A pin has one set of rules, even across 100 apps.
    static func run(_ scope:SessionScope) async -> Self? {
        let config = scope.config
        guard config.error == nil else { return nil }
        var result = Self(scope:scope)
        for profile in config.profiles where !profile.excluded && (scope.pin == nil || scope.pin == profile.id) {
            guard !Task.isCancelled else { return nil }
            let rows = GestureAudit(profile,config:config,pinned:scope.pin).rows.filter {
                scope.issue($0.action) == nil && $0.intended > 0
            }
            guard !rows.isEmpty else { continue }
            result.profiles += 1
            let initial = result.sequence.issues.count
            result.sequence.check(profile,config:config,pinned:scope.pin,including:Set(rows.map(\.id)))
            let failed = Set(result.sequence.issues.dropFirst(initial).map(\.edge))
            for row in rows {
                result.intended += row.intended
                result.matched += row.matched
                result.ordinary += row.ordinary
                result.unexpected += row.collisions.count
                if row.needsReview || failed.contains(row.id) {
                    result.flagged[profile.id,default:[]].append(row.id)
                }
            }
        }
        return Task.isCancelled ? nil : result
    }
}

struct SessionSummary: View {
    let report:SessionRehearsal
    var body:some View {
        let attention = !report.passed || report.unexpected > 0
        VStack(alignment:.leading,spacing:6) {
            Label(report.title,systemImage:attention ? "exclamationmark.triangle.fill":"checkmark.circle.fill")
                .font(.headline).foregroundStyle(attention ? Color.orange : Color.teal)
            if let flag = report.firstFlag { Text(flag).font(.callout.weight(.medium)) }
            if report.intended > 0 {
                Text(report.details).monospacedDigit().font(.callout).foregroundStyle(.secondary)
            }
            if report.unexpected > 0 {
                Text("Open Check all gestures to try a safer activation before turning gestures on.").font(.callout)
            }
        }.fixedSize(horizontal:false,vertical:true)
            .padding(14).frame(maxWidth:.infinity,alignment:.leading)
            .background((attention ? Color.orange : Color.teal).opacity(0.08),in:RoundedRectangle(cornerRadius:14))
    }
}

struct SessionStart: View {
    @EnvironmentObject var m:Workspace
    @State private var report:SessionRehearsal?
    @State private var inventory:HardwareInventory?
    var body:some View {
        let scope = SessionScope.dashboard(m,playback:Playback.available)
        VStack(alignment:.leading,spacing:10) {
            if let scope {
                if let report, report.scope == scope {
                    SessionSummary(report:report)
                    if let inventory, !inventory.usable {
                        Label(inventory.summary,systemImage:"info.circle").fixedSize(horizontal:false,vertical:true)
                    }
                } else {
                    ProgressView("Simulating your available gestures…").controlSize(.small)
                }
            } else {
                Text("Finish any pending changes and resume FLOW to review gestures.").foregroundStyle(.secondary)
            }
            HStack {
                Button(report?.unexpected ?? 0 > 0 ? "Enable anyway" : "Enable gestures") {
                    guard report?.canStart(SessionScope.dashboard(m,playback:Playback.available),inventory:inventory) == true,
                          !m.menuPresented else { return }
                    m.enableLive()
                }.buttonStyle(PrimaryButton())
                    .disabled(report?.canStart(scope,inventory:inventory) != true)
                Text("For this session").foregroundStyle(.secondary)
                Spacer()
                Button("Check all gestures") { m.page = .audit }.controlSize(.large)
            }
        }.task(id:scope) {
            report = nil
            inventory = nil
            guard let scope else { return }
            async let simulation = SessionRehearsal.run(scope)
            let devices = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
            let result = await simulation
            guard !Task.isCancelled, SessionScope.dashboard(m,playback:Playback.available) == scope else { return }
            inventory = devices
            report = result
        }
    }
}
