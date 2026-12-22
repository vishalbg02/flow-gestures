import AppKit
import SwiftUI

final class Session: ObservableObject {
    @Published var running=false
    @Published var guided=true
    @Published var everyday=true
    @Published var stressMode=true
    @Published var stabilizeStress=true
    @Published var speedMode=true
    @Published var fastOnly=CommandLine.arguments.contains("--fast-check")
    @Published var comparisonMode=true
    @Published var useModifier=true
    @Published var slideKey=SlideKey.option
    var modifierTrial:Bool {crossTrial && useModifier}
    private var modifierState:ModifierSample {
        guard let selected=cross.key else {return .clear}
        let flags=NSEvent.modifierFlags.intersection([.command,.option,.control,.shift,.function])
        if flags.isEmpty {return .clear}
        let pressed:SlideKey
        switch flags {
        case .option:pressed = .option
        case .control:pressed = .control
        case .command:pressed = .command
        case .shift:pressed = .shift
        default:return .other
        }
        return pressed==selected ? .selected:pressed==selected.alternate ? .alternate:.other
    }
    @Published var crossMode=true
    var crossTrial:Bool {everyday && stressMode && crossMode && !fastOnly}
    private(set) var cross=CrossTrial()
    @Published var activationMode=true
    var activationTrial:Bool {everyday && stressMode && activationMode && !fastOnly && !crossTrial}
    private(set) var activation=ActivationTrial()
    @Published var probeMode=true
    var probeTrial:Bool {everyday && stressMode && probeMode && !crossTrial && !fastOnly && !activationTrial}
    var holdTrial:Bool {comparisonMode && speedTrial && !fastOnly}
    var fastTrial:Bool {fastOnly && speedTrial}
    var speedTrial:Bool {speedMode && pointerStress}
    private(set) var stress=Stress()
    var pointerStress:Bool {stressMode && stabilizeStress && !crossTrial && !probeTrial && !activationTrial}
    private var stressFocused:Bool {NSApp.isActive && NSApp.keyWindow?.delegate is Delegate}
    private var motionSnapshot:Stress.Motion {
        Stress.Motion(cursor:NSEvent.mouseLocation,filtered:pointer.filtered,nonzero:pointer.nonzeroMoves,early:pointer.earlyMoves,
                      dx:pointer.suppressedX,dy:pointer.suppressedY)
    }
    private var safePointer:Bool {
        guard let window=NSApp.windows.first(where:{$0.delegate is Delegate}),
              let bounds=window.contentView?.bounds else {return false}
        return bounds.insetBy(dx:bounds.width*0.13,dy:bounds.height*0.25).contains(window.mouseLocationOutsideOfEventStream)
    }
    func skipStress() {
        guard stressMode,running,ready else {return}
        if crossTrial {
            cross.skip(now);needsRefresh=true;checkCrossProgress();return
        }
        if activationTrial {
            activation.skip(now);needsRefresh=true
            if activation.done {stop("Activation test complete")}
            return
        }
        pointer.release();stress.skip(now);needsRefresh=true
        if stress.done {stop("Stress test complete")}
    }
    private func trialEvent(drag:Bool=false,scroll:Bool=false,button:Bool=false) {
        if activationTrial {activation.localEvent(drag:drag,scroll:scroll,button:button)}
        else {stress.localEvent(drag:drag,scroll:scroll,button:button)}
    }
    private func watchStress() {
        if let watcher=NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown,.leftMouseDragged,.scrollWheel],handler:{ [weak self] event in
            guard let self=self,self.running,self.stressMode,event.window?.delegate is Delegate else {return event}
            if event.type == .scrollWheel && event.momentumPhase.isEmpty && abs(event.scrollingDeltaY)>0 {
                self.pointer.release();self.trialEvent(scroll:true)
            } else if event.type == .leftMouseDragged {
                self.pointer.release();self.trialEvent(drag:true)
            } else if event.type == .leftMouseDown {self.pointer.release();self.trialEvent(button:true)}
            return event
        }) {watchers.append(watcher)}
    }
    private(set) var normal=Everyday()
    private(set) var elapsed=0.0
    private var activity:NSObjectProtocol?
    private var observationStart:Double?
    var isSettling:Bool {running && everyday && (observationStart == nil || now < observationStart!)}
    var everydayComplete:Bool {everyday && !running && elapsed>=Double(Everyday.duration) && message=="Trial complete"}
    var canStart:Bool {!running && helper==nil}
    private func saveEveryday() {
        let prefix=modifierTrial ? "modifier":crossTrial ? "cross-hold":activationTrial ? "activation":probeTrial ? "probe":holdTrial ? "hold":fastTrial ? "speed-fast":speedTrial ? "speed-v2":pointerStress ? "direction-stress":stressMode ? "stress":"everyday"
        var result:[String:Any]=stressMode ? [
            "steps":stress.index,"planned":stress.plan.count,"observedNegatives":stress.negatives,
            "controlMatches":stress.controls,"negativeDetections":stress.detections,
            "allNegativeDetections":stress.negativeHits,"attempts":stress.records,
            "retries":stress.retries,"misplaced":stress.misplaced,"skippedOrUnconfirmed":stress.skips,
            "staleFrames":stress.stale,"contactGaps":stress.gaps,"frames":stress.frames
        ]:normal.counts
        if activationTrial {result=activation.summary}
        if crossTrial {result=cross.summary;result["focusLosses"]=focusFailures}
        if pointerStress {
            result["verticalOnset"]=VerticalIntent.onset
            result["verticalRatio"]=VerticalIntent.ratio
            result["slideTravel"]=VerticalIntent.commit
            result["filterTimeouts"]=pointer.timeouts;result["unknownMoves"]=pointer.unknown
            result["unmatchedMoves"]=pointer.unmatched;result["nonzeroMoves"]=pointer.nonzeroMoves
            result["filteredAbsX"]=pointer.suppressedX;result["filteredAbsY"]=pointer.suppressedY
        }
        if speedTrial {result["earlyNonzeroMoves"]=pointer.earlyMoves}
        result["mode"]=prefix;result["protocolVersion"]=modifierTrial ? 15:crossTrial ? 14:activationTrial ? 13:probeTrial ? 12:holdTrial ? 11:speedTrial ? 10:pointerStress ? 8:stressMode ? 6:5;result["runID"]=runID
        result["time"]=ISO8601DateFormatter().string(from:Date())
        result["status"]=message;result["running"]=running;result["complete"]=crossTrial ? (!running && cross.done && message=="Cross-app test complete"):activationTrial ? (!running && activation.done && message=="Activation test complete"):stressMode ? (!running && stress.done && message=="Stress test complete"):everydayComplete
        result["seconds"]=elapsed;result["duration"]=Everyday.duration
        result["volumeWrites"]=writes;result["filteredMoves"]=pointer.filtered
        result["audioRequested"]=wantAudio;result["pointerMode"]=pointer.status
        result["helperReady"]=ready;result["widthPercent"]=12
        if activationTrial || crossTrial {
            result["nonzeroMoves"]=pointer.nonzeroMoves
            result["filterEnabled"]=pointer.available
        } else if probeTrial {
            result["entryWidthsPercent"]=ProbeGrid.widths
            result["travelThousandths"]=ProbeGrid.travels
            result["holdOptionsMS"]=Stress.holds
            result["baseline"]=ProbeGrid.baseline
            result["nonzeroMoves"]=pointer.nonzeroMoves
            result["filterEnabled"]=pointer.available
        } else if holdTrial {result["holdOptionsMS"]=Stress.holds}
        else {result["holdMilliseconds"]=150}
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let data=try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys])
            try data.write(to:directory.appendingPathComponent(prefix+"-latest.json"),options:.atomic)
            if !running {try data.write(to:directory.appendingPathComponent(prefix+"-"+runID+".json"),options:.atomic)}
        } catch {
            saveFailure=true
            if running {stop("Could not save results")} else {message="Could not save results"}
        }
    }
    var guide=Guide(time:0)
    @Published var waitingForAccess=false
    @Published var focusVerified=false
    @Published var field=FieldTrial()
    @Published var targetName="Finder"
    private var stepWrites=0, stepVerified=0
    private var mouseStart:CGPoint?, mouseStartCount=0
    private var mouseReadyAt=0.0, mouseHoldAt=0.0
    private var pendingRecovery:String?
    private var sourceStarted=0.0
    private var completingPair=false
    private var activeFilter=false
    var sleepingTest:Bool {field.phase == .sleep || field.phase == .wake}
    var mouseArmed:Bool {mouseStart != nil}
    @Published var audioStatus="Off"
    @Published var verifiedWrites=0
    private(set) var previousSummary=""
    private var permissionRequested=false
    private var accessTimer:Timer?
    private(set) var pointer=PointerGate()
    private var target:NSRunningApplication?
    private var focusStarted=0.0, nextTransfer=0.0, focusFailures=0
    private var pendingReadback:Double?
    private var baselineRestored:Bool?
    private var stepStart:CGPoint?
    private var stepDrift=0.0, stepFilterStart=0
    private var beforeCue=0.0, afterCue=0.0, liftDrift=0.0
    private var cueOrigin:CGPoint?, liftOrigin:CGPoint?
    private(set) var crossProgress=0.0
    private var measuredSteps=[[String:Any]]()
    private var runID=""
    private var noFrameReset=false
    private(set) var saveFailure=false
    @Published var message="Ready to test"
    @Published var remaining=0
    @Published var width=12.0
    private(set) var farthest=0, farthestStart=0, cornerStarts=0, inStrip=0, outsideStarts=0
    private var rightBackground=0, restingEdge=0
    var marker:CGPoint?
    @Published var wantAudio=false
    @Published var hold=true
    @Published var floating=true
    private var backgroundStarts=0,backgroundNear=0,backgroundUp=0,backgroundDown=0
    private var audio:AudioTrial?
    private var writes=0, stale=0, previousStarts=0, nearMiss=0
    private var wasDown=false
    private var needsRefresh=false
    var gesture=Edge()
    var point: CGPoint?
    var frames=0
    var singles=0
    var multi=0
    var background=0
    var backgroundSlides=0
    var drift=0.0
    var during=0.0
    var publicEvents=0
    var localEvents=0
    private var first: CGPoint?, confirmed: CGPoint?
    private var helper: Process?, command: Pipe?, output: Pipe?
    private var tick: Timer?
    private var end=0.0, last=0.0, saved=0.0
    private var watchers=[Any]()
    private var accumulated=Data()
    private var generation=0
    private var ready=false
    private var originApp: pid_t?
    private var expected=1
    private var foreground: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    private var now: Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW))/1e9 }
    private var directory: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("FLOW Trackpad Lab",isDirectory:true)
    }

    func save() {
        if everyday {saveEveryday();return}
        var summary: [String:Any] = [
            "time":ISO8601DateFormatter().string(from:Date()),"status":message,
            "running":running,"volumeWrites":writes,"audioRequested":wantAudio,
            "stale":stale,"nearMisses":nearMiss,"freshTouches":previousStarts, "helperReady":ready,"widthPercent":width,
            "rightmostPercent":farthest,"rightmostStartPercent":farthestStart,
            "stripFrames":inStrip,"backgroundStripFrames":rightBackground,
            "nonTouchStripFrames":restingEdge,"cornerStarts":cornerStarts,
            "outsideStarts":outsideStarts,"hold":hold,"backgroundStarts":backgroundStarts,"backgroundNear":backgroundNear,
            "backgroundUp":backgroundUp,"backgroundDown":backgroundDown,
            "multiStops":gesture.multiStops,"zoneStops":gesture.zoneStops,
            "shortStops":gesture.shortStops,"rushed":gesture.rushed,
            "frames":frames,"singleFrames":singles,"multipleFrames":multi,
            "backgroundSingleFrames":background,"edgeStarts":gesture.starts,
            "up":gesture.up,"down":gesture.down,"cancelled":gesture.cancelled,
            "backgroundSlides":backgroundSlides,"globalAppKitGestures":publicEvents,
            "localAppKitGestures":localEvents,"maxDriftPoints":Int(drift.rounded()),
            "maxAfterRecognitionPoints":Int(during.rounded())
        ]
        if guided {
            summary["mode"]="guided"
            summary["protocolVersion"]=4
            summary["runID"]=runID
            summary["field"]=field.report
            summary["foregroundTarget"]=targetName
            summary["focusLosses"]=focusFailures
            summary["pointerMode"]=pointer.status
            summary["filteredMoves"]=pointer.filtered
            summary["unmatchedMoves"]=pointer.unmatched
            summary["unknownMoves"]=pointer.unknown
            summary["filterTimeouts"]=pointer.timeouts
            summary["measuredSteps"]=measuredSteps
            summary["verifiedVolumeWrites"]=verifiedWrites
            summary["audioStatus"]=audioStatus
            if let restored=baselineRestored {summary["baselineVerified"]=restored}
            summary["steps"]=guide.results
            summary["backgroundSteps"]=guide.backgroundSteps
            summary["correctSteps"]=guide.correct
            summary["retries"]=guide.retries
            summary["earlyRetries"]=guide.early
            summary["placementRetries"]=guide.outside
            summary["interruptions"]=guide.interrupted
        }
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            try JSONSerialization.data(withJSONObject:summary,options:[.prettyPrinted,.sortedKeys])
                .write(to:directory.appendingPathComponent("latest.json"),options:.atomic)
            if !running && guided {
                try JSONSerialization.data(withJSONObject:summary,options:[.prettyPrinted,.sortedKeys])
                    .write(to:directory.appendingPathComponent("guide-"+runID+".json"),options:.atomic)
            }
        } catch { saveFailure=true;message="Could not save results" }
    }

    func cancelAccess() {
        accessTimer?.invalidate();accessTimer=nil;waitingForAccess=false;pendingRecovery=nil
        pointer.close();message="Test not started"
    }
    func start(allowMeasurementOnly:Bool=false) {
        guard !running && helper == nil else { return }
        accessTimer?.invalidate();accessTimer=nil;waitingForAccess=false
        pointer.close();pointer=PointerGate()
        if everyday {
            guided=false;wantAudio=false;floating=false
            cross=CrossTrial(key:modifierTrial ? slideKey:nil);activation=ActivationTrial()
            normal=Everyday();stress=Stress(directionAware:pointerStress,speeds:speedTrial,fastOnly:fastTrial,comparison:holdTrial,probe:probeTrial);observationStart=nil;elapsed=0
        }
        let stressWindow=NSApp.windows.first(where:{$0.delegate is Delegate})?.windowNumber
        if pointerStress && stressWindow==nil {message="Lab window unavailable";return}
        if (pointerStress || (guided && !allowMeasurementOnly)) &&
            !pointer.open(labWindow:pointerStress ? stressWindow:nil) {
            waitingForAccess=true
            message=pointer.status
            if pointer.status == "Access needed" && !AXIsProcessTrusted() {
                let options=[kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true]
                if !permissionRequested {
                    permissionRequested=true;_=AXIsProcessTrustedWithOptions(options as CFDictionary)
                }
                let expires=now+120
                accessTimer=Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] timer in
                    guard let self=self,self.waitingForAccess else {timer.invalidate();return}
                    if self.now>expires {timer.invalidate();return}
                    if AXIsProcessTrusted() {
                        timer.invalidate()
                        self.start()
                    }
                }
            }
            return
        }
        audio=nil;pendingReadback=nil;baselineRestored=nil;verifiedWrites=0
        completingPair=false;mouseStart=nil;activeFilter=pointer.available
        previousSummary=pendingRecovery == nil ? "" : "Main run  ·  \(guide.correct)/8 matched  ·  \(field.falseSlides) unintended slides"
        field=FieldTrial();field.recoveryOf=pendingRecovery;pendingRecovery=nil
        focusVerified=false;focusFailures=0;measuredSteps=[];stepStart=nil
        if guided {width=12;hold=true;wantAudio=true;floating=true}
        guide=Guide(time:now,live:true,recovery:field.recoveryOf != nil);runID=UUID().uuidString;saveFailure=false;noFrameReset=false
        if wantAudio {
            audio=AudioTrial()
            if audio==nil && !guided {message="Output unavailable or muted";return}
        }
        audioStatus=audio != nil ? "Ready" : (wantAudio ? "Unavailable • meter only":"Off")
        writes=0;stale=0;nearMiss=0;previousStarts=0;wasDown=false
        generation+=1
        let token=generation
        gesture=Edge(); gesture.width=width/100;gesture.requireHold=hold;gesture.directionAware=guided
        backgroundStarts=0;backgroundNear=0;backgroundUp=0;backgroundDown=0
        farthest=0;farthestStart=0;cornerStarts=0;inStrip=0;outsideStarts=0
        rightBackground=0;restingEdge=0;marker=nil
        frames=0; singles=0; multi=0; background=0; backgroundSlides=0; expected=1
        first=nil; confirmed=nil; drift=0; during=0; point=nil
        localEvents=0; publicEvents=0; ready=false; accumulated.removeAll()
        let process=Process(), input=Pipe(), pipe=Pipe()
        process.executableURL=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ContactSource")
        process.arguments=[(speedTrial || probeTrial || activationTrial || crossTrial) ? "--speed":everyday ? "--everyday":guided ? "--guided":"--stream"]
        process.standardOutput=pipe; process.standardInput=input
        process.standardError=FileHandle.nullDevice
        let reader=pipe.fileHandleForReading
        reader.readabilityHandler = { [weak self] handle in
            let data=handle.availableData
            if data.isEmpty {handle.readabilityHandler=nil}
            DispatchQueue.main.async {
                guard let self=self, self.generation==token, self.running else { return }
                if data.isEmpty { self.stop("Contact source disconnected");return }
                self.receive(data)
            }
        }
        do { try process.run() } catch {
            reader.readabilityHandler=nil;pointer.close();audio=nil;message="Could not start contact source"; save();return
        }
        helper=process; command=input; output=pipe
        remaining=everyday ? Everyday.duration:guided ? 300:120; end=now+Double(remaining); saved=0; last=now;sourceStarted=now
        running=true; message="Starting built-in trackpad"
        if everyday {
            activity=ProcessInfo.processInfo.beginActivity(options:.userInitiatedAllowingIdleSystemSleep,
                reason:"User-started ten-minute trackpad observation")
            if crossTrial {
                guard let window=NSApp.windows.first(where:{$0.delegate is Delegate}) else {stop("Lab window unavailable");return}
                window.level = .floating;window.hidesOnDeactivate=false
                window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
                selectTarget(cross.app)
                if !running {return}
            } else if stressMode {watchStress()}
            let timer=Timer(timeInterval:stressMode ? 0.04:0.25,repeats:true) { [weak self] _ in self?.update() }
            RunLoop.main.add(timer,forMode:.common);tick=timer
            save();return
        }
        if floating {NSApp.windows.first(where:{$0.delegate is Delegate})?.level = .floating}
        if let m=NSEvent.addGlobalMonitorForEvents(matching:.gesture,handler:{ [weak self] _ in self?.publicEvents+=1 }) {
            watchers.append(m)
        }
        if let m=NSEvent.addLocalMonitorForEvents(matching:.gesture,handler:{ [weak self] e in self?.localEvents+=1;return e }) {
            watchers.append(m)
        }
        if guided {
            let masks:NSEvent.EventTypeMask = [.leftMouseDown,.rightMouseDown,.otherMouseDown]
            if let m=NSEvent.addLocalMonitorForEvents(matching:masks,handler:{ [weak self] event in
                self?.excludeClick();return event
            }) {watchers.append(m)}
            if let m=NSEvent.addGlobalMonitorForEvents(matching:masks,handler:{ [weak self] _ in
                self?.excludeClick()
            }) {watchers.append(m)}
            selectTarget("Finder")
            if let window=NSApp.windows.first(where:{$0.delegate is Delegate}) {
                window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
                window.hidesOnDeactivate=false
            }
        }
        let timer=Timer(timeInterval:0.04,repeats:true) { [weak self] _ in self?.update() }
        RunLoop.main.add(timer,forMode:.common);tick=timer
        save()
    }

    private func excludeClick() {
        guard guided && running else {return}
        pointer.release();mouseStart=nil
        if field.phase != .slides {gesture.cancel();return}
        guide.interrupt("Click ignored. Wait for the next prompt.",time:now)
        gesture.cancel();needsRefresh=true
    }
    private func selectTarget(_ name:String) {
        targetName=name;focusVerified=false;pointer.focused=false;pointer.release()
        target=nil;focusStarted=now;nextTransfer=now+0.4
        let token=generation
        FocusCheck.request(name) { [weak self] app in
            guard let self=self,self.generation==token,self.running,self.targetName==name else {return}
            guard let app=app else {self.stop("\(name) unavailable");return}
            self.target=app
            if !FocusCheck.verified(app) {NSApp.activate()}
        }
    }

    private func checkCrossProgress() {
        if cross.done {stop("Cross-app test complete");return}
        if targetName != cross.app {selectTarget(cross.app)}
    }

    private func loseCrossFocus(_ t:Double) {
        if focusVerified {
            focusFailures+=1;focusStarted=t;nextTransfer=t+0.4
            focusVerified=false
        }
        cross.focusLost(t)
    }

    private func updateCross(_ t:Double) {
        guard targetName==cross.app && FocusCheck.verified(target) else {
            loseCrossFocus(t)
            if t-focusStarted>20 {stop(targetName+" could not take focus");return}
            if t>=nextTransfer,let app=target {
                nextTransfer=t+1.2
                if NSApp.isActive {FocusCheck.transfer(to:app)}
            }
            return
        }
        if !focusVerified {focusVerified=true}
        let old=cross.stage
        let priorKey=cross.state
        cross.tick(t,verified:targetName,modifier:modifierState)
        if priorKey != cross.state || old != cross.stage {needsRefresh=true}
    }

    private func checkAudio(_ time:Double) -> Bool {
        guard let audio=audio else {return true}
        if let deadline=pendingReadback {
            if time<deadline {return true}
            guard audio.verifyExpected() else {stop("Output changed • test stopped");return false}
            pendingReadback=nil;verifiedWrites+=1
            audioStatus=String(format:"%.1f points below start",audio.reduction*100)
        }
        if completingPair {
            completingPair=false
            guard audio.restore() else {stop("Output changed • test stopped");return false}
            if audio.writes>writes {writes=audio.writes;pendingReadback=time+0.06}
            else {audioStatus="Baseline verified"}
        }
        return true
    }

    private func beginControls() {
        if field.recoveryOf != nil {
            field.phase = .finished;stop("Wake check complete");return
        }
        gesture.prepareForGuide();pointer.release();point=nil;marker=nil
        field.phase = .ordinary
    }

    private func beginMouse(_ time:Double) {
        field.phase = .mouse;gesture.prepareForGuide();pointer.release()
        mouseStart=nil;mouseReadyAt=time+1
        point=nil;marker=nil
        if !pointer.available {finishMouse("filter unavailable")}
    }

    private func mouseFrame(_ f:Sample, cursor:CGPoint, blocked:Bool) {
        guard f.time>=mouseReadyAt else {
            if f.down || f.count>1 {mouseReadyAt=f.time+0.6}
            return
        }
        gesture.receive(f,blocked:blocked)
        guard !blocked,f.down,gesture.held,gesture.state == .candidate else {
            mouseStart=nil;pointer.release();return
        }
        if mouseStart==nil {mouseStart=cursor;mouseStartCount=pointer.unmatched;mouseHoldAt=f.time}
        if f.time-mouseHoldAt>=3.9 {mouseStart=nil;gesture.cancel();pointer.release();return}
        pointer.renew(f.time)
        if let start=mouseStart {
            let moves=pointer.unmatched-mouseStartCount
            let distance=hypot(cursor.x-start.x,cursor.y-start.y)
            if moves>=3 && distance>=8 {
                field.otherMoves=moves;field.otherDrift=distance
                finishMouse("non-trackpad movement observed")
            }
        }
    }
    func finishMouse(_ outcome:String="skipped") {
        guard running && field.phase == .mouse else {return}
        mouseStart=nil;pointer.release();field.mouseOutcome=outcome
        field.phase = .sleep
        stop("Ready for sleep check")
        if baselineRestored == false || saveFailure {field.phase = .finished;save()}
    }
    func recordSystemEvent(sleep:Bool) {
        guard !running && field.phase == .sleep else {return}
        if sleep {field.systemSleep()} else {field.systemWake()}
        save()
    }
    func skipSleep() {
        guard sleepingTest else {return}
        field.phase = .finished;message="Saved without wake check";save()
    }
    func resumeAfterWake() {
        guard field.phase == .wake,field.slept,field.woke,!running,helper==nil else {return}
        pendingRecovery=runID;start()
    }

    private func update() {
        let t=now
        if everyday {
            if !ready && t-sourceStarted>4 {stop("No response from contact source");return}
            guard let start=observationStart else {return}
            elapsed=min(Double(Everyday.duration),max(0,t-start))
            if t>=end {stop(stressMode ? "Time limit reached":"Trial complete");return}
            if crossTrial && t>=start {
                updateCross(t)
                if !running {return}
            } else if activationTrial && t>=start {
                let old=activation.stage
                activation.tick(t,active:stressFocused,inside:safePointer)
                if old != activation.stage {needsRefresh=true}
            } else if stressMode && t>=start {
                let old=stress.stage
                if pointerStress && !pointer.available {stop("Pointer filter stopped");return}
                let focused=stressFocused
                if !focused || NSEvent.pressedMouseButtons != 0 {pointer.release()}
                stress.tick(t,active:focused,inside:safePointer)
                if stress.stage != old {needsRefresh=true}
            }
            let secs=min(Everyday.duration,Int(ceil(end-t)))
            if remaining != secs || needsRefresh {
                remaining=secs;needsRefresh=false
            }
            if t-saved >= (stressMode ? 1:5) {save();saved=t}
            return
        }
        if guided && ready {
            if activeFilter && !pointer.available {stop("Pointer filter stopped");return}
            let valid=FocusCheck.verified(target)
            field.tick(t,valid:valid && focusVerified)
            pointer.focused=valid
            if !valid {
                pointer.release();mouseStart=nil
                if focusVerified {
                    focusFailures+=1;focusStarted=t;nextTransfer=t+0.25
                    gesture.cancel();guide.interrupt("Focus changed. Lift to retry.",time:t)
                    focusVerified=false
                }
                if t-focusStarted>15 {stop("\(targetName) could not take focus");return}
                if t>=nextTransfer {
                    nextTransfer=t+1.3
                    if NSApp.isActive {FocusCheck.transfer(to:target)}
                    else if focusFailures==0 && target != nil && t-focusStarted<5 {NSApp.activate()}
                }
            } else if !focusVerified {
                focusVerified=true
            }
            guard checkAudio(t) else {return}
            if valid && guide.done && field.phase == .slides && pendingReadback == nil {
                beginControls();if !running {return}
            }
            if valid && field.phase == .ordinary && field.enoughInput {beginMouse(t);if !running {return}}
            let old=guide.stage
            if NSEvent.pressedMouseButtons != 0 {excludeClick()}
            if valid && pendingReadback == nil && !completingPair {guide.tick(t)}
            if guide.stage != old {gesture.prepareForGuide();marker=nil;needsRefresh=true}
        }
        if needsRefresh {objectWillChange.send();needsRefresh=false}
        if t>=end { stop(guided ? "Time limit reached":"Trial complete");return }
        if !ready && t-sourceStarted>4 {stop("No response from contact source");return}
        if t-last>0.100 {
            if guided && field.phase == .slides && !noFrameReset && (guide.stage == .move || guide.stage == .hold || guide.stage == .lift) {
                guide.interrupt("Contact signal lost. Try again.",time:t)
                noFrameReset=true;needsRefresh=true
            }
            pointer.release();mouseStart=nil
            if gesture.armed {gesture.cancel();audio?.release();needsRefresh=true}
            if point != nil {point=nil;needsRefresh=true}
        }
        let secs=Int(ceil(end-t))
        if remaining != secs { remaining=secs }
        if t-saved>=1 {save();saved=t}
    }

    private func receive(_ data:Data) {
        accumulated.append(data)
        while let i=accumulated.firstIndex(of:10) {
            let line=String(decoding:accumulated[..<i],as:UTF8.self)
            accumulated.removeSubrange(...i)
            if line=="READY" && !ready {
                ready=true;message="Built-in trackpad live"
                if everyday {
                    observationStart=now+2
                    end=observationStart!+Double(Everyday.duration)
                }
                save();continue
            }
            // Some OS builds emit a diagnostic line when recognizing a sensor.
            if !line.hasPrefix("F ") && !ready {continue}
            guard ready,let f=Sample(line), f.seq==expected else {stop("Invalid frame stream");return}
            expected+=1
            let t=now
            if everyday,let start=observationStart {
                if t>=end {elapsed=Double(Everyday.duration);stop(stressMode ? "Time limit reached":"Trial complete");return}
                guard f.time>=start else {continue}
                if crossTrial {
                    needsRefresh=true
                    let verified=focusVerified && targetName==cross.app && FocusCheck.verified(target)
                    if !verified {loseCrossFocus(t)}
                    cross.consume(f,verified:verified ? targetName:nil,button:NSEvent.pressedMouseButtons != 0,fresh:abs(t-f.time)<0.075,modifier:modifierState)
                    checkCrossProgress()
                    if !running {return}
                    continue
                }
                if activationTrial {
                    needsRefresh=true
                    guard abs(t-f.time)<0.075 else {activation.interrupt(t,"Delayed sample. Lift and repeat.",old:true);continue}
                    activation.consume(f,active:stressFocused,inside:safePointer,button:NSEvent.pressedMouseButtons != 0)
                    if activation.done {stop("Activation test complete");return}
                    continue
                }
                if stressMode {
                    needsRefresh=true
                    guard abs(t-f.time)<0.075 else {pointer.release();stress.interrupt("Delayed contact. Lift and repeat.",time:t,old:true);continue}
                    let focused=stressFocused, button=NSEvent.pressedMouseButtons != 0
                    pointer.focused=focused
                    stress.consume(f,active:focused,inside:safePointer,button:button,snapshot:motionSnapshot)
                    if pointerStress && focused && f.down && !button && (stress.canStabilize || stress.mayGuardOnset) {
                        pointer.renew(f.time,leadingOnly:!stress.canStabilize)
                    } else {pointer.release()}
                    if stress.done {stop("Stress test complete");return}
                    continue
                }
                guard abs(t-f.time)<0.1 else {normal.interrupt(staleFrame:true);continue}
                normal.observe(f,elapsed:f.time-start,foreground:foreground,background:!NSApp.isActive,
                               button:NSEvent.pressedMouseButtons != 0)
                needsRefresh=true
                continue
            }
            if t>=end {stop(guided ? "Time limit reached":"Trial complete");return}
            frames+=1;needsRefresh=true
            guard abs(t-f.time)<0.1 else {
                pointer.release();mouseStart=nil;stale+=1;gesture.cancel();audio?.release();point=nil
                if guided {guide.interrupt("Old sample ignored. Try again.",time:t)}
                continue
            }
            let verified=guided ? FocusCheck.verified(target) : !NSApp.isActive
            if guided && (!verified || !focusVerified) {
                pointer.release();mouseStart=nil;gesture.cancel()
                guide.consume(f,edge:gesture,hit:nil,blocked:false,background:false)
                last=f.time;point=nil
                continue
            }
            if f.count==1 && f.x >= 1-gesture.width {
                if f.down {
                    inStrip+=1
                    if !NSApp.isActive {rightBackground+=1}
                } else {restingEdge+=1}
            }
            let horizontal=Int(min(100,max(0,f.x*100)))
            if f.down {
                farthest=max(farthest,horizontal)
            }
            if f.down && !wasDown {
                marker=CGPoint(x:min(1,max(0,f.x)),y:min(1,max(0,f.y)))
                farthestStart=max(farthestStart,horizontal)
                if f.x<1-gesture.width {outsideStarts+=1}
                else if !(0.1...0.9).contains(f.y) {cornerStarts+=1}
                previousStarts+=1
                if f.x >= 0.85 && f.x < 1-gesture.width {
                    nearMiss+=1;if !NSApp.isActive {backgroundNear+=1}
                }
            }
            wasDown=f.down
            last=f.time;noFrameReset=false
            if f.down {
                singles+=1; if !NSApp.isActive {background+=1}
                point=CGPoint(x:max(0,min(1,f.x)),y:max(0,min(1,f.y)))
            } else {point=nil}
            if f.count>1 {multi+=1}
            let old=gesture.slides, beforeUp=gesture.up, beforeStarts=gesture.starts
            let candidate=gesture.armed
            let activeApp=foreground
            let cursor=NSEvent.mouseLocation
            if !candidate {first=cursor;confirmed=nil;originApp=activeApp}
            let blocked=NSEvent.pressedMouseButtons != 0 || activeApp != originApp
            if guided && field.phase == .ordinary {
                let held=gesture.held && gesture.armed
                gesture.receive(f,blocked:blocked)
                field.observe(f,recognized:gesture.slides>old,newlyHeld:!held && gesture.held && gesture.armed)
                continue
            }
            if guided && field.phase == .mouse {
                mouseFrame(f,cursor:cursor,blocked:blocked)
                if !running {return}
                continue
            }
            if !guided || !guide.quiet {gesture.receive(f,blocked:blocked)}
            if guided {
                let hit:Guide.Task? = gesture.slides>old ? (gesture.up>beforeUp ? .up:.down) : nil
                let prior=guide.stage, step=guide.task, completed=guide.results.count
                let isEdge=guide.positive
                guide.consume(f,edge:gesture,hit:hit,blocked:blocked,background:verified)
                if prior == .place && guide.stage == .hold {
                    stepStart=cursor;stepDrift=0;stepFilterStart=pointer.filtered
                    beforeCue=0;afterCue=0;liftDrift=0;cueOrigin=nil;liftOrigin=nil
                    crossProgress=0;stepWrites=writes;stepVerified=verifiedWrites
                }
                if let a=stepStart {
                    stepDrift=max(stepDrift,hypot(a.x-cursor.x,a.y-cursor.y))
                }
                if let a=stepStart, prior == .hold {
                    beforeCue=max(beforeCue,hypot(a.x-cursor.x,a.y-cursor.y))
                    if guide.stage == .move {cueOrigin=cursor}
                }
                if let a=cueOrigin {afterCue=max(afterCue,hypot(a.x-cursor.x,a.y-cursor.y))}
                if guide.stage == .lift && prior == .move {liftOrigin=cursor}
                if let a=liftOrigin {liftDrift=max(liftDrift,hypot(a.x-cursor.x,a.y-cursor.y))}
                if step == .cross && f.down {crossProgress=min(1,max(0,(f.x-0.5)/(0.5-gesture.width)))}
                if isEdge && f.down && !blocked && gesture.canStabilize &&
                    (guide.stage == .move || guide.stage == .lift) {
                    pointer.renew(f.time)
                } else {pointer.release()}
                if isEdge, f.down, !blocked, gesture.state == .sliding,
                   guide.stage == .move || guide.stage == .lift,
                   prior == .move, let test=audio, pendingReadback == nil {
                    guard test.follow(down:step == .down,fraction:guide.travelFraction,time:f.time) else {
                        stop("Output changed • test stopped");return
                    }
                    if test.writes>writes {writes=test.writes;pendingReadback=t+0.035}
                }
                if guide.results.count>completed {
                    let matched=guide.results.last?.hasSuffix("pass")==true
                    measuredSteps.append(["task":step.rawValue,"matched":matched,
                        "app":targetName,"background":verified,"driftPoints":stepDrift,
                        "beforeCue":beforeCue,"sinceCue":afterCue,"sinceLiftPrompt":liftDrift,
                        "filteredMoves":pointer.filtered-stepFilterStart,"volumeWrites":writes-stepWrites,
                        "readBackBeforeLift":verifiedWrites-stepVerified])
                    if isEdge {drift=max(drift,stepDrift)}
                    if step == .up {completingPair=true}
                    let next=FieldTrial.app(guide.results.count)
                    if !guide.done && targetName != next {selectTarget(next)}
                }
                if guide.quiet {stepStart=nil}
            }
            if gesture.starts>beforeStarts && !NSApp.isActive {backgroundStarts+=1}
            if !guided,let test=audio {
                guard test.sample(f,state:gesture.state) else {stop("Audio changed, test ended");return}
                writes=test.writes
            }
            if gesture.slides>old {
                confirmed=cursor
                if !NSApp.isActive {
                    backgroundSlides+=1
                    if gesture.up>beforeUp {backgroundUp+=1} else {backgroundDown+=1}
                }
            }
            if gesture.state == .sliding, let a=first, let b=confirmed {
                drift=max(drift,hypot(a.x-cursor.x,a.y-cursor.y))
                during=max(during,hypot(b.x-cursor.x,b.y-cursor.y))
            }
        }
        if accumulated.count>512 {stop("Invalid contact message")}
    }

    func stop(_ reason:String="Paused") {
        guard running else {return}
        pointer.release()
        if crossTrial {cross.interrupt(now,"Stopped")}
        else if activationTrial {activation.interrupt(now,"Stopped")}
        else if stressMode && !stress.done {stress.interrupt("Stopped",time:now)}
        if let activity=activity {ProcessInfo.processInfo.endActivity(activity);self.activity=nil}
        if everyday,let start=observationStart {
            elapsed=min(Double(Everyday.duration),max(0,now-start))
            remaining=max(0,Everyday.duration-Int(elapsed))
        }
        generation+=1;running=false;message=guided && reason=="Trial complete" && !guide.done ? "Time limit reached" : reason
        pointer.close();target=nil;focusVerified=false
        if let test=audio {
            if pendingReadback != nil && test.verifyExpected() {verifiedWrites+=1;pendingReadback=nil}
            let neededRestore=test.writes>0 && !test.atBaseline
            let attempted=test.restore()
            if neededRestore && attempted {Thread.sleep(forTimeInterval:0.15)}
            baselineRestored=attempted && test.atBaseline
            if baselineRestored==false {
                audioStatus="Check output";message="Check output level • restore unverified"
            } else {audioStatus=test.writes>0 ? "Baseline verified":"Unchanged"}
            audio=nil
        }
        if let window=NSApp.windows.first(where:{$0.delegate is Delegate}) {
            window.level = .normal;window.collectionBehavior = []
            if guided || (crossTrial && cross.done) {window.makeKeyAndOrderFront(nil); NSApp.activate()}
        }
        tick?.invalidate();tick=nil
        for m in watchers {NSEvent.removeMonitor(m)}
        watchers.removeAll()
        output?.fileHandleForReading.readabilityHandler=nil
        try? command?.fileHandleForWriting.close()
        let child=helper
        DispatchQueue.global().asyncAfter(deadline:.now()+0.4) {
            if let p=child,p.isRunning {p.terminate()}
        }
        command=nil;output=nil
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { [weak self] in
            guard let self=self, self.helper === child else {return}
            self.helper=nil;self.objectWillChange.send()
        }
        point=nil;marker=nil;first=nil;confirmed=nil;accumulated=Data()
        if gesture.armed {gesture.cancel()}
        save()
    }
}

