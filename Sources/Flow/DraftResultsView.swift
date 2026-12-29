import SwiftUI
import FlowCore

/// Only the last explicitly saved practice run. The file has no profile or tuning identity.
enum DraftReport:Equatable {
    case absent, unreadable, saved(Summary)

    struct Summary:Equatable {
        let version:String
        let completed:Date
        let rows:[Row]
        var firstTries:Int { rows.filter { $0.attempts == 1 }.count }
        var attempts:Int { rows.reduce(0) { $0 + $1.attempts } }
        var retries:Int { attempts - rows.count }
    }

    struct Row:Equatable, Identifiable {
        let edge:Trigger
        let direction:String
        let attempts:Int
        let reasons:[String:Int]
        let activation:Session.TrialActivation?
        var method:String { activation?.label ?? "Method unrecorded" }
        var id:String { edge.rawValue + direction }
        var detail:String {
            if attempts == 1 { return "First try" }
            let sorted = reasons.keys.sorted { a,b in
                let x = reasons[a] ?? 0, y = reasons[b] ?? 0
                return x == y ? a < b : x > y
            }
            return sorted.compactMap { reason in
                guard let label = labels[reason], let count = reasons[reason] else { return nil }
                return count == 1 ? label : "\(label) ×\(count)"
            }.joined(separator:" · ")
        }
    }

    // Earlier reports group every modifier issue together. Keep the original level of detail.
    private static let labels = [
        "key":"Modifier issue", "keyMissing":"Key missing at touch",
        "keyEarly":"No fresh key press", "keyChanged":"Key changed during contact",
        "offEdge":"Started outside edge", "extraTouch":"Extra contact",
        "click":"Click or drag", "interrupted":"Contact interrupted",
        "earlyTurn":"Turned too soon", "tooShort":"Moved too little inward",
        "tooFar":"Moved too far inward", "drift":"Drifted after turning",
        "wrongDirection":"Wrong direction", "shortSlide":"Final slide too short"
    ]
    private static let limit = 8192
    private struct Payload:Decodable {
        let version:String
        let completed:Date
        let results:[Session.DraftCounts]
    }

    static func load(from directory:URL) -> Self {
        let file = directory.appendingPathComponent("draft-counts-latest.json")
        guard file.isFileURL else { return .unreadable }
        guard FileManager.default.fileExists(atPath:file.path) else { return .absent }
        do {
            guard try file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else { return .unreadable }
            let handle = try FileHandle(forReadingFrom:file)
            defer { try? handle.close() }
            return decode(try handle.read(upToCount:limit+1) ?? Data())
        } catch { return .unreadable }
    }

    static func decode(_ data:Data) -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard data.count <= limit, let payload = try? decoder.decode(Payload.self,from:data),
              (1...4).contains(payload.results.count),
              Set(payload.results.map(\.edge)).count == payload.results.count else { return .unreadable }
        let version = payload.version
        let parts = version.components(separatedBy:".")
        guard version == "local" || (parts.count <= 3 && parts.allSatisfy({
            (1...8).contains($0.count) && $0.allSatisfy { "0123456789".contains($0) }
        })) else { return .unreadable }
        var rows:[Row] = []
        for result in payload.results {
            guard Studio.edges.contains(result.edge), result.attempts.count == 2,
                  result.activation?.supports(result.edge) != false, result.retries.count == 2 else { return .unreadable }
            let names = result.edge.vertical ? ["Up","Down"] : ["Right","Left"]
            for i in 0..<2 {
                let count = result.attempts[i], reasons = result.retries[i]
                guard (1...1_000_000).contains(count),
                      reasons.allSatisfy({ labels[$0.key] != nil && (1..<count).contains($0.value) }),
                      reasons.values.reduce(0,+) == count-1 else { return .unreadable }
                rows.append(Row(edge:result.edge,direction:names[i],attempts:count,reasons:reasons,activation:result.activation))
            }
        }
        return .saved(Summary(version:version,completed:payload.completed,rows:rows))
    }
}

struct DraftResultsView:View {
    let report:DraftReport
    @State var expanded = false

    var body:some View {
        switch report {
        case .absent: EmptyView()
        case .unreadable:
            Label("Couldn’t read the last saved practice counts.",systemImage:"exclamationmark.triangle")
                .foregroundStyle(.soft)
        case .saved(let summary):
            Card {
                DisclosureGroup(isExpanded:$expanded) {
                    VStack(alignment:.leading,spacing:10) {
                        ForEach(summary.rows) { row in
                            PaperLine()
                            HStack(alignment:.firstTextBaseline) {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(row.edge.rawValue + " · " + row.direction)
                                    Text(row.method).font(.caption).foregroundStyle(.soft)
                                }.frame(width:150,alignment:.leading)
                                Text(row.detail).foregroundStyle(.soft)
                                    .fixedSize(horizontal:false,vertical:true)
                                Spacer()
                                Text(row.attempts == 1 ? "1 try" : "\(row.attempts) tries").monospacedDigit()
                            }
                        }
                        Text("Counts reflect the last saved practice. Your current rules may differ.")
                            .font(.callout).foregroundStyle(.soft)
                    }.padding(.top,6)
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Label("Last saved practice",systemImage:"hand.draw").font(.headline)
                        Text("FLOW \(summary.version)  ·  \(summary.completed.formatted())")
                            .font(.callout).foregroundStyle(.soft)
                        Text("\(summary.firstTries) of \(summary.rows.count) directions on the first try  ·  \(summary.attempts) attempts")
                            .monospacedDigit().fixedSize(horizontal:false,vertical:true)
                    }
                }
            }.disclosureGroupStyle(PaperDisclosure())
        }
    }
}
