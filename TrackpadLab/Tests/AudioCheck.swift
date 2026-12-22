import Foundation

@main enum AudioCheck {
    static func main() {
        guard let trial=AudioTrial() else {print("Muted, low or unsupported output. Skipped.");exit(2)}
        print("Output is unmuted with a writable volume property")
        guard CommandLine.arguments.dropFirst().first=="--attenuate-and-restore" else {return}
        // Synthetic downward slide through the real adapter. Never more than one step.
        var edge=Edge()
        for (index, y) in [0.60,0.58,0.54].enumerated() {
            let frame=Sample("F \(index+1) \(1.0+Double(index)*0.02) 1 1 \(index==0 ? 3:4) 0.98 \(y)")!
            edge.receive(frame)
            if !trial.sample(frame,state:edge.state) { print("Changed route or level. Aborted.");exit(3) }
        }
        Thread.sleep(forTimeInterval:0.20)
        let reduced=trial.writes==1 && trial.verifyExpected()
        let restored=trial.restore()
        Thread.sleep(forTimeInterval:0.20)
        let confirmed=restored && trial.verifyExpected()
        print("single downward step verified=\(reduced) starting level verified=\(confirmed)")
        if !reduced || !confirmed {exit(4)}
    }
}