struct Pad:View {
    @ObservedObject var lab:Session
    var body:some View {
        GeometryReader { box in
            let w=box.size.width, h=box.size.height, band=w*lab.width/100
            ZStack(alignment:.topLeading) {
                RoundedRectangle(cornerRadius:18).fill(Color(nsColor:.controlBackgroundColor))
                RoundedRectangle(cornerRadius:18).stroke(.secondary.opacity(0.4))
                Path { p in
                    p.move(to:CGPoint(x:w/2,y:15));p.addLine(to:CGPoint(x:w/2,y:h-15))
                    p.move(to:CGPoint(x:15,y:h/2));p.addLine(to:CGPoint(x:w-15,y:h/2))
                }.stroke(.secondary.opacity(0.22),style:StrokeStyle(lineWidth:1,dash:[4,5]))
                RoundedRectangle(cornerRadius:5).fill(lab.gesture.armed ? (lab.gesture.held ? Color.green : Color.orange) : Color.blue.opacity(0.75))
                    .frame(width:band,height:h*0.8).offset(x:w-band,y:h*0.1)
                if lab.guided && lab.field.phase == .slides && !lab.guide.done && (!lab.running || lab.guide.stage == .place) {
                    let targetX=lab.guide.positive ? w-band/2 : w/2
                    Circle().fill(.white).overlay(Circle().stroke(Color.blue,lineWidth:3))
                        .frame(width:18,height:18).position(x:targetX,y:h/2)
                    Circle().stroke(Color.primary.opacity(0.55),lineWidth:1)
                        .frame(width:26,height:26).position(x:targetX,y:h/2)
                }
                if let p=lab.marker,lab.running {
                    Circle().stroke(Color.orange,lineWidth:2).frame(width:23,height:23)
                        .position(x:p.x*w,y:(1-p.y)*h)
                }
                if let p=lab.point {
                    Circle().fill(Color.blue).overlay(Circle().stroke(.white,lineWidth:2))
                        .frame(width:17,height:17).position(x:p.x*w,y:(1-p.y)*h)
                }
            }
        }.accessibilityLabel("Trackpad, right edge highlighted")
    }
}

