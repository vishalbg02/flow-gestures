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
    private var accent: Color { Color(rgb:scheme == .dark ? 0x80cfff : 0x1558bf) }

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
                "If FLOW reconnects, touch the trackpad and lift once before starting a new gesture. If it stays disconnected, open Controls and choose Turn on gestures. Include sound for volume or mute. Close any open FLOW menus before trying again."
            case .background:
                "Once gestures are on, close the window with the red button or ⌘W. To return, click FLOW in the menu bar and choose Open FLOW. Quitting with ⌘Q stops gestures."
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
                    Image(nsImage:Brand.icon).resizable().scaledToFit().frame(width:54,height:54)
                        .accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:4) {
                        Text("Help & Feedback").font(.system(size:24,weight:.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Text("Quick answers are available offline.").foregroundStyle(.secondary)
                    }
                    Spacer(minLength:0)
                    Link(destination:SupportLinks.repo) {
                        Label("Star",systemImage:"star").fontWeight(.medium)
                    }.foregroundStyle(accent)
                        .accessibilityLabel("Star FLOW on GitHub")
                        .help("Open the FLOW project and choose Star on GitHub.")
                }
                Card {
                    ForEach(Topic.allCases,id:\.self) { topic in
                        if topic != .gestures { Divider() }
                        DisclosureGroup {
                            Text(topic.answer).foregroundStyle(.secondary)
                                .fixedSize(horizontal:false,vertical:true)
                                .frame(maxWidth:.infinity,alignment:.leading).padding(.top,5)
                        } label: {
                            Text(topic.rawValue).fontWeight(.medium)
                        }
                    }
                }
                VStack(alignment:.leading,spacing:6) {
                    Text("Share feedback").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text("GitHub access is required before launch. Reports may become public. Leave out personal details. Nothing is sent until you submit on GitHub.")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Card {
                    destination("Report an issue","Describe what happened and how to reproduce it.","ladybug",SupportLinks.bug)
                    Divider()
                    destination("Suggest a feature","Tell us what you’d like to do with FLOW.","lightbulb",SupportLinks.feature)
                    Divider()
                    destination("Give feedback","Share what works well or feels confusing.","bubble.left",SupportLinks.feedback)
                }
                Link("View FLOW on GitHub",destination:SupportLinks.repo)
                    .foregroundStyle(accent).padding(.horizontal,4)
            }.frame(maxWidth:560,alignment:.leading).padding(24).frame(maxWidth:.infinity)
        }
        .frame(minWidth:460,minHeight:400)
        .background(Color(rgb:scheme == .dark ? 0x0e141e : 0xf3f6fb))
    }

    private func destination(_ title:String,_ detail:String,_ icon:String,_ url:URL) -> some View {
        Link(destination:url) {
            HStack(spacing:12) {
                Image(systemName:icon).font(.title3).frame(width:23)
                VStack(alignment:.leading,spacing:3) {
                    Text(title).fontWeight(.semibold)
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Image(systemName:"arrow.up.right").font(.callout)
            }.foregroundStyle(accent).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(title + " on GitHub")
            .help(detail + " Opens GitHub in your browser.")
    }
}
