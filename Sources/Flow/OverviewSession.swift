import SwiftUI
import FlowCore

/// The inspected profile can differ from the profile used outside FLOW.
/// Never treat looking at an assignment as selecting it for live input.
struct OverviewSession {
    let profile:Profile
    let pinned:Bool
    let app:String
    let available:Int
    let issues:[String]
    let lastAction:String?

    init(scope:SessionScope,appID:String,appName:String,live:Bool,lastAction:String) {
        let profiles = scope.config.profiles
        let front = profiles.first { $0.id == appID }
        let pin = profiles.first { $0.id == scope.pin }
        let active = front?.excluded == true ? front! : pin ?? front ?? profiles[0]
        self.profile = active
        self.pinned = front?.excluded != true && pin != nil
        self.app = appID.isEmpty ? "Other apps" : appName
        self.lastAction = live && !active.excluded && !lastAction.isEmpty ? lastAction : nil
        var issues:[String] = []
        var count = 0
        for trigger in MenuSession.triggers {
            let match = scope.config.resolve(trigger,app:appID,pinned:scope.pin)
            if let reason = scope.issue(match) {
                if match.action != .off, !issues.contains(reason) { issues.append(reason) }
            } else { count += 1 }
        }
        self.available = count
        self.issues = issues
    }

    @MainActor init(_ m:Workspace) {
        let scope = SessionScope(config:m.config,pin:m.pinned,
                                 sound:m.sound.enabled && !m.sound.pending ? m.sound.current:nil,
                                 display:m.sessionDisplay,playback:Playback.available,stabilize:m.stabilize)
        self.init(scope:scope,appID:m.front,appName:m.frontName,live:m.live,lastAction:m.lastAction)
    }

    var summary:String {
        if profile.excluded { return "Excluded · Gestures and keyboard shortcut off" }
        let reasons = issues.isEmpty ? "" : "  ·  " + issues.joined(separator:"  ·  ")
        return "\(available) of \(MenuSession.triggers.count) gesture actions available" + reasons
    }
}

struct OverviewBanner:View {
    @EnvironmentObject private var m:Workspace
    let session:OverviewSession
    @Environment(\.colorScheme) private var scheme

    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:10) {
                Label(m.live ? "Gestures on" : "Gestures off",
                      systemImage:m.live ? "waveform" : "power")
                    .font(.system(size:13,weight:.bold))
                Text("·")
                Label(session.profile.excluded ? "Excluded app" : session.pinned ? "Pinned profile" : "Automatic",
                      systemImage:session.profile.excluded ? "hand.raised" : session.pinned ? "pin.fill":"arrow.triangle.2.circlepath")
                Spacer(minLength:0)
            }
            VStack(alignment:.leading,spacing:5) {
                Text(session.profile.name).font(Ink.title(28))
                    .lineLimit(1).truncationMode(.middle).help(session.profile.name)
                    .accessibilityAddTraits(.isHeader)
                if session.app != session.profile.name {
                    Text("For " + session.app)
                        .lineLimit(1).truncationMode(.middle).help(session.app)
                }
                Text(session.summary).font(.system(size:14))
                    .fixedSize(horizontal:false,vertical:true)
            }
            HStack(spacing:8) {
                Button { m.page = .controls } label: {
                    Label("Open controls",systemImage:"slider.horizontal.3")
                }.buttonStyle(PrimaryButton())
                Button {
                    if !m.edge.vertical { m.edge = .right }
                    m.page = .compare
                } label: {
                    Label(m.live ? "Stop and compare" : "Compare gestures",systemImage:"play.fill")
                }.buttonStyle(.quiet)
            }.padding(.top,3)
            if let action = session.lastAction {
                Ink.line(scheme).frame(height:1)
                Label("Last action  ·  " + action,systemImage:"clock")
                    .font(.callout).lineLimit(2).help(action)
            }
        }.padding(.horizontal,24).padding(.vertical,20)
            .background {
                // The stem runs off the lower edge of the card.
                PaperRibbon(plain:m.live ? nil:Ink.raised(scheme)).frame(width:330)
                    .padding(.top,16).padding(.bottom,-34)
                    .frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,24)
                    .clipShape(RoundedRectangle(cornerRadius:15,style:.continuous)).padding(1)
            }
            .background(FlowSurface(radius:16))
    }
}