struct ManualView:View {
    @ObservedObject var lab:Session
    func row(_ name:String,_ value:String) -> some View {
        HStack {Text(name).foregroundStyle(.secondary);Spacer();Text(value).monospacedDigit().fontWeight(.medium)}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text("Trackpad Lab").font(.title.bold())
                    Label(lab.message,systemImage:lab.running ? "waveform" : "pause.circle")
                        .foregroundStyle(lab.running ? .green : .secondary)
                }
                Spacer()
                if lab.running {Text("\(lab.remaining)s").monospacedDigit().foregroundStyle(.secondary)}
                Button(lab.running ? "Stop" : "Start 2-minute trial") {
                    if lab.running {lab.stop()} else {lab.start()}
                }.controlSize(.large).buttonStyle(.borderedProminent)
            }
            Divider()
            HStack(alignment:.top,spacing:26) {
                VStack(alignment:.leading,spacing:10) {
                    Pad(lab:lab).frame(width:380,height:234)
                    HStack {
                        Text(lab.running ? lab.gesture.state.rawValue : "Physical right edge").fontWeight(.medium)
                        Spacer()
                        Text("\(Int(lab.width))%").foregroundStyle(.secondary)
                    }
                    Slider(value:$lab.width,in:3...15,step:1) {Text("Edge width")}.disabled(lab.running)
                }
                VStack(alignment:.leading,spacing:11) {
                    row("Test meter","\(Int((lab.gesture.meter*100).rounded()))%")
                    ProgressView(value:lab.gesture.meter)
                    Divider()
                    row("Contact frames","\(lab.singles)")
                    row("Edge starts","\(lab.gesture.starts)")
                    row("Up / down","\(lab.gesture.up) / \(lab.gesture.down)")
                    row("Background slides","\(lab.backgroundSlides)")
                    row("Cancelled","\(lab.gesture.cancelled)")
                    row("Multiple fingers","\(lab.multi) frames")
                    Divider()
                    row("Max pointer drift","\(Int(lab.drift.rounded())) pt")
                    row("After recognition","\(Int(lab.during.rounded())) pt")
                }.frame(width:227)
            }
            Divider()
            HStack {
                Text("Start ring").foregroundStyle(.orange)
                Text("Live dot").foregroundStyle(.blue)
                Spacer()
                Text("Farthest start  \(lab.farthestStart)%     Reach  \(lab.farthest)%     Target  ≥\(100-Int(lab.width))%").monospacedDigit()
            }.font(.callout)
            HStack {
                Text(lab.gesture.feedback).fontWeight(.medium)
                Spacer()
                Text("Background frames  \(lab.background)").monospacedDigit().foregroundStyle(.secondary)
            }
            Text(lab.hold ? "Lift first. Land one finger about 1 cm inside the right edge, halfway up. Check the orange ring is in the blue strip. Wait for green, slide vertically, then lift." : "Start midway along the physical right edge. Slide one finger up or down, then lift.").fixedSize(horizontal:false,vertical:true)
            HStack(spacing:24) {
                Toggle("Hold for 150 ms",isOn:$lab.hold)
                Toggle("Keep on top during trial",isOn:$lab.floating)
            }.disabled(lab.running)
            Toggle("Test output volume (up to 5 points below starting level, restore on stop)",isOn:$lab.wantAudio)
                .disabled(lab.running)
            Text("The pointer moves normally. Touches across the pad are processed in memory. Only counters, calibration percentages and drift are saved locally.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(24).frame(width:681)
    }
}

