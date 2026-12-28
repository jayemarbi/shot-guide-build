import AVFoundation
import CoreLocation
import SwiftUI
import UIKit








struct ShotCameraView: View {
    let tripID: UUID
    let shot: ShotType

    let day: Int

    let fixedVariant: Int?

    let initialRole: String?


    let line: String?

    let mountOverride: Mount?

    let stop: Int?

    let section: String?
    let extra: Bool
    let idea: UUID?
    let beat: UUID?

    let creative: String?

    let shotLine: String?
    let fpsOverride: Int?

    let film: FilmOverride?

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraController()
    @StateObject private var level = LevelMeter()
    @StateObject private var song = SongPlayer()
    @EnvironmentObject var songs: SongLibrary
    @EnvironmentObject var looks: LookLibrary

    @State private var showingLooks = false
    @AppStorage("showGrid") private var showGrid = true

    @State private var inShot: Bool
    @State private var variant = 0

    @State private var roleID: String? = nil
    @State private var take = 1


    @State private var showBriefing: Bool

    @State private var closeAfterReview = false

    @State private var editingScript = false
    @State private var timing = ShotTiming(countdown: 5, stopsByItself: true, length: 10)
    @State private var showTiming = false
    @State private var pinching = false
    @State private var countdownRemaining: Int? = nil

    @State private var guideInPlace = false
    @State private var countdownTask: Task<Void, Never>? = nil
    @State private var cameraAllowed = false
    @State private var permissionDenied = false
    @State private var focusPoint: CGPoint? = nil
    @State private var reviewClip: Clip? = nil
    @State private var confirmingQuickDelete = false

    @State private var quickKept: UUID? = nil
    @State private var zoomStarted = false
    @State private var message: String? = nil
    @State private var started = false
    @State private var marks: [Double] = []
    @State private var markNote: String? = nil

    @State private var spaceWarned = false
    @State private var lastSpaceCheck: Double = 0
    @State private var lowLight = false

    @State private var lockedGlow: SunCalc.Glow? = nil
    @State private var micName = ""

    @StateObject private var director = TakeDirector()

    @State private var oneTakeSetup = OneTakeSetup.load()

    @State private var sizeVersion = 0
    @State private var takeMotion: TakeMotion? = nil

    @State private var takeSettings: TakeSettings? = nil
    @State private var startZoom: Double = 1
    @State private var reviewNote: String? = nil


    @State private var danceStart: DanceStart = .fromTop
    @State private var pickedPoint: Double = 0
    @State private var showSongPicker = false
    @State private var showPointPicker = false
    @State private var songStartAtRecording: Double? = nil
    @State private var routeName = ""


    private let lightClock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private let watchClock = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    init(tripID: UUID, shot: ShotType, day: Int, fixedVariant: Int? = nil, role: String? = nil, line: String? = nil,
         mount: Mount? = nil, stop: Int? = nil, idea: UUID? = nil, beat: UUID? = nil, creative: String? = nil,
         section: String? = nil, extra: Bool = false, shotLine: String? = nil, fps: Int? = nil,
         film: FilmOverride? = nil) {
        self.film = film
        self.shotLine = shotLine
        self.fpsOverride = fps
        self.section = section
        self.extra = extra
        self.tripID = tripID
        self.shot = shot
        self.day = day
        self.fixedVariant = fixedVariant
        self.initialRole = role
        self.line = line
        self.mountOverride = mount
        self.stop = stop
        self.idea = idea
        self.beat = beat
        self.creative = creative
        let tapped = role.flatMap { shot.role(withID: $0) }
        if let film, !film.native {
            _inShot = State(initialValue: film.youInIt)
        } else {
            _inShot = State(initialValue: tapped?.inShot ?? (shot.defaultGroup == .inShot))
        }
        _showBriefing = State(initialValue: shot == .oneTake)
    }


    private var tripType: TripType {
        store.trip(id: tripID)?.day(day).type ?? .general
    }


    private func variantFor(take: Int) -> Int {
        if shot == .matchCut && fixedVariant == nil {

            return MatchCutStore.lastMove.rawValue
        }
        return fixedVariant ?? shot.defaultVariant(forTake: take)
    }


    private var currentMove: MatchMove {
        MatchMove(rawValue: variant) ?? .runAcross
    }

    private var plan: ShotPlan {
        var plan = shot.plan(take: take, inShot: inShot, variant: variant, role: roleID)

        if let fpsOverride, plan.timelapseInterval == nil {
            plan.fps = fpsOverride
        }

        film?.apply(to: &plan)

        if lowLight && plan.fps == 60 {
            plan.fps = 30
        }
        if shot == .oneTake {

            plan.steps = oneTakeSetup.steps()
            plan.manualLength = oneTakeSetup.total
        }
        let type = tripType
        plan.exposureBias = plan.exposure == .silhouette ? -1.7 : type.exposureBias
        if let mountOverride {
            plan.mount = mountOverride
        }

        if film == nil, let tip = line ?? type.tip(for: shot) {
            plan.before = plan.before.isEmpty ? tip + "." : tip + ". " + plan.before
        }
        return plan
    }


    static let extraSeconds: Double = 2

    private var hasExtra: Bool {
        timing.stopsByItself && plan.timelapseInterval == nil
    }


    private var stopTime: Double {
        timing.length + (hasExtra ? Self.extraSeconds : 0)
    }

    private var isTalkingShot: Bool {
        ClipPrep.talkingShots.contains(shot.rawValue)
    }

    private var isBusy: Bool {
        camera.phase == .recording || camera.phase == .finishing || countdownRemaining != nil || director.isFinding
            || director.isGuiding
    }

    private var takeLabel: String {
        if shot == .dance || shot == .oneTake {
            return "take \(take)"
        }
        if shot == .matchCut {
            return "\(currentMove.title) · take \(take)"
        }
        if shot.isTransition, let half = plan.variantName {
            return "\(half) half"
        }
        if fixedVariant != nil, let name = plan.variantName {
            return "\(name) · take \(take)"
        }
        if let role = currentRole {
            return "\(role.title) · take \(take)"
        }
        return "take \(take)"
    }


    private var currentRole: CoverageRole? {
        fixedVariant == nil ? plan.role : nil
    }


    private var shotCoverage: SlotCoverage? {
        guard !shot.roles.isEmpty, fixedVariant == nil, let trip = store.trip(id: tripID) else { return nil }
        return trip.coverage(for: ShotSlot(shot: shot, half: nil), day: day)
    }


    private var showsTeleprompter: Bool {
        shot == .talk && plan.variantName == "At home"
    }


    private var filming: Filming {
        plan.filming ?? shot.filming
    }


    private func selectRole(_ id: String) {
        guard let role = shot.role(withID: id) else { return }
        if shot.rolesAreVariants {
            if let index = shot.roles.firstIndex(where: { $0.id == id }) {
                variant = index
            }
        } else {
            roleID = id
        }
        if let fixed = role.inShot {
            inShot = fixed
        }
    }


    private func chooseStartingRole() {
        guard !shot.roles.isEmpty, fixedVariant == nil else { return }

        if let film, !film.native { return }
        if let initialRole, shot.role(withID: initialRole) != nil {
            selectRole(initialRole)
        } else if let next = shot.nextRole(after: nil, open: shotCoverage?.openRoleIDs ?? [], type: tripType) {
            selectRole(next.id)
        }
    }





