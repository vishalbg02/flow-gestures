import SwiftUI

extension Workspace {
    /// Opening a second window must never steal focus during a practice stroke,
    /// a recording, a tool approval or an edit.
    var canOpenSupport: Bool {
        !lesson.running && !runtime.running && !runtime.capturing && !showingEveryday &&
            !everyday.running && !editingShortcut && !volumeStrip.visible &&
            draft == nil && picker == nil && issue == nil
    }

    func openSupport(using open: OpenWindowAction) {
        guard canOpenSupport, NSApp.modalWindow == nil, NSApp.keyWindow?.attachedSheet == nil else { return }
        if live { input.invalidate() }
        open(id:"support")
        NSApp.activate()
    }
}

/// Local guidance stays available without a network connection. Only explicit
/// links leave FLOW. This view has no access to profiles or device diagnostics.
struct HelpSupportView: View {
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { Ink.accent(scheme) }

    enum Topic: String, CaseIterable {
        case gestures = "How do I start a gesture?"
        case reconnect = "What if the trackpad stops responding?"
        case background = "How do I keep gestures on when I close FLOW?"
        case profiles = "Why does a gesture change between apps?"
        case haptics = "Can I feel a tap while I practice?"

        var answer: String {
            switch self {
            case .gestures:
                "Choose Learn FLOW to practice. With the default gestures, move one finger about 1–2 cm inward from an edge, then turn along it without lifting. For top and bottom turns, hold Option before touching and keep it down until you lift."
            case .reconnect:
                "FLOW reconnects on its own. Touch the trackpad and lift once before starting a new gesture. If a second problem follows within a minute, gestures turn off. Open Controls and choose Turn on gestures. Include sound for volume or mute. Close any open FLOW menus before trying again."
            case .background:
                "Once gestures are on, close the window with the red button or ⌘W. To return, click FLOW in the menu bar and choose Open FLOW. Gestures pause while your Mac sleeps or is locked and come back when you return. If they were on when you quit with ⌘Q, they turn on again the next time FLOW opens."
            case .profiles:
                "A profile stores gestures and Quick Tools for an app. In Profiles, check whether the app has its own rules, is excluded, or uses Default. A pinned profile applies across apps except those you exclude."
            case .haptics:
                "Turn on Haptics in Learn FLOW. On supported trackpads, open Settings → Feedback, choose Strong and click Try pattern. Practice leaves volume, brightness and playback unchanged."
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                HStack(spacing:12) {
                    FlowMark().frame(width:50,height:43)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Help & Feedback").font(Ink.title(23))
                            .accessibilityAddTraits(.isHeader)
                        Text("Quick answers are available offline.").foregroundStyle(.soft)
                    }
                    Spacer(minLength:0)
                    Link(destination:SupportLinks.repo) {
                        Label("Star",systemImage:"star")
                    }.buttonStyle(.quiet)
                        .accessibilityLabel("Star FLOW on GitHub")
                        .help("Open the FLOW project and choose Star on GitHub.")
                }
                VStack(alignment:.leading,spacing:8) {
                    ForEach(Topic.allCases,id:\.self) { topic in
                        if topic != .gestures { PaperLine() }
                        DisclosureGroup {
                            Text(topic.answer).foregroundStyle(.soft)
                                .fixedSize(horizontal:false,vertical:true)
                                .frame(maxWidth:.infinity,alignment:.leading).padding(.top,5)
                        } label: {
                            Text(topic.rawValue).font(.system(size:14,weight:.semibold))
                        }
                    }
                }.disclosureGroupStyle(PaperDisclosure()).padding(.horizontal,18).padding(.vertical,10).background(FlowSurface())
                VStack(alignment:.leading,spacing:6) {
                    Text("Share feedback").font(Ink.title(16)).accessibilityAddTraits(.isHeader)
                    Text("GitHub access is required before launch. Reports may become public. Leave out personal details. Nothing is sent until you submit on GitHub.")
                        .foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                }
                VStack(alignment:.leading,spacing:0) {
                    destination("Report an issue","Describe what happened and how to reproduce it.","ladybug",SupportLinks.bug)
                    PaperLine()
                    destination("Suggest a feature","Tell us what you’d like to do with FLOW.","lightbulb",SupportLinks.feature)
                    PaperLine()
                    destination("Give feedback","Share what works well or feels confusing.","bubble.left",SupportLinks.feedback)
                }.background(FlowSurface()).clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
                Link("View FLOW on GitHub",destination:SupportLinks.repo).fontWeight(.semibold)
                    .foregroundStyle(accent).padding(.horizontal,4)
            }.frame(maxWidth:560,alignment:.leading).padding(24).frame(maxWidth:.infinity)
        }
        .frame(minWidth:460,minHeight:400)
        .background(FlowCanvas())
    }

    private func destination(_ title:String,_ detail:String,_ icon:String,_ url:URL) -> some View {
        Link(destination:url) {
            HStack(spacing:12) {
                Image(systemName:icon).font(.title3).foregroundStyle(accent).frame(width:23)
                VStack(alignment:.leading,spacing:3) {
                    Text(title).fontWeight(.semibold)
                    Text(detail).font(.callout).foregroundStyle(.soft)
                        .fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Image(systemName:"arrow.up.right").font(.system(size:12,weight:.bold)).foregroundStyle(.soft)
            }.padding(.horizontal,18).padding(.vertical,13).contentShape(Rectangle())
        }.buttonStyle(PaperPress(shape:Rectangle()))
            .accessibilityLabel(title + " on GitHub")
            .help(detail + " Opens GitHub in your browser.")
    }
}