@main final class Delegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let lab=Session()
    var window:NSWindow!
    static func main() {
        let app=NSApplication.shared, delegate=Delegate()
        app.setActivationPolicy(.regular)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
    func applicationDidFinishLaunching(_ note:Notification) {
        let hosting=NSHostingController(rootView:LabView(lab:lab))
        window=NSWindow(contentViewController:hosting)
        window.styleMask=[.titled,.closable,.miniaturizable]
        window.title="FLOW  /  Trackpad Lab"
        window.delegate=self
        window.center(); window.makeKeyAndOrderFront(nil); NSApp.activate()
        let menu=NSMenu(), appMenu=NSMenu(), entry=NSMenuItem()
        entry.submenu=appMenu;menu.addItem(entry)
        appMenu.addItem(withTitle:"Stop Trial",action:#selector(pause),keyEquivalent:".").target=self
        appMenu.addItem(withTitle:"Quit Trackpad Lab",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=menu
        let center=NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(systemSleep),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(systemWake),name:NSWorkspace.didWakeNotification,object:nil)
        for event in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(pause),name:event,object:nil)
        }
        if CommandLine.arguments.contains("--trial") {lab.stressMode=false;lab.everyday=false;lab.guided=false;lab.start()}
    }
    @objc func systemSleep(){pause();lab.recordSystemEvent(sleep:true)}
    @objc func systemWake(){lab.recordSystemEvent(sleep:false)}
    @objc func pause(){if lab.waitingForAccess {lab.cancelAccess()};lab.stop()}
    func windowWillClose(_ notification:Notification) { lab.stop();NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification:Notification) {lab.stop()}
}
