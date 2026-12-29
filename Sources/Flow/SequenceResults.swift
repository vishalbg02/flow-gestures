import SwiftUI
import FlowCore

struct SequenceResults:View {
    let result:SequenceAudit
    @State var expanded = false

    var body:some View {
        if result.expected > 0 {
            Card {
                DisclosureGroup(isExpanded:$expanded) {
                    VStack(alignment:.leading,spacing:10) {
                        Text("Each enabled edge gets both directions at three speeds. After every interruption, FLOW tries the slide again with the same gesture recognizer.")
                        Text("Interruptions include a second finger, a click, a wider contact, a delay, an app switch and a modifier change.")
                            .foregroundStyle(.soft)
                        ForEach(result.issues.indices,id:\.self) { index in
                            let issue = result.issues[index]
                            PaperLine()
                            Text(issue.profile + " · " + issue.edge.rawValue).font(.headline)
                            Text(issue.detail).foregroundStyle(.soft)
                        }
                        if !result.issues.isEmpty {
                            Text("Check the start zone and activation method in Gestures.")
                                .foregroundStyle(.warning)
                        }
                    }.font(.callout).fixedSize(horizontal:false,vertical:true).padding(.top,8)
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Label("Repeated slides · Simulation",systemImage:"repeat").font(.headline)
                        Text("\(result.blocked) of \(result.interruptions) interruptions blocked  ·  \(result.matched) of \(result.expected) follow-up slides matched")
                            .monospacedDigit().fixedSize(horizontal:false,vertical:true)
                        if !result.issues.isEmpty {
                            Label("Review affected edges",systemImage:"exclamationmark.triangle")
                                .font(.callout).foregroundStyle(.warning)
                        }
                    }
                }
            }.disclosureGroupStyle(PaperDisclosure())
        }
    }
}
