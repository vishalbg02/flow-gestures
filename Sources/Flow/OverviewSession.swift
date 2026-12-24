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
            let action = scope.config.resolve(trigger,app:appID,pinned:scope.pin).action
            if let reason = scope.issue(action) {
                if action != .off, !issues.contains(reason) { issues.append(reason) }
            } else { count += 1 }
        }
        self.available = count
        self.issues = issues
    }

    @MainActor init(_ m:Workspace) {
        let scope = SessionScope(config:m.config,pin:m.pinned,
                                 sound:m.sound.enabled && !m.sound.pending ? m.sound.current:nil,
                                 display:m.light?.display,playback:Playback.available,stabilize:m.stabilize)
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

    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:10) {
                Label(m.live ? "Gestures on" : "Gestures off",
                      systemImage:m.live ? "waveform" : "power")
                    .foregroundStyle(Color(rgb:m.live ? 0x76f0d5:0xb0d8ff))
                    .font(.system(size:13,weight:.semibold))
                Text("·").foregroundStyle(.white.opacity(0.6))
                Label(session.profile.excluded ? "Excluded app" : session.pinned ? "Pinned profile" : "Automatic",
                      systemImage:session.profile.excluded ? "hand.raised" : session.pinned ? "pin.fill":"arrow.triangle.2.circlepath")
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength:0)
                Image(nsImage:Brand.logo).resizable().scaledToFit().frame(width:37,height:31)
                    .accessibilityHidden(true)
            }
            VStack(alignment:.leading,spacing:5) {
                Text(session.profile.name).font(.system(size:32,weight:.semibold)).tracking(-0.8)
                    .lineLimit(1).truncationMode(.middle).help(session.profile.name)
                    .accessibilityAddTraits(.isHeader)
                if session.app != session.profile.name {
                    Text("For " + session.app).foregroundStyle(Color(rgb:0xaddefc))
                        .lineLimit(1).truncationMode(.middle).help(session.app)
                }
                Text(session.summary).font(.system(size:14)).foregroundStyle(Color(rgb:0xd3e6fa))
                    .fixedSize(horizontal:false,vertical:true)
            }
            HStack(spacing:17) {
                Button { m.page = .controls } label: {
                    Label("Open controls",systemImage:"slider.horizontal.3")
                }.buttonStyle(PrimaryButton())
                Button {
                    if !m.edge.vertical { m.edge = .right }
                    m.page = .compare
                } label: {
                    Label(m.live ? "Stop and compare" : "Compare gestures",systemImage:"play.fill")
                        .font(.system(size:14,weight:.semibold)).frame(minHeight:34).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }.padding(.top,3)
            if let action = session.lastAction {
                Divider().overlay(.white.opacity(0.16))
                Label("Last action  ·  " + action,systemImage:"clock")
                    .font(.callout).lineLimit(2).help(action)
            }
        }.padding(.horizontal,24).padding(.vertical,18)
            .foregroundStyle(.white)
            .background {
                GeometryReader { proxy in
                    FlowStrands().frame(width:proxy.size.width * 0.58,height:proxy.size.height)
                        .mask(LinearGradient(colors:[.clear,.white],startPoint:.leading,endPoint:.trailing))
                        .frame(maxWidth:.infinity,alignment:.trailing)
                }
            }
            .background(LinearGradient(colors:[Color(rgb:0x112038),Color(rgb:0x0e2748),Color(rgb:0x12375c)],
                                       startPoint:.leading,endPoint:.trailing))
            .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
    }
}
