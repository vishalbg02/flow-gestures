import Foundation

// Replay every supplied contact as though the user had pressed Option just
// before it. Both edges use a level action to count potential HUD previews.
@main enum HorizontalReplay {
    static func main() throws {
        var config = Config()
        for edge in [Trigger.top,.bottom] {
            config.update(edge,app:"*",action:.brightness,tuning:Tuning(key:.option,fresh:true,gain:1,inward:true))
        }
        precondition(config.error == nil)
        var files = 0, frames = 0, starts = 0, hits = 0, previews = 0
        var down = false, name = "", router = LiveRouter()
        while let line = readLine() {
            if line.hasPrefix("@") {
                precondition(name.isEmpty)
                name = String(line.dropFirst())
                router = LiveRouter()
                down = false
            } else if line == "." {
                precondition(!name.isEmpty)
                files += 1
                name = ""
            } else {
                let fields = line.split(separator:" ")
                guard !name.isEmpty,fields.count == 7,
                      let frame = Frame(line:"F \(frames) "+fields.prefix(6).joined(separator:" ")+" 0") else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                frames += 1
                if !frame.approaching {
                    if !down && frame.count > 0 {
                        router.sample(.clear,at:frame.time-0.002,button:false)
                        router.sample(.one(.option),at:frame.time-0.001,button:false)
                        if frame.count == 1, let zone = Recognizer().zone(frame,config),zone == .top || zone == .bottom { starts += 1 }
                    }
                    down = frame.count > 0
                }
                let effect = router.receive(frame,config:config,app:"*",current:.one(.option),button:fields[6]=="1")
                if router.zone == .top || router.zone == .bottom, router.preview != nil { previews += 1 }
                if router.matched == .top || router.matched == .bottom, effect != nil {
                    print("Matched \(name)")
                    hits += 1
                }
            }
        }
        print("Files \(files), frames \(frames), top or bottom starts \(starts), turn previews \(previews), proposals \(hits)")
        guard name.isEmpty, files == 656, frames == 132280, starts > 0, hits == 0, previews == 0 else { exit(1) }
    }
}