    private func moveChips(_ moves: [MatchMove], selected: MatchMove, choose: @escaping (MatchMove) -> Void) -> some View {
        let trips = store.trips
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(moves) { move in
                    let places = move.places(in: trips)
                    let isOn = move == selected
                    let spoken: String = places == 0 ? move.title
                        : "\(move.title), filmed at \(places) \(places == 1 ? "place" : "places")"
                    Button {
                        choose(move)
                    } label: {
                        HStack(spacing: 5) {
                            Text(move.title)
                            if places > 0 {
                                Text("\(places)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background((isOn ? Color.black : Color.white).opacity(0.18), in: Capsule())
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isOn ? Color.orange : Color.black.opacity(0.5), in: Capsule())
                        .foregroundStyle(isOn ? Color.black : Color.white)
                    }
                    .accessibilityLabel(spoken)
                }
            }
            .padding(.horizontal, 2)
        }
    }


    @ViewBuilder
    private var matchCutSizeRow: some View {
        let _ = sizeVersion
        let move = currentMove
        if let size = MatchCutStore.size(for: move) {
            VStack(alignment: .leading, spacing: 6) {
                Label("It zooms until you're the size you were in your first \(move.title): "
                      + "\(Int((size * 100).rounded()))% of the frame's height.", systemImage: "person.crop.rectangle")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.85))
                Button("New size: let this take set it") {
                    MatchCutStore.setSize(nil, for: move)
                    sizeVersion += 1
                }
                .font(.subheadline.weight(.semibold))
                .tint(.orange)
            }
        } else {
            Label("Your first \(move.title) sets your size. Every take after it zooms until you're that size again.",
                  systemImage: "person.crop.rectangle")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.85))
        }
    }


    private var oneTakeFills: [OneTakeFill] {
        guard let trip = store.trip(id: tripID) else { return [] }
        return trip.oneTakePlan(oneTakeSetup.parts, day: day)
    }



    private var oneTakePartsEditor: some View {
        let fills = oneTakeFills
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(OneTakePart.allCases) { part in
                oneTakePartRow(part, fill: fills.first { $0.part == part })
            }
            Text(oneTakeTotalLine)
                .font(.footnote)
                .foregroundStyle(Color.white.opacity(0.7))
        }
    }

    private func oneTakePartRow(_ part: OneTakePart, fill: OneTakeFill?) -> some View {
        let included = oneTakeSetup.includes(part)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    oneTakeSetup.toggle(part)
                    oneTakeSetup.save()
                } label: {
                    Image(systemName: included ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(included ? Color.orange : Color.white.opacity(0.5))
                }
                .accessibilityLabel(included ? "Leave out \(part.title)" : "Put back \(part.title)")
                VStack(alignment: .leading, spacing: 2) {
                    Text(part == .matchCut ? "MATCH CUT · \(oneTakeSetup.matchMove.title)" : part.title)
                        .font(.headline)
                    Text(oneTakeFillLine(fill, included: included))
                        .font(.caption)
                        .foregroundStyle(included && fill?.adds == true ? Color.green : Color.white.opacity(0.6))
                }
                Spacer(minLength: 8)
                if included {
                    Menu {
                        ForEach(OneTakePart.lengthChoices, id: \.self) { seconds in
                            Button(clockString(seconds)) {
                                oneTakeSetup.lengths[part.rawValue] = seconds
                                oneTakeSetup.save()
                            }
                        }
                    } label: {
                        Text(clockString(oneTakeSetup.length(of: part)))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .accessibilityLabel("\(part.title) runs \(clockString(oneTakeSetup.length(of: part)))")
                }
            }
            if included {
                Text(part.doing(move: oneTakeSetup.matchMove))
                    .font(.footnote)
                    .foregroundStyle(Color.white.opacity(0.75))
                if part == .matchCut {
                    moveChips(MatchMove.allCases.filter { $0.fitsOneTake }, selected: oneTakeSetup.matchMove) { move in
                        oneTakeSetup.move = move.rawValue
                        oneTakeSetup.save()
                    }
                }
            }
        }
        .opacity(included ? 1 : 0.6)
    }


    private func oneTakeFillLine(_ fill: OneTakeFill?, included: Bool) -> String {
        guard included else { return "Left out this time" }
        guard let fill else { return "" }
        return fill.adds ? "Counts as \(fill.title)" : "\(fill.title), an extra today"
    }


    private var oneTakeTotalLine: String {
        let total = oneTakeSetup.total

        let perMinute = plan.fps >= 60 ? 0.45 : 0.2
        let gigabytes = total / 60 * perMinute
        var line = "About \(clockString(total)) before you walk back, roughly \(String(format: "%.1f", gigabytes)) GB. "
            + "It keeps rolling after that until you stop it."
        if let minutes = store.minutesOfVideoLeft, Double(minutes) * 0.2 < gigabytes {
            line += " That's more than the space left on the phone, so copy a trip to your SSD first."
        }
        return line
    }


    private var timingBinding: Binding<ShotTiming> {
        Binding(
            get: { timing },
            set: { newValue in
                timing = newValue
                TimingStore.save(newValue, shot: shot, plan: plan, catalogue: film?.timingID)
            })
    }


    private var displaySteps: [GuideStep] {
        if shot == .oneTake {

            return (camera.phase == .recording ? director.liveSteps(now: camera.elapsed) : nil) ?? plan.steps
        }
        var steps = plan.timeline(endingAt: timing.stopsByItself ? timing.length : nil)
        if hasExtra {
            let text = plan.isInShot
                ? "Hold still for 2 more seconds. It gives the edit room."
                : "Keep the phone steady for 2 more seconds. It gives the edit room."
            steps.append(GuideStep(start: timing.length, end: stopTime, text: text))
        }
        return steps
    }

    private var startHint: String {
        let buttons = plan.lens == .front
            ? "Start with the red button or a volume button."
            : "Start with the red button, a volume button or your Bluetooth remote."
        if shot == .matchCut {
            return buttons + " The light stays on while it finds you and goes off once you're framed. Then 5 flashes, and "
                + "it's rolling. If it can't find you, your remote starts it at the size you are."
        }
        var hint = buttons
        if timing.countdown == 0 {
            hint += " Recording starts straight away."
        } else if plan.lens != .front && plan.isInShot {
            hint += " The flash blinks 5 times, one a second, before recording starts."
        }
        if shot == .oneTake {
            hint += " 5 flashes lead into each part, and a fast flicker after the last one means walk back. Your remote "
                + "moves you on to the next part whenever you're ready."
        } else if plan.signalsDuringTake {
            hint += " While it records, 5 flashes lead into each new step, and a fast flicker means you're done."
        }
        if plan.signalsDuringTake {
            hint += " With AirPods in, you'll hear what's next too."
        }
        return hint
    }

    var body: some View {
        events(screen)
    }

    private var screen: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            CameraPreview(
                session: camera.session,
                hold: level.hold,
                onTap: { viewPoint, devicePoint in
                    showFocus(at: viewPoint)
                    camera.focus(at: devicePoint, lock: false)
                },
                onHold: { viewPoint, devicePoint in
                    showFocus(at: viewPoint)
                    camera.focus(at: devicePoint, lock: true)
                },
                onDrag: { distance in
                    camera.nudgeExposure(by: Float(-distance / 250))
                },
                onButton: { remotePressed() },
                onSecondaryButton: {
                    if camera.phase == .recording {
                        markMoment()
                    } else {
                        recordTapped()
                    }
                },
                onPinch: { scale, state in
                    switch state {
                    case .began:
                        pinching = true
                        camera.pinchZoom(scale: scale, began: true)
                    case .changed:
                        camera.pinchZoom(scale: scale, began: false)
                    default:
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { pinching = false }
                    }
                })
                .ignoresSafeArea()
                .overlay {
                    if let focusPoint {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.yellow, lineWidth: 2)
                            .frame(width: 76, height: 76)
                            .position(focusPoint)
                            .allowsHitTesting(false)
                    }
                }

            guides
                .ignoresSafeArea()
                .allowsHitTesting(false)

            shotGuideOverlay
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                if showsTeleprompter && !permissionDenied && countdownRemaining == nil {
                    TeleprompterPanel(script: store.trip(id: tripID)?.script(for: .talk),
                                      elapsed: camera.phase == .recording && camera.rolling ? camera.elapsed : nil,
                                      startsAt: plan.steps.last?.start ?? 2) {
                        editingScript = true
                    }
                    .padding(.top, 10)
                    .padding(.horizontal, 16)
                }
                if (showsPrompt || showsGuide) && level.hold == .upright {

                    frameStrip
                        .padding(.top, 10)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .allowsHitTesting(false)
                }
                Spacer()
                if (showsPrompt || showsGuide) && level.hold == .upsideDown {

                    frameStrip
                        .rotationEffect(.degrees(180))
                        .padding(.bottom, 10)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .allowsHitTesting(false)
                }
                bottomControls
            }

            facingLayer

            promptLayer

            if showBriefing && !isBusy && !permissionDenied {
                briefingCard
            }

            if permissionDenied {
                permissionView
            }
        }
        .statusBarHidden(true)
    }

    private func events<Content: View>(_ content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { _ in
                micName = MicCheck.currentMicName() ?? ""
                DispatchQueue.main.async { routeName = Self.songRouteName() }
            }
            .onChange(of: songs.selectedFile) { _, _ in
                loadSong()
                danceStart = carryOnPoint == nil ? .fromTop : .carryOn
            }
            .onChange(of: camera.phase) { oldPhase, phase in
                if oldPhase == .recording {

                    director.takeEnded()

                    if takeMotion == nil {
                        takeMotion = level.endTake()
                    }
                    if shot == .dance && songStartAtRecording == nil, let heard = song.heardPosition {

                        songStartAtRecording = max(0, heard - camera.elapsed)
                    }
                    song.stop()
                }
                if phase == .ready {
                    micName = MicCheck.currentMicName() ?? ""
                    cameraReady()
                }
            }
            .onReceive(lightClock) { _ in refreshLightLock() }
            .onReceive(watchClock) { _ in sendWatchStatus() }
            .onAppear(perform: start)
            .onDisappear(perform: finish)
            .onChange(of: level.hold) { _, hold in
                GimbalTracker.shared.finder.setHold(hold)
                WatchLink.shared.hold = hold
            }
            .onChange(of: camera.elapsed) { _, value in
                tick(value)
            }
            .onChange(of: inShot) { _, _ in planChanged() }
            .onChange(of: variant) { _, _ in planChanged() }
            .onChange(of: roleID) { _, _ in planChanged() }
            .onChange(of: take) { _, _ in planChanged() }
            .onChange(of: store.trimNotice) { _, notice in


                if let notice {
                    message = notice
                }
            }
            .sheet(item: $reviewClip, onDismiss: reviewDismissed) { clip in
                QuickReviewSheet(
                    tripID: tripID,
                    clipID: clip.id,
                    title: film?.title ?? ShotRow.forClip(clip)?.title ?? shot.title,
                    note: reviewNote) {
                    closeAfterReview = true
                }
            }
            .sheet(isPresented: $editingScript) {
                ScriptSheet(tripID: tripID, shot: .talk)
            }
    }




    private var guides: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            ZStack {
                if showGrid {
                    Path { path in
                        for third in [CGFloat(1) / 3, CGFloat(2) / 3] {
                            path.move(to: CGPoint(x: width * third, y: 0))
                            path.addLine(to: CGPoint(x: width * third, y: height))
                            path.move(to: CGPoint(x: 0, y: height * third))
                            path.addLine(to: CGPoint(x: width, y: height * third))
                        }
                    }
                    .stroke(Color.white.opacity(0.3), lineWidth: 0.5)
                }
                if let tilt = level.tilt, let off = level.offLevel, abs(off) < 20 {
                    let isLevel = abs(off) < 1

                    Capsule()
                        .fill(isLevel ? Color.yellow : Color.white.opacity(0.8))
                        .frame(width: isLevel ? 120 : 96, height: isLevel ? 3 : 2)
                        .rotationEffect(.degrees(-tilt))
                        .position(x: width / 2, y: height / 2)
                }
            }
        }
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {

              VStack(alignment: .leading, spacing: 8) {
               HStack(spacing: 8) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .padding(12)
                        .background(Color.black.opacity(0.5), in: Circle())
                }
                .disabled(isBusy)
                .opacity(isBusy ? 0.4 : 1)

                Button {
                    showGrid.toggle()
                } label: {
                    Image(systemName: showGrid ? "grid" : "square")
                        .font(.headline)
                        .padding(12)
                        .background(Color.black.opacity(0.5), in: Circle())
                }
                .opacity(isBusy ? 0 : 1)


                if camera.logActive {
                    Button {
                        showingLooks.toggle()
                    } label: {
                        Image(systemName: "camera.filters")
                            .font(.headline)
                            .padding(12)
                            .background(showingLooks ? Color.orange : Color.black.opacity(0.5), in: Circle())
                            .foregroundStyle(showingLooks ? Color.black : Color.white)
                    }
                    .opacity(isBusy ? 0 : 1)
                    .disabled(isBusy)
                }
               }
                GimbalBadge()
              }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(film == nil ? "\(shot.title) · \(takeLabel)" : filmTitle)
                        .font(.headline)
                    Text([camera.lensLabel, camera.formatLabel, camera.logActive ? looks.selected.shortName : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.8))

                    if let note = camera.logNote {
                        Label(note, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.orange)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let note = camera.flashNote {
                        Label(note, systemImage: "bolt.slash.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.yellow)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    filmingLine
                    if let glow = glowNow {
                        Label(glow == .golden ? "Golden hour: keeping the warm light" : "Blue hour: keeping the blue light",
                              systemImage: glow == .golden ? "sun.horizon.fill" : "moon.stars.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(glow == .golden ? Color.orange : Color.cyan)
                    }
                    if isTalkingShot && !micName.isEmpty {
                        Label("Mic: \(micName)", systemImage: "mic.fill")
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                    if camera.exposureLocked {
                        Text("FOCUS AND EXPOSURE LOCKED")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.yellow)
                    }
                }
                .padding(10)
                .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }

            if !isBusy {
                optionsRow
                quickKeptLine
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal)
        .padding(.top, 8)
    }



    private var optionsRow: some View {
        VStack(spacing: 8) {
            if plan.zoomRamp == nil && !camera.availableLenses.isEmpty {
                HStack(spacing: 8) {
                    ForEach(camera.availableLenses, id: \.self) { lens in
                        Button(camera.lensTitles[lens] ?? "") {
                            camera.setLens(lens)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(camera.currentLens == lens ? Color.orange : Color.black.opacity(0.5), in: Capsule())
                        .foregroundStyle(camera.currentLens == lens ? Color.black : Color.white)
                    }
                }
            }

            if showingLooks && camera.logActive {
                LookChips(overVideo: true)
            }
        }
    }

    @ViewBuilder
    private var centreOverlay: some View {
        if showsGuide {

            EmptyView()
        } else if director.isFinding && camera.phase != .recording {
            notice(shot == .matchCut
                ? "Finding you: stand where you'll do it, facing the phone. The light goes off once you're framed. "
                    + "Tap the button to cancel."
                : "Framing you: walk into your spot and stand still. It zooms you to the right size, then counts 3, 2, 1 "
                    + "and rolls. Tap the button to cancel.")
        } else if camera.phase == .recording {
            if plan.timelapseInterval != nil {
                lapseTimer
            } else if !camera.rolling {

                notice("Starting…")
            }

        } else if camera.phase == .finishing {
            ProgressView("Saving…")
                .tint(.white)
                .foregroundStyle(Color.white)
                .padding()
                .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        } else if case .failed(let text) = camera.phase {
            notice(text)
        } else if let message {
            notice(message)
        }
    }


    private var facingLayer: some View {
        GeometryReader { geometry in
            let hold = level.hold
            let across = hold.isSideways ? geometry.size.height : geometry.size.width
            VStack(spacing: 14) {
                holdBanner
                centreOverlay
                if hold != .upright && !isBusy && !plan.isInShot && !plan.before.isEmpty {
                    beforeNote
                }
                if let countdownRemaining {
                    countdownView(countdownRemaining)
                }
            }
            .frame(width: min(across, 640))
            .rotationEffect(.degrees(hold.screenRotation))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            .animation(.easeInOut(duration: 0.3), value: hold)
        }
        .allowsHitTesting(false)
    }


    private var heldRight: Bool {
        switch filming {
        case .landscape: return level.hold.isSideways
        case .portrait: return !level.hold.isSideways
        case .either: return true
        }
    }


    @ViewBuilder
    private var holdBanner: some View {
        if !heldRight && camera.phase == .ready && countdownRemaining == nil && reviewClip == nil && !permissionDenied
            && !showBriefing {
            let landscape = filming == .landscape
            VStack(spacing: 10) {
                Image(systemName: landscape ? "iphone.landscape" : "iphone")
                    .font(.system(size: 48))
                    .symbolEffect(.pulse)
                Text(landscape ? "Turn the phone to landscape" : "Turn the phone to portrait")
                    .font(.title3.weight(.bold))
                Text(landscape ? "This one's a big view, filmed wide to take in the whole scene."
                               : "This one's filmed upright, the way reels are watched.")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.white)
            .padding(20)
            .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 24)
        }
    }



    private var filmingLine: some View {
        let landscapeNow = level.hold.isSideways
        let text: String
        let symbol: String
        let colour: Color
        switch filming {
        case .landscape:
            text = landscapeNow ? "Landscape" : "Turn to landscape"
            symbol = landscapeNow ? "checkmark.circle.fill" : "iphone.landscape"
            colour = landscapeNow ? .green : .orange
        case .portrait:
            text = landscapeNow ? "Turn to portrait" : "Portrait"
            symbol = landscapeNow ? "iphone" : "checkmark.circle.fill"
            colour = landscapeNow ? .orange : .green
        case .either:
            text = landscapeNow ? "Landscape" : "Portrait"
            symbol = landscapeNow ? "iphone.landscape" : "iphone"
            colour = Color.white.opacity(0.8)
        }
        return Label(text + " · " + plan.mount.title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colour)
    }


    private var filmingNote: some View {
        let filming = self.filming
        return Label("\(filming.cardTitle), \(plan.mount.phrase).", systemImage: filming.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(filming == .either ? Color.white : filming.colour)
    }


    private var beforeNote: some View {
        Text(plan.before)
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.white)
            .padding(10)
            .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 24)
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.white)
            .padding(16)
            .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 24)
    }




    private var showsPrompt: Bool {
        camera.phase == .recording && camera.rolling && plan.timelapseInterval == nil && !showsTeleprompter
            && (!plan.isInShot || plan.lens == .front || shot == .reaction || shot == .oneTake)
    }


    private var showsGuide: Bool {
        director.isGuiding && camera.phase != .recording && countdownRemaining == nil
    }


    @ViewBuilder
    private var frameStrip: some View {
        if showsPrompt {
            promptStrip
        } else if showsGuide {
            guideStrip
        }
    }

    private var guideStrip: some View {
        Label(guideInPlace ? "You're in place. Press Record: watch, remote or here."
                           : "Walk to your spot. The watch shows the box.",
              systemImage: guideInPlace ? "checkmark.circle.fill" : "figure.walk")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(guideInPlace ? Color.green : Color.white)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 300, alignment: .leading)
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
    }




    private var promptLayer: some View {
        GeometryReader { geometry in
            let hold = level.hold
            VStack(spacing: 0) {
                if (showsPrompt || showsGuide) && hold.isSideways {
                    frameStrip
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 16)
            .padding(.horizontal, 16)
            .frame(width: geometry.size.height, height: geometry.size.width, alignment: .top)
            .rotationEffect(.degrees(hold.screenRotation))
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .allowsHitTesting(false)
    }



    @ViewBuilder
    private var promptStrip: some View {
        let steps = displaySteps
        let now = camera.elapsed
        if let index = steps.lastIndex(where: { now >= $0.start }) {
            let step = steps[index]
            let next: GuideStep? = index + 1 < steps.count ? steps[index + 1] : nil
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                    Text(timing.stopsByItself ? "\(clockString(now)) / \(clockString(stopTime))" : clockString(now))
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.85))
                }
                Text(step.headline)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let end = step.end {
                    ProgressView(value: min(1, max(0, (now - step.start) / max(end - step.start, 0.1))))
                        .tint(.orange)
                }
                if let next {
                    Text("At \(clockString(next.start)) · \(next.headline)")
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: 300, alignment: .leading)
            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var lapseTimer: some View {
        let interval = plan.timelapseInterval ?? 1
        let videoSeconds = camera.elapsed / interval / 30
        return VStack(spacing: 8) {
            Text(clockString(camera.elapsed))
                .font(.system(size: 64, weight: .bold).monospacedDigit())
            Text(String(format: "%.0f s of video so far", videoSeconds))
                .font(.headline)
            Text(camera.elapsed >= 600 ? "That's 10 minutes. Stop whenever you like." : "Aim for 10 minutes or more.")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.8))
        }
        .foregroundStyle(Color.white)
        .padding(24)
        .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 20))
    }

    private var bottomControls: some View {
        VStack(spacing: 14) {
            if shot == .dance && !isBusy {
                songPanel
            }
            if let markNote {
                Label(markNote, systemImage: "star.fill")
                    .font(.headline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(Color.yellow)
            }
            if pinching && !camera.lensLabel.isEmpty {
                Text(camera.lensLabel)
                    .font(.headline.monospacedDigit())
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.6), in: Capsule())
            }
            if !isBusy && !plan.isInShot && !plan.before.isEmpty && level.hold == .upright {
                Text(plan.before)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(10)
                    .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }
            if camera.phase == .recording && plan.isInShot && plan.timelapseInterval == nil {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 10, height: 10)
                    Text(timing.stopsByItself
                         ? "\(clockString(camera.elapsed)) / \(clockString(stopTime))"
                         : clockString(camera.elapsed))
                        .font(.headline.monospacedDigit())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.5), in: Capsule())
            }
            HStack {
                Group {
                    if !isBusy {
                        Button {
                            showBriefing = true
                        } label: {
                            Label("How it works", systemImage: "list.bullet")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.5), in: Capsule())
                        }
                    } else if camera.phase == .recording && plan.timelapseInterval == nil {

                        Button(action: markMoment) {
                            Label("Mark", systemImage: "star.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.yellow.opacity(0.85), in: Capsule())
                                .foregroundStyle(Color.black)
                        }
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 120, height: 44)

                Spacer()
                recordButton
                Spacer()

                Group {
                    if !isBusy {
                        Button {
                            showTiming = true
                        } label: {
                            let summary = TimingControls.summary(timing, extraSeconds: hasExtra ? Self.extraSeconds : 0)
                            VStack(alignment: .leading, spacing: 2) {
                                Label(summary.countdown, systemImage: "timer")
                                Text(summary.ending)
                                    .foregroundStyle(Color.white.opacity(0.8))
                            }
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                        }
                    } else if shot == .oneTake && camera.phase == .recording && director.run?.walkBackAt == nil {

                        Button {
                            _ = director.remoteNext(at: camera.elapsed)
                        } label: {
                            Label("Next part", systemImage: "forward.fill")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.5), in: Capsule())
                        }
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 120, height: 44)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal)
        .padding(.bottom, 24)
        .sheet(isPresented: $showTiming) {
            NavigationStack {
                Form {
                    TimingControls(timing: timingBinding, showsStopping: shot != .oneTake)
                }
                .navigationTitle("\(filmTitle) timing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showTiming = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private var recordButton: some View {
        let canPress = camera.phase == .ready || camera.phase == .recording
        return Button(action: recordTapped) {
            ZStack {
                Circle()
                    .strokeBorder(Color.white, lineWidth: 4)
                    .frame(width: 80, height: 80)
                if camera.phase == .recording || countdownRemaining != nil || director.isFinding {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.red)
                        .frame(width: 32, height: 32)
                } else {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 64, height: 64)
                }
            }
        }
        .disabled(!canPress)
        .opacity(canPress ? 1 : 0.4)
    }

    private var briefingCard: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        Text(film == nil ? "\(shot.title) · \(takeLabel)" : filmTitle)
                            .font(.title2.weight(.bold))
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .padding(10)
                                .background(Color.white.opacity(0.12), in: Circle())
                        }
                    }
                    if let message {
                        Label(message, systemImage: "info.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.orange)
                    }
                    if shot == .matchCut {
                        Text(currentMove.summary + ". " + currentMove.cut)
                            .foregroundStyle(Color.white.opacity(0.85))
                        matchCutSizeRow
                    } else if let role = currentRole {
                        Text(role.purpose)
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    cardHeading("Setup")
                    filmingNote
                    Text(plan.before)
                        .foregroundStyle(Color.white.opacity(0.8))
                    if let placement = plan.placement {
                        cardHeading("Where you are")
                        Text(placement)
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                    if shot == .oneTake {
                        cardHeading("Parts")
                        oneTakePartsEditor
                    } else {
                        cardHeading("Walkthrough")
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(displaySteps, id: \.self) { step in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(step.rangeLabel)
                                        .font(.subheadline.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(Color.orange)
                                        .frame(width: 84, alignment: .leading)
                                    Text(step.text)
                                }
                            }
                        }
                    }
                    if !shot.tips.isEmpty {
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(shot.tips, id: \.self) { tip in
                                    Label(tip, systemImage: "lightbulb")
                                        .font(.subheadline)
                                        .foregroundStyle(Color.white.opacity(0.85))
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text("Optional tips")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                        }
                        .tint(.orange)
                    }
                    TimingControls(timing: timingBinding, showsStopping: shot != .oneTake)
                        .padding(12)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    Text(startHint)
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.7))
                    Button {
                        showBriefing = false
                        HowItWorks.markSeen(shot, role: currentRole?.id)
                    } label: {
                        Text(plan.isInShot ? "Set up the shot" : "Got it")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
                .foregroundStyle(Color.white)
                .padding(20)
                .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 20))
                .padding(20)
                .padding(.top, 60)
            }
        }
    }

    private func cardHeading(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.white.opacity(0.5))
            .padding(.top, 4)
    }

    private func countdownView(_ remaining: Int) -> some View {
        VStack(spacing: 8) {
            Text("\(remaining)")
                .font(.system(size: 120, weight: .heavy).monospacedDigit())
            Text("Get into position")
                .font(.headline)
            Text("Press the button or the remote to cancel")
                .font(.footnote)
                .opacity(0.8)
        }
        .foregroundStyle(Color.white)
        .shadow(radius: 8)
        .allowsHitTesting(false)
    }

    private var permissionView: some View {
        VStack(spacing: 14) {
            Text("Camera access is off")
                .font(.title3.weight(.bold))
            Text("Turn on Camera and Microphone for Shot Guide in Settings.")
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            Button("Close") { dismiss() }
        }
        .foregroundStyle(Color.white)
        .padding(24)
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 20))
        .padding()
    }




    private func sendWatchStatus() {
        let phase: String
        if camera.phase == .recording {
            phase = "recording"
        } else if countdownRemaining != nil {
            phase = "counting"
        } else if director.isGuiding {
            phase = guideInPlace ? "inPlace" : "guiding"
        } else if director.isFinding {
            phase = "finding"
        } else {
            phase = "ready"
        }
        let gimbal = GimbalTracker.shared
        let creativeShot = CreativeLibrary.shared.shot(creative)
        UIDevice.current.isBatteryMonitoringEnabled = true
        let battery = UIDevice.current.batteryLevel
        WatchLink.shared.update([
            "shot": film?.title ?? ShotRow(shot: shot, role: roleID).title,
            "phase": phase,
            "count": countdownRemaining,
            "elapsed": camera.phase == .recording ? camera.elapsed : nil,
            "planned": camera.phase == .recording && timing.stopsByItself ? timing.length : nil,
            "gimbal": gimbal.connected ? (gimbal.tracking ? "Tracking · \(gimbal.framing.title)" : "Gimbal not tracking") : nil,
            "battery": battery >= 0 ? Int((battery * 100).rounded()) : nil,
            "creative": creativeShot?.title,
        ])
        if !["finding", "guiding", "inPlace"].contains(phase) {
            WatchLink.shared.update(["hint": nil, "size": nil])
        }
        WatchLink.shared.creativeStill(creativeShot.flatMap { CreativeLibrary.shared.still(for: $0) }, id: creativeShot?.id)
    }

    private func start() {
        guard !started else { return }
        started = true

        WatchLink.shared.onShutter = { remotePressed() }

        if GimbalTracker.shared.connected {
            let follows = [ShotType.follow, .orbit].contains(shot)
            Task { await GimbalTracker.shared.setTracking(follows) }
        }
        UIApplication.shared.isIdleTimerDisabled = true
        location.start()
        if let coordinate = location.location?.coordinate {
            lowLight = SunCalc.elevation(at: Date(), latitude: coordinate.latitude, longitude: coordinate.longitude).degrees < 0
        }
        take = store.nextTake(tripID: tripID, shot: shot, day: day)
        variant = variantFor(take: take)
        chooseStartingRole()
        timing = TimingStore.load(shot, plan: plan, catalogue: film?.timingID)
        showBriefing = shot == .oneTake
        level.start()
        director.attach(camera)

        let gimbalFinder = GimbalTracker.shared.finder
        gimbalFinder.setHold(level.hold)
        WatchLink.shared.hold = level.hold
        camera.setGimbalFeed { frame in gimbalFinder.process(frame) }
        director.voice.enabled = plan.signalsDuringTake
        if shot == .dance {
            loadSong()
            danceStart = carryOnPoint == nil ? .fromTop : .carryOn
            routeName = Self.songRouteName()
        }
        if let minutes = store.minutesOfVideoLeft, minutes < 10 {
            message = "Only about \(minutes) minutes of 4K space left. Copy a trip to your SSD soon."
        }
        CameraController.requestAccess { allowed in
            if allowed {
                cameraAllowed = true
                camera.configure(plan.captureConfig)
            } else {
                permissionDenied = true
            }
        }
    }

    private func finish() {
        director.stopGuiding()
        WatchLink.shared.onShutter = nil
        WatchLink.shared.update(["phase": "idle", "count": nil, "elapsed": nil, "planned": nil, "hint": nil, "size": nil,
                                 "creative": nil])
        cancelCountdown()
        director.takeEnded()
        director.voice.stop()
        if camera.phase == .recording {
            camera.stopRecording()
        }
        camera.setGimbalFeed(nil)
        camera.stop()
        level.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }


    private func cameraReady() {
        GimbalTracker.shared.lens = camera.gimbalLens
        lockedGlow = glowNow
        camera.setDaylightLock(lockedGlow != nil)
    }



    private var glowNow: SunCalc.Glow? {
        guard !shot.oftenIndoors, let coordinate = location.location?.coordinate else { return nil }
        return SunCalc.glow(at: Date(), latitude: coordinate.latitude, longitude: coordinate.longitude)
    }


    private func refreshLightLock() {
        let glow = glowNow
        guard glow != lockedGlow, camera.phase == .ready, countdownRemaining == nil else { return }
        lockedGlow = glow
        camera.setDaylightLock(glow != nil)
    }



    @ViewBuilder
    private var shotGuideOverlay: some View {
        switch plan.overlay {
        case .crosshair?:
            crosshair
        case nil:
            EmptyView()
        }
    }

    private var crosshair: some View {
        ZStack {
            Circle()
                .stroke(Color.yellow, lineWidth: 2)
                .frame(width: 46, height: 46)
            Rectangle()
                .fill(Color.yellow)
                .frame(width: 2, height: 76)
            Rectangle()
                .fill(Color.yellow)
                .frame(width: 76, height: 2)
        }
    }

    private func planChanged() {
        timing = TimingStore.load(shot, plan: plan, catalogue: film?.timingID)
        director.voice.enabled = plan.signalsDuringTake
        showBriefing = shot == .oneTake
        if cameraAllowed {
            camera.configure(plan.captureConfig)

            lockedGlow = glowNow
            camera.setDaylightLock(lockedGlow != nil)
        }
    }

    private func showFocus(at point: CGPoint) {
        focusPoint = point
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if focusPoint == point {
                focusPoint = nil
            }
        }
    }

    private func recordTapped() {
        if countdownRemaining != nil {
            cancelCountdown()
            return
        }
        if director.isFinding && camera.phase != .recording {
            cancelFinding()
            return
        }
        if director.isGuiding && camera.phase != .recording {

            director.stopGuiding()
            guideInPlace = false
            director.voice.say("Three, two, one.")
            startCountdown(seconds: 3)
            return
        }
        switch camera.phase {
        case .recording:
            camera.stopRecording()
        case .ready:
            guard reviewClip == nil, !permissionDenied else { return }
            if shot == .dance && song.loadedURL == nil {
                message = "Pick a song first."
                showSongPicker = true
                return
            }
            message = nil

            store.trimNotice = nil
            showBriefing = false
            if shot == .matchCut {
                startFinding()
            } else if let target = guideTarget {
                startGuide(target)
            } else if timing.countdown > 0 {
                startCountdown()
            } else {
                startSong(lead: 0)
                beginRecording()
            }
        default:
            break
        }
    }




    private func remotePressed() {
        if director.isFinding && camera.phase != .recording {
            director.goAnyway()
            return
        }
        if shot == .oneTake && camera.phase == .recording {
            if !director.remoteNext(at: camera.elapsed) {
                camera.stopRecording()
            }
            return
        }
        recordTapped()
    }



    private func startFinding() {
        let move = currentMove
        MatchCutStore.lastMove = move
        director.voice.say("Stand where you'll do it, facing the phone.")
        director.startFinding(move: move, zooms: true, hold: level.hold) { size in
            if MatchCutStore.size(for: move) == nil, let size {
                MatchCutStore.setSize(size, for: move)
                sizeVersion += 1
            }
            director.voice.say("Got you.")
            startCountdown()
        }
    }

    private func cancelFinding() {
        director.stopFinding()
    }



    private var autoFrameSize: Double? {
        guard plan.isInShot, plan.lens != .front else { return nil }

        if let size = CreativeLibrary.shared.shot(creative)?.frame {
            return size
        }
        switch shot {
        case .wide: return roleID == "human-scale" ? 0.2 : nil
        case .tele: return 0.1
        case .moment: return 0.42
        case .silhouette: return 0.3
        case .dance: return 0.45
        default: return nil
        }
    }




    private var guideTarget: TakeDirector.GuideTarget? {
        guard let size = autoFrameSize else { return nil }
        if let shot = CreativeLibrary.shared.shot(creative), let spot = CreativeLibrary.shared.personSpot(for: shot) {
            return TakeDirector.GuideTarget(x: spot.x, feet: spot.feet, height: shot.frame ?? spot.height)
        }
        let feet: Double
        switch self.shot {
        case .moment, .dance: feet = 0.95
        case .tele: feet = 0.72
        default: feet = 0.8
        }
        return TakeDirector.GuideTarget(x: 0.5, feet: feet, height: size)
    }

    private func startGuide(_ target: TakeDirector.GuideTarget) {
        guideInPlace = false
        director.startGuiding(target: target, personHeight: YouHeight.metres, hold: level.hold, ready: {
            guideInPlace = true
        }, moved: {
            guideInPlace = false
        })
    }




    private func startFraming(_ size: Double) {
        director.voice.say("Walk into your spot. I'll frame you.")
        director.startFraming(size: size, hold: level.hold) { _ in
            director.voice.say("Got you.")
            startCountdown(seconds: 3)
        }
    }

    private func startCountdown(seconds: Int? = nil) {
        showBriefing = false
        let total = max(seconds ?? timing.countdown, 1)
        let shortCount = seconds != nil
        startSong(lead: Double(total))

        let useFlash = plan.isInShot && plan.lens != .front && camera.hasTorch
        let speaks = plan.signalsDuringTake
        countdownTask?.cancel()
        countdownTask = Task { @MainActor in
            for remaining in stride(from: total, through: 1, by: -1) {
                countdownRemaining = remaining
                if shortCount {

                    director.voice.say("\(remaining)")
                } else if speaks && remaining == min(total, 5) {
                    director.voice.say(remaining == 5 ? "Recording in five" : "Recording in \(remaining)")
                }
                if useFlash && remaining <= 5 {
                    camera.setTorch(true)
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    camera.setTorch(false)
                    try? await Task.sleep(nanoseconds: 800_000_000)
                } else {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                if Task.isCancelled {
                    camera.setTorch(false)
                    return
                }
            }
            countdownRemaining = nil
            countdownTask = nil
            beginRecording()
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdownRemaining = nil
        camera.setTorch(false)
        song.stop()
    }

    private func beginRecording() {
        let now = Date()

        if let minutes = store.minutesOfVideoLeft, minutes < Self.stopAtMinutesLeft {
            message = "The phone is full. Copy this outing to your SSD and free up space, or delete something, then film again."
            return
        }
        spaceWarned = false
        markNote = nil
        lastSpaceCheck = 0
        guard let url = store.newClipURL(tripID: tripID, shotName: shot.rawValue, take: take, date: now, day: day,
                                         fileExtension: "mov") else {
            message = "Couldn't find this trip's folder."
            return
        }
        let used = plan
        let coordinate = location.location?.coordinate
        zoomStarted = false
        marks = []
        takeMotion = nil
        startZoom = camera.displayZoom
        if used.exposure == .lockAtStart {
            camera.lockFocusAndExposure()
        }
        level.beginTake()


        takeSettings = nil
        let glow = glowNow

        let filmingLens = camera.deviceLens ?? used.lens
        let reuse = glow == nil ? Self.sameSpotWhiteBalance(in: store.trip(id: tripID), latitude: coordinate?.latitude,
                                                            longitude: coordinate?.longitude, at: now, lens: filmingLens) : nil
        camera.beginTake(reuse: reuse, daylight: glow != nil, lens: used.lens) { settings in
            takeSettings = settings
        }
        songStartAtRecording = nil
        if shot == .dance {
            camera.onRecordingStarted = { lag in

                songStartAtRecording = song.heardPosition.map { max(0, $0 - lag) }
            }
        }


        let planned: Double? = timing.stopsByItself && used.timelapseInterval == nil ? stopTime : nil
        camera.startRecording(to: url, hold: level.hold, latitude: coordinate?.latitude, longitude: coordinate?.longitude) { result in
            saveTake(result, plan: used, startedAt: now, latitude: coordinate?.latitude, longitude: coordinate?.longitude,
                     plannedLength: planned)
        }

        if shot == .oneTake {
            oneTakeSetup.save()
            let parts = oneTakeSetup.parts
            director.startOneTake(parts: parts, lengths: parts.map { oneTakeSetup.length(of: $0) },
                                  move: oneTakeSetup.matchMove, hold: level.hold)
        } else if used.signalsDuringTake {
            director.startTimeline(used.timeline(endingAt: timing.stopsByItself ? timing.length : nil))
        }
    }

    private func markMoment() {
        guard camera.phase == .recording else { return }
        let time = camera.elapsed
        marks.append(time)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        markNote = "Marked at \(clockString(time))"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if markNote == "Marked at \(clockString(time))" {
                markNote = nil
            }
        }
    }


    static let stopAtMinutesLeft = 2

    static let warnAtMinutesLeft = 10


    private func checkSpace(_ value: Double) {
        guard value - lastSpaceCheck >= 2, let minutes = store.minutesOfVideoLeft else { return }
        lastSpaceCheck = value
        if minutes < Self.stopAtMinutesLeft {
            camera.stopRecording()
            markNote = "Phone full: take stopped and saved"
        } else if minutes < Self.warnAtMinutesLeft, !spaceWarned {
            spaceWarned = true
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            markNote = "Phone nearly full: about \(minutes) min left"
        }
    }

    private func tick(_ value: Double) {
        guard camera.phase == .recording else { return }
        checkSpace(value)
        if let ramp = plan.zoomRamp, !zoomStarted, value >= ramp.startAt {
            zoomStarted = true
            camera.rampZoom(fromDisplay: ramp.from, toDisplay: ramp.to, duration: ramp.duration)
        }

        director.tick(value)
        if shot == .oneTake, director.run?.walkBackAt != nil, takeMotion == nil {

            takeMotion = level.endTake()
        }
        if timing.stopsByItself, shot != .oneTake, value >= stopTime {
            camera.stopRecording()
            if plan.facesAwayOnTripod {
                director.walkBack()
            }
        }
        if shot == .dance && song.finished && value > 1 {
            camera.stopRecording()
            director.walkBack()
        }
    }

    private func saveTake(_ result: RecordingResult?, plan used: ShotPlan, startedAt: Date, latitude: Double?, longitude: Double?,
                          plannedLength: Double?) {


        if shot == .matchCut {
            camera.setZoom(display: startZoom)
        } else {
            camera.resetZoom(to: used.lens)
        }
        if used.exposure == .lockAtStart {
            camera.resetFocusAndExposure()
        }
        camera.endTake()
        let settings = takeSettings
        takeSettings = nil
        let motion = takeMotion ?? level.endTake()
        takeMotion = nil

        let oneTakeRun = shot == .oneTake ? director.finishOneTake() : nil
        guard let result else {
            if let problem = camera.startProblem {
                message = "That take didn't start. The camera said \u{201C}\(problem)\u{201D}. Try again."
            } else if let problem = camera.saveProblem {
                message = "That take couldn't be saved: \(problem) Nothing playable was filmed (anything on the phone was set aside, not deleted). Try again."
            } else {
                message = "That take didn't save. Try again."
            }
            return
        }
        let takeMarks = marks
        let zoomAtStart = startZoom
        let songInfo: (name: String, url: URL)? = shot == .dance ? songs.selected.map { ($0.name, songs.url(for: $0)) } : nil
        let songStart = songStartAtRecording
        let check = Self.checkResult(motion, kind: shot.takeCheck(variantName: used.variantName), onTripod: used.isInShot)
        Task { @MainActor in
            let duration = await Self.duration(of: result.url) ?? result.elapsed
            let light = SunCalc.light(at: startedAt, latitude: latitude, longitude: longitude)
            let lens: String
            if let ramp = used.zoomRamp {
                lens = CameraController.formatZoom(ramp.from) + " to " + CameraController.formatZoom(ramp.to)
            } else {
                lens = result.lensLabel
            }
            var tags = light.tags
            if used.isInShot && shot != .timelapse {
                tags.append("me")
            }
            if shot == .wildlife {
                tags.append("wildlife")
            }

            var parts: [ClipPart]? = nil
            if let oneTakeRun, let trip = store.trip(id: tripID) {
                let reached = Array(oneTakeRun.parts.prefix(oneTakeRun.starts.count))
                let fills = trip.oneTakePlan(reached, day: day)
                parts = oneTakeRun.clipParts(duration: duration, fills: fills) { partShot in
                    store.nextTake(tripID: tripID, shotName: partShot.rawValue, day: day)
                }
            }


            var clip = Clip(
                fileName: result.url.lastPathComponent,
                shot: shot.rawValue,
                take: used.take,
                variant: used.variantName,
                recordedAt: startedAt,
                timeZoneID: TimeZone.current.identifier,
                durationSeconds: duration,
                latitude: latitude,
                longitude: longitude,
                light: light.label,
                lens: lens,
                fps: result.fps,
                resolution: result.resolution,
                inShot: used.isInShot,
                tags: tags,
                favourite: false,
                notes: "",
                marks: takeMarks.isEmpty ? nil : takeMarks,
                day: day,
                shake: motion?.shake,
                tilt: motion?.tilt,
                check: check?.text,
                checkPassed: check?.passed,
                zoom: zoomAtStart,
                songName: songInfo?.name,
                songFile: songInfo.flatMap { store.attachSong($0.url, name: $0.name, tripID: tripID) },
                songStart: songStart,
                colourProfile: result.log ? (result.log2 ? Clip.appleLog2 : Clip.appleLog) : Clip.normalColour,
                whiteBalance: settings?.whiteBalance,
                iso: settings?.iso,
                shutter: settings?.shutter,
                orientation: result.sideways ? Clip.landscape : Clip.portrait,
                role: used.role?.id,
                plannedLength: plannedLength)
            clip.parts = parts

            clip.stop = stop
            clip.idea = idea
            clip.beat = beat
            clip.creative = creative
            clip.section = section
            clip.extra = extra ? true : nil
            clip.shotLine = shotLine

            if let film {
                clip.catalogID = film.catalogID
                clip.variation = film.variation
                clip.level = film.level
                clip.planItem = film.quick ? nil : film.planItem
                clip.scriptID = film.scriptID
                clip.shootPlace = film.place
                clip.shootTitle = film.title
                clip.quick = film.quick ? true : nil
            }
            clip.aperture = settings?.aperture
            clip.phone = InstallInfo.phoneModel
            clip.thermal = InstallInfo.thermalState
            clip.battery = InstallInfo.batteryPercent

            clip.look = result.log ? looks.selected.shortName : nil

            let reason = camera.saveProblem
            if result.interrupted {
                clip.interrupted = true
                clip.tags.append("interrupted")
                clip.notes = "Interrupted" + (reason.map { ": \($0)" } ?? "") + ". Kept up to \(Salvage.clock(duration))."
            }
            store.addClip(clip, to: tripID)
            if let parts {

                reviewNote = parts.isEmpty
                    ? "It stopped before its first part, so it doesn't count for anything."
                    : "Saved as " + Self.listed(parts.map { $0.takeTitle }) + "."
            } else if result.interrupted {
                reviewNote = "Interrupted" + (reason.map { " (\($0))" } ?? "") + ". Saved up to \(Salvage.clock(duration))."
            } else {

                reviewNote = "Saved \u{00B7} \(Salvage.clock(duration))"
            }
            if film?.quick == true && !result.interrupted {

                quickKept = clip.id
                reviewDismissed()
            } else {
                reviewClip = store.trip(id: tripID)?.clips.first(where: { $0.id == clip.id }) ?? clip
            }


            let clipID = clip.id
            let suggested = await TagSuggester.suggestions(for: result.url)
            if !suggested.isEmpty {
                store.addTags(suggested, clipID: clipID, tripID: tripID)
            }
        }
    }


    static func checkResult(_ motion: TakeMotion?, kind: TakeCheckKind, onTripod: Bool) -> (text: String, passed: Bool)? {
        guard kind != .none, let motion else { return nil }
        var problems: [String] = []
        var passed = true
        if motion.shake > (onTripod ? 3.0 : 6.0) {
            problems.append(onTripod ? "the tripod moved or shook" : "shaky")
            passed = false
        } else if motion.shake > (onTripod ? 1.2 : 3.0) {
            problems.append(onTripod ? "the tripod wobbled a little" : "a bit shaky")
            passed = false
        }
        var tiltNote: String? = nil
        if kind == .steadyAndLevel, let tilt = motion.tilt, abs(tilt) >= 2 {
            let degrees = Int(abs(tilt).rounded())
            if abs(tilt) >= 5 {
                problems.append("tilted \(degrees)°")
                passed = false
            } else {
                tiltNote = "Tilted \(degrees)°, which the edit can straighten."
            }
        }
        if problems.isEmpty {
            let base = kind == .steadyAndLevel && tiltNote == nil ? "Steady and level" : "Steady"
            return (tiltNote.map { base + ". " + $0 } ?? base, true)
        }
        let joined = problems.joined(separator: " and ")
        let first: String = joined.prefix(1).uppercased()
        let rest = String(joined.dropFirst())
        return (first + rest + ". Another take?", passed)
    }



    static func sameSpotWhiteBalance(in trip: Trip?, latitude: Double?, longitude: Double?, at date: Date,
                                     lens: LensChoice) -> WhiteBalance? {
        guard let trip else { return nil }
        let recent = trip.clips.filter {
            $0.whiteBalance?.lens == lens.rawValue && $0.recordedAt <= date && date.timeIntervalSince($0.recordedAt) < 15 * 60
        }
        guard let last = recent.max(by: { $0.recordedAt < $1.recordedAt }) else { return nil }
        if let latitude, let longitude, let lastLatitude = last.latitude, let lastLongitude = last.longitude {
            let here = CLLocation(latitude: latitude, longitude: longitude)
            let there = CLLocation(latitude: lastLatitude, longitude: lastLongitude)
            return here.distance(from: there) <= 300 ? last.whiteBalance : nil
        }
        return last.whiteBalance
    }



    private func reviewDismissed() {
        reviewNote = nil
        if closeAfterReview {
            closeAfterReview = false
            dismiss()
            return
        }
        take = store.nextTake(tripID: tripID, shot: shot, day: day)
        if shot.roles.isEmpty || fixedVariant != nil {
            variant = variantFor(take: take)
        }
        if shot == .dance {
            danceStart = carryOnPoint == nil ? .fromTop : .carryOn
        }
    }


    private var filmTitle: String {
        film?.title ?? shot.title
    }


    @ViewBuilder
    private var quickKeptLine: some View {
        if let id = quickKept, camera.phase == .ready, countdownRemaining == nil,
           let clip = store.trip(id: tripID)?.clips.first(where: { $0.id == id }) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.green)
                Text("Kept · \(Salvage.clock(clip.durationSeconds))")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                Button("Delete", role: .destructive) {
                    confirmingQuickDelete = true
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 14)
            .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(Color.white)
            .confirmationDialog("Delete this take?", isPresented: $confirmingQuickDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    quickKept = nil
                    store.deleteClip(id, from: tripID)
                }
                Button("Keep it", role: .cancel) {}
            }
        }
    }


    static func listed(_ items: [String]) -> String {
        guard items.count > 1, let last = items.last else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }

    private static func duration(of url: URL) async -> Double? {
        let asset = AVURLAsset(url: url)
        guard let time = try? await asset.load(.duration) else { return nil }
        let seconds = CMTimeGetSeconds(time)
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }
}



