import Foundation
import FlowCore

/// Availability is simulated. No Workspace, device probe, app lookup or live dispatch.
/// Only aggregate counts leave this process. The input file is read-only.
@main private enum CheckSessions {
    static func main() async {
        guard CommandLine.arguments.count <= 2 else { exit(2) }
        do {
            let url = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) }
            let original = try url.map { try Data(contentsOf:$0) }
            let config = try url.map { try Storage.load($0) } ?? Config.personal
            let passed = await verify(config)
            if let url, try Data(contentsOf:url) != original {
                print("FAIL settings changed during the run")
                exit(1)
            }
            guard passed else { exit(1) }
            print("PASS session outcomes and inventory checks")
        } catch {
            print("FAIL could not read or validate settings")
            exit(2)
        }
    }

    static func verify(_ config:Config) async -> Bool {
        let usable = config.profiles.filter { !$0.excluded }
        var scopes = 0, empty = 0, matched = 0, missed = 0, ordinary = 0, unexpected = 0
        var blocked = 0, recovered = 0, recoveryMisses = 0
        let fixed = SoundSnapshot(device:1,property:1,value:0.5,muted:false,canMute:false)
        let mutable = SoundSnapshot(device:2,property:1,value:0.5,muted:true,canMute:true)
        for pin in [nil] + usable.map({ Optional($0.id) }) {
            for sound in [nil,fixed,mutable] {
                for display in [false,true] {
                    for player in [false,true] {
                        let scope = SessionScope(config:config,pin:pin,sound:sound,display:display ? 1:nil,
                                                 playback:player,stabilize:false)
                        guard let report = await SessionRehearsal.run(scope) else {
                            print("FAIL unexpected cancellation or invalid rules")
                            exit(1)
                        }
                        scopes += 1
                        // Count expected trials independently from the menu's availability logic.
                        var slides = 0, taps = 0
                        for profile in usable where pin == nil || profile.id == pin {
                            for trigger in Trigger.allCases where trigger != .shortcut {
                                let action = config.resolve(trigger,app:profile.id,pinned:pin).action
                                switch action {
                                case .off,.zoom: continue
                                case .volume where sound == nil: continue
                                case .mute where sound?.canMute != true: continue
                                case .brightness where !display: continue
                                case .tracks where !player, .play where !player: continue
                                default: break
                                }
                                if trigger.doubleTap { taps += 1 } else { slides += 1 }
                            }
                        }
                        let sequence = report.sequence
                        guard report.intended == slides*2 + taps, report.ordinary == slides*6 + taps*5,
                              sequence.interruptions == slides*6, sequence.expected == slides*6,
                              sequence.blocked == sequence.interruptions,
                              !report.canStart(nil,inventory:.found(1,1)),
                              !report.canStart(scope,inventory:.found(2,2)),
                              !report.canStart(scope,inventory:.found(0,0)),
                              report.canStart(scope,inventory:.found(1,1)) ==
                                (slides+taps > 0 && report.matched == report.intended && sequence.matched == sequence.expected)
                        else {
                            print("FAIL session \(scopes) coverage, interruption handling or start eligibility")
                            exit(1)
                        }
                        if slides + taps == 0 { empty += 1 }
                        matched += report.matched
                        missed += report.intended - report.matched
                        ordinary += report.ordinary
                        unexpected += report.unexpected
                        blocked += sequence.blocked
                        recovered += sequence.matched
                        recoveryMisses += sequence.expected - sequence.matched
                    }
                }
            }
        }
        print("\(scopes) simulated sessions, \(empty) without actions. Inventory and route coverage verified.")
        print("Intended \(matched)/\(matched+missed), unintended \(unexpected)/\(ordinary), interruptions blocked \(blocked), recovered \(recovered)/\(recovered+recoveryMisses).")
        guard matched + missed > 0 else {
            print("FAIL no enabled actions to verify")
            return false
        }
        guard missed == 0, unexpected == 0, recoveryMisses == 0 else {
            print("FAIL missed actions, unexpected matches or failed recoveries. Review the gesture rules.")
            return false
        }
        return true
    }
}
