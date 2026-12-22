import SwiftUI
import FlowCore

extension Workspace {
    var menuCanSetSound: Bool {
        menuPresented && canUseTools && !live && !page.isPracticePage &&
            picker == nil && !sound.pending && !sound.enabled
    }
    func enableMenuSound() {
        guard menuCanSetSound else { return }
        sound.enabled = true
    }
}

extension Page {
    var isPracticePage: Bool {
        self == .audit || self == .test || self == .setup || self == .compare
    }
}

/// Take a fresh snapshot on each side of confirmation. A hardware check only
/// supplies device counts. It never grants permission or starts live input.
struct MenuSession: Equatable {
    let config: Config
    let app: String
    let pin: String?
    let sound: SoundSnapshot?
    let display: CGDirectDisplayID?
    let playback: Bool
    let stabilize: Bool
    let page: Page

    @MainActor static func snapshot(_ m: Workspace, playback: Bool) -> Self? {
        guard m.menuPresented, !m.live, !m.paused, !m.needsRecovery,
              !m.runtime.running, !m.runtime.capturing, !m.page.isPracticePage,
              m.draft == nil, m.picker == nil, !m.volumeStrip.visible,
              !m.sound.pending, !m.sound.enabled || m.sound.current != nil,
              m.config.error == nil else { return nil }
        let app = m.front
        guard m.config.profiles.first(where: { $0.id == app })?.excluded != true,
              m.pinned == nil || m.config.profiles.contains(where: { $0.id == m.pinned && !$0.excluded }) else { return nil }
        return Self(config:m.config,app:app,pin:m.pinned,sound:m.sound.enabled ? m.sound.current:nil,
                    display:m.light?.display,playback:playback,stabilize:m.stabilize,page:m.page)
    }

    static let triggers = Trigger.allCases.filter { $0 != .shortcut }
    var routes: [LiveRoute] {
        Self.triggers.map { LiveRoute($0,config:config,app:app,pinned:pin,soundEnabled:sound != nil) }
    }
    static func issue(_ action: Action, sound: Bool, display: Bool, playback: Bool) -> String? {
        switch action {
        case .volume, .mute: sound ? nil : "Sound off"
        case .brightness: display ? nil : "No display control"
        case .play, .tracks: playback ? nil : "Player unavailable"
        case .zoom: "Preview only"
        case .off: "Off"
        case .tools: nil
        }
    }
    var scope: SessionScope {
        SessionScope(config:config,pin:pin,sound:sound,display:display,playback:playback,stabilize:stabilize)
    }
    func issue(_ route: LiveRoute) -> String? { scope.issue(route.match.action) }
    var effectiveProfile:String {
        pin ?? config.profiles.first { $0.id == app }?.id ?? "*"
    }

    var hasAction: Bool { routes.contains { issue($0) == nil } }
    var allowsKeyless: Bool {
        config.profiles.contains { profile in
            guard pin == nil || profile.id == pin else { return false }
            return Self.triggers.contains { trigger in
                let route = LiveRoute(trigger,config:config,app:profile.id,pinned:pin,soundEnabled:sound != nil)
                return route.supported && route.tuning.key == nil
            }
        }
    }

    @MainActor func canStart(_ m: Workspace, inventory: HardwareInventory?, playback: Bool) -> Bool {
        inventory?.usable == true && hasAction && Self.snapshot(m,playback:playback) == self
    }
}

struct MenuSessionReview: View {
    @Environment(\.colorScheme) private var scheme
    let plan: MenuSession
    let inventory: HardwareInventory?
    let current: Bool
    let controls: () -> Void
    let inspect: () -> Void
    let confirm: () -> Void
    let report:SessionRehearsal?

    private var message: String {
        if !current { return "Settings or app changed. Cancel and review again." }
        if !plan.hasAction { return "No available gestures in this profile. Review Controls." }
        if let inventory, !inventory.usable { return inventory.summary }
        guard let report, report.scope == plan.scope else { return "Checking gestures across apps…" }
        if !report.passed { return "Simulation failed. Check flagged rules." }
        if report.unexpected > 0 { return "Ordinary movement matched in \(report.flagged.count) profile\(report.flagged.count == 1 ? "" : "s")." }
        return "Trackpad found · Simulation passed"
    }

    var body: some View {
        let ready = current && plan.hasAction && report?.canStart(plan.scope,inventory:inventory) == true
        let risks = current ? report?.flagged[plan.effectiveProfile] ?? [] : []
        let warning = current && report?.scope == plan.scope && report?.flagged.isEmpty == false
        let caution = Color(rgb:scheme == .dark ? 0xffc36c:0x964900)
        VStack(alignment:.leading,spacing:10) {
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Text("Gestures for this session").font(.headline)
                    Spacer(minLength:4)
                    Ribbon(edge:.right,action:.volume,value:0.92,impulse:0,active:false,still:true)
                        .frame(width:78,height:23).opacity(0.73).accessibilityHidden(true)
                }
                ForEach(plan.routes,id:\.trigger) { route in
                    let issue = plan.issue(route)
                    HStack(spacing:8) {
                        Image(systemName:route.match.action.icon).frame(width:18)
                            .foregroundStyle(issue == nil ? Color(rgb:0x78d9ff):Color(rgb:0x9baec6))
                        Text(route.trigger.rawValue)
                        if risks.contains(route.trigger) {
                            Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(Color(rgb:0xffc36c))
                                .accessibilityLabel("Review this gesture’s simulation result")
                        }
                        Spacer(minLength:0)
                        Text(issue ?? route.match.action.rawValue)
                            .fontWeight(issue == nil ? .semibold:.regular)
                            .foregroundStyle(issue == nil ? .white:Color(rgb:0xb1c3dc))
                    }.font(.callout)
                }
                Divider().overlay(.white.opacity(0.2))
                Label(message,systemImage:warning ? "exclamationmark.triangle.fill" : ready ? "checkmark.circle":"info.circle")
                    .font(.callout.weight(.medium)).fixedSize(horizontal:false,vertical:true)
                    .foregroundStyle(warning ? Color(rgb:0xffce83):Color(rgb:0xa4eaff))
            }.padding(14).foregroundStyle(.white)
                .background(LinearGradient(colors:[Color(rgb:0x101e3c),Color(rgb:0x103561),Color(rgb:0x102342)],
                                           startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(.white.opacity(0.14),lineWidth:0.75))
            VStack(alignment:.leading,spacing:5) {
                Text("FLOW’s private trackpad helper runs in other apps until you stop, pause or quit.")
                Text(plan.pin == nil ? "Rules switch with apps. Exclusions still apply." : "Your pin applies across apps except exclusions.")
                Text("Sound \(plan.sound == nil ? "off":"on") · Pointer stabilization \(plan.stabilize ? "requested":"off")")
                    .fontWeight(.semibold)
                if plan.allowsKeyless {
                    Label("Some gestures can trigger without a key.",systemImage:"exclamationmark.triangle")
                        .foregroundStyle(caution)
                }
            }.font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack {
                if !warning {
                    Button("Review controls",action:controls)
                } else {
                    Button("Check flagged rules",action:inspect).foregroundStyle(caution)
                        .help("Review simulation results for this session in Gesture check.")
                }
                Spacer()
                Button(action:confirm) {
                    Text(warning ? "Enable anyway":"Enable gestures").font(.callout.weight(.semibold)).foregroundStyle(.white)
                        .frame(height:34).padding(.horizontal,16)
                        .background(MenuActionFill())
                }.disabled(!ready)
            }.font(.callout.weight(.medium))
        }
    }
}