enum HowItWorks {

    private static func key(_ shot: ShotType, role: String?) -> String {
        "howItWorks.seen." + shot.rawValue + (role.map { ".role." + $0 } ?? "")
    }

    static func seen(_ shot: ShotType, role: String? = nil) -> Bool {
        UserDefaults.standard.bool(forKey: key(shot, role: role))
    }

    static func markSeen(_ shot: ShotType, role: String? = nil) {
        UserDefaults.standard.set(true, forKey: key(shot, role: role))
    }
}


enum DanceStart: Hashable {

    case carryOn
    case fromTop
    case picked
}



extension ShotCameraView {

    var carryOnPoint: Double? {
        guard let name = songs.selected?.name, let trip = store.trip(id: tripID) else { return nil }
        let takes = trip.clips.filter { $0.shot == ShotType.dance.rawValue && $0.songName == name && $0.songStart != nil }
        guard let last = takes.max(by: { $0.recordedAt < $1.recordedAt }), let start = last.songStart else { return nil }
        return max(0, start + last.durationSeconds - 10)
    }

    var danceStartPoint: Double {
        switch danceStart {
        case .carryOn: return carryOnPoint ?? 0
        case .fromTop: return 0
        case .picked: return pickedPoint
        }
    }

    func loadSong() {
        guard let selected = songs.selected else {
            song.stop()
            return
        }
        if !song.load(songs.url(for: selected)) {
            message = "That song couldn't be played. Pick another."
        }
    }



