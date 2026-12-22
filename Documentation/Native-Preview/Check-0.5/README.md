# FLOW 0.5.1 · Gesture check and guided trial

21 December 2026 · Apple silicon · macOS 27.2.1 · Build 9 · Local evaluation

**Release status** remains open. The [launch checklist](../../Planning/Launch-Features.md) tracks acceptance. The current build improves the way turns are detected and lets someone compare or rehearse a change before deciding to save it.

## Try the changes

Use **⌘K → Check all gestures → Try without saving**. Starting FLOW with `--try-draft` requests the trial once when there is a valid suggestion. A paused or recovering app stays paused. Opening the guide only shows an example. **Start** begins practice for one edge. Lift after the checkmark, repeat in the other direction, then choose **Next edge**. The guide can wait while you read.

[Side guide](Update/Draft-side.png) · [Bottom guide](Update/Draft-bottom.png) · [Workflow preview](Update/WorkflowReady.png)

The trial leaves volume, pointer filtering and action dispatch off. Closing discards the trial. After completing all changed edges, **Save counts & close** optionally writes the latest aggregate report to `~/Library/Application Support/local.flow.studio/Practice/draft-counts-latest.json`. It includes build version, completion time, edges, attempt counts and retry reasons. Each row lists up then down on a side, or right then left on the top or bottom. Repeating an edge replaces its counts. Finger paths, app identifiers and destinations are excluded. The original practice summary stays separate. Applying settings takes a separate review and save.

## What the evidence measures

| Check | Observed | Interpretation |
| --- | --- | --- |
| [Five saved profiles](Update/audit.log) | 50/50 intended matches and 15/170 unintended. The draft gave 50/50 and 0/170. | The same generated examples are evaluated under both configurations. Apps inherit the proposed Default tuning unless overridden. Actions and tools stay unchanged. |
| [Public recordings](Update/replay.log) | 656 files, 132,280 frames, zero proposals in the isolated turn tests | The [source search and limitations](../Turn-0.4/Corpus/README.md) explain the file formats and missing intended-turn labels. |
| [Full routing](Update/routes.log) | 6,560 replays per configuration. Saved rules gave 5 proposals and 205 level preview frames. The unsaved draft gave zero of each. | Each file ran for five profiles with no key and a simulated fresh Option press. One Synaptics file produced all five bottom proposals. Two ChromiumOS palm recordings produced preview frames on the left. Counts include repeated input. |
| [Composed paths](Update/reference.log) | Draft matched 1,920/1,920 in the correct direction on lift and blocked 1,920 extra-contact and 1,920 changed-app trials | These are transformed segments with known expected outcomes. No hardware commands ran. |
| [Rounded bends](Update/curves.log) | 1,920/1,920 compared with [1,800](old-curves.log) before the curve changes | Generated bends vary depth, length, radius, direction, side and sample count. |
| [Timing and position jitter](Update/ellipses.log) | 8,982/9,000 compared with 8,904/9,000 in 0.5.0. 78 recovered, zero previously matched cases lost, 18 missed. | The first seed informed tuning. The other two seeds independently matched 2,997 and 2,991 of 3,000. These simulations cannot measure real-world accuracy. |
| [Previous physical run](../Turn-0.4/Coach/Physical.json) | Right edge on 0.4.1 took three upward tries and two downward tries | That build did not retain causes. This is historical evidence only. |

The proposal changes the left edge to a keyless inward turn. Top and bottom require a fresh Option press and a turn. The right edge already used a turn. The recognizer now evaluates early inward travel before a rounded bend while keeping the minimum depth, maximum depth, final travel and release requirements. Review lists changed slides separately from double taps.

## Launch coverage

| Area | Available in the local app | Evidence still required |
| --- | --- | --- |
| Physical input and levels | Four edges, configurable zones, activation, precision, volume, brightness, media and mute, step feedback, HUD and optional stabilization | Repeat deliberate and ordinary movements on supported Macs. Qualify drag, palm, pointer drift, separate mouse, haptics, fixed outputs, display and device changes. |
| Customization | Profile overrides, exclusions, pinning, six presets, import review, before and after comparison, undo and recovery | Validate permission loss and restoration on signed upgrades and complete the independent setup study. |
| Quick Tools | Keyboard and visible pad selection, destination review, screen-edge settings with display change disarm, paired windows, recipes and [timed rehearsal](Update/WorkflowReady.png) | Test physical screen boundaries and restore on multiple displays. Timed workflows simulate steps. They do not execute a sequence of external actions. |
| Maintenance | Menu bar, startup recovery, local inventory, optional update checks and signature verification | Validate trusted distribution, revocation, clean installation, update rollback and compatibility across the supported OS matrix. |
| Broader roadmap | See the [product plan](../../../FLOW-PLAN.md) | General remapping, per-device rules, branching and executable workflows, extensions, gallery, sync and keyboard lighting remain outside the verified feature set. |

## Local verification

[Installed build check](Update/installed.log) records 213 debug tests and 196 optimized tests passed. The installed executable, helper, icon, resources and metadata matched the packaged hashes. FLOW started with the trial request, reported ready and had no capture helper running at the check. Settings, their backup and the previous physical report remained byte-identical. Guide images come from native rendering tests. The installed window still needs an interactive check.

## Reproduce

Run `./Scripts/verify-local.sh` from the project root on macOS. Pass the absolute path to a settings file to also check saved rules read-only. Public data is pinned in the [manifest](../../../Scripts/TraceSources.tsv). The initial fetch needs network access. Replay and simulation run without UI actions. The inventory command enumerates devices without starting a contact stream.

[Debug tests](Update/debug.log) · [Optimized tests](Update/release.log) · [Package](Update/package.log) · [Inventory](Update/device.log) · [Bundle hashes](Update/Build.sha256) · [Distribution preflight](Update/preflight.log)

Local packaging uses ad hoc signing with hardened runtime. Run `./Scripts/release-preflight.sh .build/FLOW.app` separately. The release check blocks this build on seven items covering the expected team plus trusted signatures, team membership and notarization for FLOW and its helper. No external distribution was attempted.

The files at this directory level record the preceding 0.5.0 check. The Update folder holds 0.5.1 evidence. Neither the automated replay nor rendering tests establish a physical pass.
