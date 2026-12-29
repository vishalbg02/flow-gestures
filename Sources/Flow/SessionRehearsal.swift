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
                    display:m.sessionDisplay,playback:playback,stabilize:m.stabilize)
    }

    func issue(_ match: Match) -> String? {
        if match.action.needsDetail, match.detail?.caption == nil { return "Not set up" }
        return issue(match.action)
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

extension SessionScope {
    /// Include only profiles this session can use. An unavailable action
    /// must never contribute a promise to the confirmation screen.
    var enabledActions:[Action] {
        var actions:[Action] = []
        for profile in config.profiles where !profile.excluded && (pin == nil || pin == profile.id) {
            for trigger in MenuSession.triggers {
                let action = config.resolve(trigger,app:profile.id,pinned:pin).action
                let match = config.resolve(trigger,app:profile.id,pinned:pin)
                if issue(match) == nil && !actions.contains(action) { actions.append(action) }
            }
        }
        return actions
    }
    /// Inspect configured routes only. Device checks use current hardware.
    var hasStraightSlides: Bool {
        config.profiles.contains { profile in
            guard !profile.excluded, pin == nil || pin == profile.id else { return false }
            return Studio.edges.contains { edge in
                let route = LiveRoute(edge,config:config,app:profile.id,pinned:pin,soundEnabled:sound != nil)
                return issue(route.match) == nil && !route.tuning.usesTurn
            }
        }
    }
    func canActivate(current:SessionScope?, inventory:HardwareInventory?) -> Bool {
        self == current && inventory?.usable == true && config.error == nil && !enabledActions.isEmpty
    }
    var effectSummary:String {
        let actions = enabledActions
        var effects:[String] = []
        for action in [Action.brightness,.volume,.mute,.mic,.keylight,.micLevel,.warmth,.play,.tracks,.seek,.apps,.desktops,.window,.zoom,.tabs,.history,.keys,.shortcut,.tools]
        where actions.contains(action) && !effects.contains(action.summary) { effects.append(action.summary) }
        guard let last = effects.popLast() else { return "No gestures are available with these settings." }
        let joined = effects.isEmpty ? last : effects.joined(separator:", ") + " and " + last
        let summary = "Your gestures can " + joined + "."
        guard actions.contains(where:\.isLevel) else { return summary }
        return summary + (config.applyOnLift == true ? " Levels change when you lift." :
            " Levels change as you slide and stay where you stop.")
    }
}

struct SessionSummary: View {
    let report:SessionRehearsal
    var body:some View {
        let attention = !report.passed || report.unexpected > 0
        VStack(alignment:.leading,spacing:6) {
            if attention {
                Label(report.intended == 0 ? "No gestures available" : report.passed ?
                      "Normal movement could trigger a gesture" : "Some gestures may not work",
                      systemImage:"exclamationmark.triangle")
                    .font(.headline)
                if let flag = report.firstFlag { Text(flag).lineLimit(2).font(.callout.weight(.medium)) }
                Text(report.intended == 0 ? "Check your assignments or enable an available control." :
                      "Choose an inward turn or require a key in Gestures.").font(.callout)
            } else {
                Text(report.scope.effectSummary)
            }
        }.fixedSize(horizontal:false,vertical:true)
            .padding(12).padding(.leading,6).frame(maxWidth:.infinity,alignment:.leading)
            .background(FlowSurface(radius:11)).overlay(alignment:.leading) { (attention ? Ink.amber:Ink.action).frame(width:5) }
            .clipShape(RoundedRectangle(cornerRadius:11,style:.continuous))
    }
}

struct SessionStart: View {
    @EnvironmentObject var m:Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var checked:SessionScope?
    @State private var inventory:HardwareInventory?
    @State private var optedIn = false
    @State private var confirmed = false
    @State private var atLogin = true
    var item = LoginItem()

    var body:some View {
        let scope = SessionScope.dashboard(m,playback:Playback.available)
        let ready = checked?.canActivate(current:scope, inventory:inventory) == true
        let risk = scope?.hasStraightSlides == true
        VStack(alignment:.leading,spacing:16) {
            HStack(alignment:.top,spacing:14) {
                FlowMark().frame(width:42,height:36)
                Text("Turn on trackpad gestures?").font(Ink.title(20)).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
            }
            Text("FLOW reads touches on your trackpad in Controls and other apps. Gestures stay on until you stop or pause them. They return after sleep, a locked screen or reopening FLOW.")
                .fixedSize(horizontal:false,vertical:true)
            if let scope {
                if m.sound.enabled && !optedIn {
                    Label("Volume and mute controls are on",systemImage:"speaker.wave.2")
                } else {
                    PaperSwitch(title:"Include volume and mute controls",value:Binding(
                        get:{ m.sound.enabled },
                        set:{ on in
                            guard !m.live, !m.sound.pending, !m.menuPresented else { return }
                            m.sound.enabled = on
                            optedIn = on && m.sound.enabled
                        }
                    )).help("Allow FLOW to adjust volume and mute for this session. Checking this box leaves the current level alone.")
                    if !m.sound.enabled && m.sound.status != "Sound controls off" {
                        Text(m.sound.status).foregroundStyle(.soft)
                    }
                }
                if item.undecided {
                    PaperSwitch(title:"Open FLOW when I sign in",value:$atLogin)
                        .help("Start FLOW in the menu bar at login and turn your gestures back on. Change this later in Settings.")
                }
                if scope.stabilize {
                    Label("Pointer stabilization is on for level changes.",systemImage:"cursorarrow")
                }
                if let inventory, !inventory.usable {
                    Label(inventory.summary,systemImage:"info.circle").fixedSize(horizontal:false,vertical:true)
                } else if checked == scope {
                    Text(scope.effectSummary).fixedSize(horizontal:false,vertical:true)
                    if risk {
                        Label("Straight slides can also respond to ordinary pointing. Use an inward turn to avoid this.",systemImage:"exclamationmark.triangle")
                            .foregroundStyle(.warning).fixedSize(horizontal:false,vertical:true)
                    }
                } else {
                    ProgressView("Connecting to your trackpad…").controlSize(.small)
                }
                if let pin = scope.config.profiles.first(where:{ $0.id == scope.pin }) {
                    Label("Pinned to " + pin.name + " except in excluded apps.",systemImage:"pin")
                        .font(.callout).lineLimit(2)
                }
            } else {
                Text("Finish any pending changes and resume FLOW first.").foregroundStyle(.soft)
            }
            PaperLine()
            HStack(spacing:14) {
                Button("Cancel") { dismiss() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                Spacer()
                if risk || !ready {
                    Button("Edit gestures") { dismiss(); m.page = .gestures }.buttonStyle(.quiet)
                        .help("Review edge actions and activation before turning gestures on.")
                }
                Button("Turn on") {
                    guard checked?.canActivate(current:SessionScope.dashboard(m,playback:Playback.available),inventory:inventory) == true,
                          !m.menuPresented else { return }
                    confirmed = true
                    dismiss()
                    if item.undecided {
                        do { try item.set(atLogin) }
                        catch { m.notice = "FLOW couldn’t add itself to Login Items. Try again in Settings." }
                    }
                    m.enableLive()
                }.buttonStyle(PrimaryButton())
                    .disabled(!ready)
                    .help("Start using trackpad gestures in Controls and other apps.")
            }
        }.padding(24).frame(width:460).background(FlowCanvas())
        .onDisappear {
            if optedIn && !confirmed && !m.live { m.sound.enabled = false }
        }
        .task(id:scope) {
            checked = nil
            inventory = nil
            guard let scope else { return }
            let devices = await HardwareInventory.check(Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource"))
            guard !Task.isCancelled, SessionScope.dashboard(m,playback:Playback.available) == scope else { return }
            inventory = devices
            checked = scope
        }
    }
}
