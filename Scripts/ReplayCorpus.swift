import Foundation

// Offline analysis only. The executable links FlowCore without AppKit or action drivers.
// Each source has independent state. A final partial contact is never given a fake lift.
private struct Run {
    var route = LiveRouter()
    var proposals = [String]()
    var previews = 0
    var matches = 0
    var right = 0
    mutating func feed(_ f: Frame, _ config: Config, button: Bool, index: Int) {
        let effect = route.receive(f,config:config,app:"*",current:.clear,button:button,soundEnabled:true)
        if route.zone?.vertical == true && route.preview != nil { previews += 1 }
        if let side = route.matched, side.vertical, effect != nil {
            precondition(f.count == 0)
            matches += 1
            if side == .right { right += 1 }
            proposals.append("\(index):\(side == .right ? "R":"L")\(route.travel > 0 ? "+":"-")")
        }
    }
}

@main enum Corpus {
    static func main() throws {
        var direct = Config()
        if CommandLine.arguments.count == 2 {
            direct = try Storage.load(URL(fileURLWithPath:CommandLine.arguments[1]))
        }
        var turn = direct
        for side in [Trigger.left,.right] {
            let gain = direct.tuning(for:side,app:"*").gain
            direct.update(side,app:"*",tuning:Tuning(key:nil,fresh:false,gain:gain))
            turn.update(side,app:"*",tuning:Tuning(key:nil,fresh:false,gain:gain,inward:true))
        }
        var name = "", a = Run(), b = Run()
        var index = 0, lifts = 0, active = false, edgeStarts = 0, singles = 0, multiple = false
        print("file\tframes\tlifts\tsingle\tstartsAtSide\tpartialEnd\tdirect\tturn\tturnRight\tturnPreviewFrames\thits")
        while let line = readLine() {
            if line.hasPrefix("@") {
                precondition(name.isEmpty)
                name = String(line.dropFirst())
                a = Run(); b = Run()
                index = 0; lifts = 0; active = false; edgeStarts = 0; singles = 0; multiple = false
            } else if line == "." {
                precondition(!name.isEmpty && index > 0)
                print([name,String(index),String(lifts),String(singles),String(edgeStarts),
                       active ? "1":"0",String(a.matches),String(b.matches),String(b.right),
                       String(b.previews),b.proposals.joined(separator:",")].joined(separator:"\t"))
                name = ""
            } else {
                let fields = line.split(separator:" ")
                guard fields.count == 7, !name.isEmpty,
                      let f = Frame(line:"F \(index) " + fields.prefix(6).joined(separator:" ") + " 0")
                else { throw CocoaError(.fileReadCorruptFile) }
                index += 1
                if !f.approaching {
                    if !active && f.count > 0 {
                        multiple = false
                        if f.count == 1 && Recognizer().zone(f,turn)?.vertical == true { edgeStarts += 1 }
                    }
                    if f.count > 1 { multiple = true }
                    if active && f.count == 0 {
                        lifts += 1
                        if !multiple { singles += 1 }
                    }
                    active = f.count > 0
                }
                let button = fields[6] == "1"
                a.feed(f,direct,button:button,index:index)
                b.feed(f,turn,button:button,index:index)
            }
        }
        precondition(name.isEmpty)
    }
}