    func startSong(lead: Double) {
        guard shot == .dance, song.loadedURL != nil else { return }
        let point = danceStartPoint
        let early = min(lead, point)
        song.play(from: point - early, after: lead - early)
    }


    static func songRouteName() -> String {
        let headphones: [AVAudioSession.Port] = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .headphones, .airPlay]
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return outputs.first { headphones.contains($0.portType) }?.portName ?? ""
    }

    var songPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            songTitleButton
            if songs.selected != nil {
                startPicker
                if danceStart == .picked {
                    Button("Starting at \(clockString(pickedPoint)) · Change") {
                        showPointPicker = true
                    }
                    .font(.caption.weight(.semibold))
                }
                Text(routeLine)
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.75))
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .sheet(isPresented: $showSongPicker) {
            SongPickerSheet()
                .environmentObject(songs)
        }
        .sheet(isPresented: $showPointPicker) {
            pointSheet
        }
        .onChange(of: danceStart) { _, start in
            if start == .picked {
                showPointPicker = true
            }
        }
    }

    private var routeLine: String {
        routeName.isEmpty
            ? "Plays on the phone's speaker. Connect your AirPods to hear it better."
            : "Plays in \(routeName)"
    }

    private var songTitleButton: some View {
        Button {
            showSongPicker = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .foregroundStyle(Color.orange)
                Text(songs.selected?.name ?? "Pick a song")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(songs.selected == nil ? "" : "Change")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.7))
            }
        }
    }

    private var startPicker: some View {
        Picker("Start", selection: $danceStart) {
            if let carry = carryOnPoint {
                Text("Carry on \(clockString(carry))").tag(DanceStart.carryOn)
            }
            Text("From the top").tag(DanceStart.fromTop)
            Text("Pick a point").tag(DanceStart.picked)
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private var pointSheet: some View {
        if let selected = songs.selected {
            SongPointSheet(songURL: songs.url(for: selected), point: $pickedPoint)
        }
    }
}
