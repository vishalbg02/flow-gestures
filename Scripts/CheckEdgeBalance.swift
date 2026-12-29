import Foundation

// Draws natural finger movements in millimeters, so every edge faces the same
// physical test. With recordings on standard input it also counts how often
// ordinary one-finger use would start an Easy slide.
@main enum EdgeBalance {
    static let wide = 125.0, tall = 77.0
    static func run(_ frames:[Frame],_ config:Config,_ key:Press) -> [Trigger] {
        var router = LiveRouter()
        router.sample(.clear,at:0,button:false); router.sample(key,at:0.5,button:false)
        return frames.compactMap { router.receive($0,config:config,app:"*",current:key,soundEnabled:true) == nil ? nil:router.matched }
    }
    /// Depth and position in millimeters from the edge and from its middle.
    static func frames(_ edge:Trigger,_ path:[(depth:Double,along:Double)]) -> [Frame] {
        var out = [Frame]()
        for (i,p) in path.enumerated() {
            let depth = max(0.5,p.depth)
            let x = edge == .left ? depth:edge == .right ? wide-depth:wide/2+p.along
            let y = edge == .bottom ? depth:edge == .top ? tall-depth:tall/2+p.along
            out.append(Frame(1+Double(i)*0.012,min(1,max(0,x/wide)),min(1,max(0,y/tall)),area:9))
        }
        return out + [Frame(1+Double(path.count)*0.012,0,0,count:0)]
    }
    static func main() throws {
        let precise = Config.personal, easy = precise.settingEasy(true)
        var failed = false
        for (name,config) in [("easy",easy),("precise",precise)] {
            for edge in Studio.edges {
                var hits = 0, total = 0
                for direction in [1.0,-1] { for start in [2.0,3.5,5,6.5] { for length in [22.0,30,38] {
                    for lean in [-18.0,-9,0,9,18] { for bow in [-3.0,0,3] { for offset in [-14.0,0,14] {
                        if !edge.vertical || abs(offset*direction+length) < 34 {
                            var path = [(depth:Double,along:Double)]()
                            let inward = name == "easy" ? 0.0:13
                            if inward > 0 { for i in 0..<10 { path.append((start+inward*Double(i)/10,offset)) } }
                            for i in 0...22 {
                                let t = Double(i)/22, s = length*t
                                path.append((start+inward+s*tan(lean * .pi/180)+bow*4*t*(1-t),offset+direction*s))
                            }
                            let key:Press = name == "precise" && !edge.vertical ? .one(.option):.clear
                            total += 1
                            if run(frames(edge,path),config,key) == [edge] { hits += 1 }
                        }
                    } } }
                } } }
                let rate = Double(hits)/Double(total)
                if rate < (name == "easy" ? 0.90:0.65) { failed = true }
                print(name,edge.rawValue,"\(hits) of \(total)",String(format:"%.1f%%",rate*100))
            }
        }
        guard CommandLine.arguments.contains("--recordings") else { exit(failed ? 1:0) }
        var router = LiveRouter(), contacts = 0, down = false, found = [Trigger:Int](), files = 0
        while let line = readLine() {
            if line.hasPrefix("@") { router = LiveRouter(); down = false; files += 1; continue }
            let f = line.split(separator:" ")
            guard f.count == 7, let frame = Frame(line:"F 1 "+f.prefix(6).joined(separator:" ")+" 0") else { continue }
            if !frame.approaching { if !down && frame.count == 1 { contacts += 1 }; down = frame.count > 0 }
            if router.receive(frame,config:easy,app:"*",current:.clear,button:f[6] == "1",soundEnabled:true) != nil, let m = router.matched { found[m,default:0] += 1 }
        }
        print("Recordings \(files), contacts \(contacts)",Studio.edges.map { "\($0.rawValue) \(found[$0] ?? 0)" }.joined(separator:", "))
    }
}
