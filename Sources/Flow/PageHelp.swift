import SwiftUI

/// The same short summary is available by hovering in the sidebar or opening
/// the question mark. Reading help never changes a profile or starts a session.
struct PageHelp {
    let title: String
    let summary: String
    let tips: [(String,String)]

    static func guide(for page: Page, pane: PreferencePane = .general) -> Self? {
        switch page {
        case .controls:
            return Self(title:"Controls",summary:"See what each edge does, practice a gesture or turn gestures on.",tips:[
                ("Try it","Select an edge to practice without changing sound, brightness or playback."),
                ("Turn on gestures","Review the controls. Include sound for volume and mute."),
                ("Keep gestures on","Use the red close button or ⌘W. Reopen FLOW from the menu bar. They return after sleep, a locked screen or reopening FLOW."),
                ("Direct controls","The sliders and playback buttons work even with gestures off.")
            ])
        case .gestures:
            return Self(title:"Gestures",summary:"Choose an edge, its action and the movement that starts it.",tips:[
                ("Inward turn","Move about 1–2 cm from the edge toward the center, then turn along the edge without lifting."),
                ("Hold Option","For top and bottom Option turns, hold the key before touching. Take your time and keep it down to repeat."),
                ("Your own actions","Choose Press keys or Apple Shortcut, then set what the gesture runs."),
                ("Apple Shortcut","FLOW asks before a Shortcut’s first run."),
                ("Sensitivity","A higher value changes volume or brightness with less finger travel.")
            ])
        case .profiles:
            return Self(title:"Profiles and apps",summary:"A profile is a set of gestures and Quick Tools. An app is where you use them.",tips:[
                ("Default","Apps without a profile use Default. An app can also keep some default gestures and change others."),
                ("Add app","For example, add Music and change its right edge to switch tracks. Other apps keep their own actions."),
                ("Pin or exclude","Pin one profile to use it across apps. Excluded apps still ignore gestures and the Quick Tools shortcut.")
            ])
        case .tools:
            return Self(title:"Quick Tools",summary:"Keep apps, websites and Apple Shortcuts together for the task at hand.",tips:[
                ("Picker","Open the picker to choose a tool from the active profile. Set a keyboard shortcut in Settings."),
                ("Arrange two windows","Choose two windows to put side by side. This moves and resizes the windows on your Mac."),
                ("Workflows","Put tools in a sequence. Review each step before it opens.")
            ])
        case .setup:
            return Self(title:"Learn FLOW",summary:"Try each gesture on your trackpad without changing any levels or starting playback.",tips:[
                ("Watch first","Choose a gesture and follow the path on the picture. Choose Try when you’re ready."),
                ("Use one finger","Touch lightly without clicking. Keep any requested key down until you lift."),
                ("Easy or Precise","Easy is a plain slide, but pointing near an edge can start it. Precise needs a turn."),
                ("Finish anytime","Open Controls leaves gestures off. Come back to Learn FLOW whenever you want to practice.")
            ])
        case .settings:
            switch pane.destination {
            case .general, .updates:
                return Self(title:"General settings",summary:"Choose how FLOW looks, starts and responds to gestures.",tips:[
                    ("Appearance","Follow your Mac’s appearance or choose a light or dark window. Reduce motion simplifies animations."),
                    ("Menu bar only","This hides FLOW in the Dock. Open FLOW again from its icon at the top of your screen."),
                    ("Open at login","Start FLOW when you sign in. Gestures turn on again if they were on last time."),
                    ("Updates","FLOW contacts GitHub only when you choose Check for updates or turn on checks at launch.")
                ])
            case .feedback:
                return Self(title:"Feedback",summary:"Choose when levels change and what you see and feel as you slide.",tips:[
                    ("Live or On lift","Live adjusts as you move. On lift waits for you to finish, so an interrupted slide leaves the level alone."),
                    ("Haptics","Feel a tap on supported trackpads during gestures and practice. Try pattern leaves your levels alone."),
                    ("Fine adjustments","Live levels start small and then follow your finger. This setting uses smaller steps for levels set on lift.")
                ])
            case .tools:
                return Self(title:"Opening Quick Tools",summary:"Set up ways to open the picker while working in another app.",tips:[
                    ("Keyboard shortcut","Choose a key combination you don’t already use in other apps."),
                    ("Screen edge","Hold the shown keys and pause the pointer at the side of your display. This works separately from touching a trackpad edge."),
                    ("Timing","Wait controls how long to pause. Cooldown prevents a second opening too soon.")
                ])
            case .recovery:
                return Self(title:"Recovery",summary:"Compare a previous copy or the original settings with your current setup.",tips:[
                    ("Previous settings","Review the backup from before your last saved change."),
                    ("Factory defaults","See what would change if you reset your gestures, app profiles and tools."),
                    ("Review first","Check the changes before saving. Cancel to keep your current setup.")
                ])
            }
        case .overview, .test, .compare, .audit, .diagnostics:
            return nil
        }
    }
}

struct PageHelpButton: View {
    let guide: PageHelp
    @State private var showing = false
    var body: some View {
        Button { showing.toggle() } label: {
            Image(systemName:"questionmark.circle").font(.system(size:17))
        }.buttonStyle(FlowIconButton())
            .accessibilityLabel("Help with " + guide.title)
            .help(guide.summary)
            .popover(isPresented:$showing) { PageHelpContent(guide:guide) }
    }
}

struct PageHelpContent: View {
    let guide: PageHelp
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text(guide.title).font(Ink.title(16)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.quietSmall).keyboardShortcut(.cancelAction)
            }
            Text(guide.summary).fixedSize(horizontal:false,vertical:true)
            PaperLine()
            ForEach(guide.tips.indices,id:\.self) { index in
                let tip = guide.tips[index]
                VStack(alignment:.leading,spacing:3) {
                    Text(tip.0).font(.headline)
                    Text(tip.1).foregroundStyle(.soft).fixedSize(horizontal:false,vertical:true)
                }.accessibilityElement(children:.combine)
            }
        }.frame(width:306,alignment:.leading).padding(20).background(FlowCanvas())
    }
}
