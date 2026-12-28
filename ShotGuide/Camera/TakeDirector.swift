import AVFoundation
import QuartzCore
import UIKit




final class VoicePrompts {
    private let synthesizer = AVSpeechSynthesizer()

    var enabled = false


    func say(_ words: String) {
        guard enabled, !words.isEmpty, Self.headphonesIn else { return }
        let utterance = AVSpeechUtterance(string: words)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-AU") ?? AVSpeechSynthesisVoice(language: "en-GB")
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }


    static var headphonesIn: Bool {
        let ports: [AVAudioSession.Port] = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .headphones]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { ports.contains($0.portType) }
    }
}





final class TakeDirector: ObservableObject {
    let voice = VoicePrompts()

    private weak var camera: CameraController?
    private let finder = PersonFinder()

    private enum Action {
        case blink
        case say(String)
    }

    private struct Cue {
        let at: Double
        let action: Action
    }


    private var cues: [Cue] = []




    struct OneTakeRun {
        var parts: [OneTakePart]
        var lengths: [Double]
        var move: MatchMove
        var index = 0

        var starts: [Double] = [0]

        var clock: Double = 0

        var walkBackAt: Double? = nil

        var finding = false
    }

    @Published private(set) var run: OneTakeRun? = nil
    private var hold: PhoneHold = .sidewaysLeft






    struct GuideTarget: Equatable {
        var x: Double
        var feet: Double
        var height: Double



        var rect: CGRect {
            let w = height * 0.5
            return CGRect(x: x - w / 2, y: feet - height, width: w, height: height)
        }
    }



    struct Guiding {
        var target: GuideTarget
        var personHeight: Double
        var inPlace = false
        var stillCount = 0
        var lastBox: CGRect? = nil
        var lastWords = ""
        var lastSaid: CFTimeInterval = 0
        var ready: () -> Void
        var moved: () -> Void
    }

    @Published private(set) var guiding: Guiding? = nil
    var isGuiding: Bool { guiding != nil }


    static let stepLength = 0.75

    func startGuiding(target: GuideTarget, personHeight: Double, hold: PhoneHold, ready: @escaping () -> Void,
                      moved: @escaping () -> Void) {
        guard let camera else { return }
        guiding = Guiding(target: target, personHeight: personHeight, ready: ready, moved: moved)
        finder.setUp(hold: hold, upperBodyOnly: false)
        finder.onPeople = { [weak self] boxes in
            self?.guide(boxes)
        }
        camera.setPersonFinder(finder)
        WatchLink.shared.update(["target": Self.list(target.rect), "you": nil, "hint": "Walk into the frame"])
        speak("Walk out to your spot. I'll guide you.")
    }

    func stopGuiding() {
        guard guiding != nil else { return }
        guiding = nil
        finder.onPeople = nil
        camera?.setPersonFinder(nil)
        WatchLink.shared.update(["target": nil, "you": nil, "hint": nil, "steps": nil])
    }



    private var fieldOfView: Double {
        let zoom = max(camera?.displayZoom ?? 1, 0.3)
        return 2 * atan(tan(73.7 / 2 * Double.pi / 180) / zoom)
    }


    private var sideways: Bool { WatchLink.shared.hold.isSideways }


    private var heightView: Double {
        sideways ? 2 * atan(tan(fieldOfView / 2) * 9 / 16) : fieldOfView
    }


    func distance(forShare share: Double, height: Double) -> Double {
        height / (2 * max(share, 0.01) * tan(heightView / 2))
    }

    private func guide(_ boxes: [CGRect]) {
        guard var current = guiding else { return }
        let now = CACurrentMediaTime()

        let tallest = boxes.map { $0.height }.max() ?? 0
        let people = boxes.filter { $0.height >= tallest * 0.5 && $0.height > 0.02 }
        guard let first = people.first else {
            current.stillCount = 0
            current.lastBox = nil
            if current.inPlace {
                current.inPlace = false
                current.moved()
            }
            WatchLink.shared.update(["you": nil, "steps": nil])
            say("Walk into the frame", &current, at: now)
            guiding = current
            return
        }
        let box = people.dropFirst().reduce(first) { $0.union($1) }
        let target = current.target

        let here = distance(forShare: Double(box.height), height: current.personHeight)
        let there = distance(forShare: target.height, height: current.personHeight)
        let back = there - here
        let sizeOff = abs(Double(box.height) / target.height - 1)

        let frameWidth = 2 * here * tan(heightView / 2) * (sideways ? 16.0 / 9 : 9.0 / 16)
        let offAcross = Double(box.midX) - target.x
        let across = offAcross * frameWidth
        let backSteps = Int((abs(back) / Self.stepLength).rounded())
        let acrossSteps = Int((abs(across) / Self.stepLength).rounded())
        var parts: [String] = []
        if sizeOff > 0.12 {
            if backSteps >= 1 {
                parts.append(Self.steps(backSteps) + (back > 0 ? " back" : " closer"))
            } else {
                parts.append(back > 0 ? "A little further back" : "A little closer")
            }
        }
        if abs(offAcross) > 0.06 {


            let side = offAcross > 0 ? "your right" : "your left"
            if acrossSteps >= 1 {
                parts.append((parts.isEmpty ? Self.steps(acrossSteps) : "\(acrossSteps)") + " to " + side)
            } else {
                parts.append("a touch to " + side)
            }
        }

        if let last = current.lastBox, abs(last.midX - box.midX) < 0.015, abs(last.height - box.height) < 0.03 * box.height {
            current.stillCount += 1
        } else {
            current.stillCount = 0
        }
        current.lastBox = box
        WatchLink.shared.update(["you": Self.list(box), "steps": parts.isEmpty ? nil : parts.joined(separator: ", ")])
        if parts.isEmpty {
            if current.stillCount >= 2, !current.inPlace {
                current.inPlace = true
                current.lastWords = "in place"
                current.lastSaid = now
                guiding = current
                WatchLink.shared.update(["hint": "That's it"])
                speak("That's it. Press record when you're ready.")
                current.ready()
                return
            }
            if !current.inPlace {
                say("Hold still", &current, at: now)
            }
        } else {
            if current.inPlace {
                current.inPlace = false
                current.moved()
            }
            say(parts.joined(separator: ", "), &current, at: now)
        }
        guiding = current
    }


    private func say(_ words: String, _ current: inout Guiding, at now: CFTimeInterval) {
        WatchLink.shared.update(["hint": words])
        guard words != current.lastWords || now - current.lastSaid > 5 else { return }
        current.lastWords = words
        current.lastSaid = now
        speak(words)
    }


    private func speak(_ words: String) {
        if WatchLink.shared.isWatchOpen {
            WatchLink.shared.speak(words)
        } else {
            voice.say(words)
        }
    }

    private static func steps(_ n: Int) -> String {
        let words = ["Zero", "One step", "Two steps", "Three steps", "Four steps", "Five steps", "Six steps",
                     "Seven steps", "Eight steps", "Nine steps", "Ten steps"]
        return n < words.count ? words[n] : "\(n) steps"
    }

    private static func list(_ r: CGRect) -> [Double] {
        [Double(r.minX), Double(r.minY), Double(r.maxX), Double(r.maxY)]
    }




    struct Finding {

        var target: Double?
        var zooms: Bool
        var readings: [Double] = []
        var settleUntil: CFTimeInterval = 0
        var lastHint: CFTimeInterval = 0
        var found: (Double?) -> Void
    }

    @Published private(set) var finding: Finding? = nil

    var isFinding: Bool { finding != nil }

    func attach(_ camera: CameraController) {
        self.camera = camera
    }




    private func leadIn(to time: Double, saying words: String?) {
        for second in 1...5 {
            cues.append(Cue(at: time - Double(6 - second), action: .blink))
        }
        if let words {
            cues.append(Cue(at: time - 5, action: .say(words)))
        }
        cues.sort { $0.at < $1.at }
    }



    func startTimeline(_ steps: [GuideStep]) {
        cues = []
        run = nil
        for index in steps.indices.dropFirst() where steps[index].start - steps[index - 1].start >= 5 {
            leadIn(to: steps[index].start, saying: "Next: " + steps[index].headline)
        }
    }


    func tick(_ now: Double) {
        while let first = cues.first, first.at <= now {
            cues.removeFirst()
            fire(first.action)
        }
        if let current = run, !current.finding, current.walkBackAt == nil, current.index < current.parts.count,
           now >= current.clock + current.lengths[current.index] {
            advance(at: now)
        }
    }

    private func fire(_ action: Action) {
        switch action {
        case .blink:
            camera?.blinkTorch()
        case .say(let words):
            voice.say(words)
        }
    }


    func walkBack(saying words: String = "Done. Walk back to the phone.") {
        camera?.flickerTorch()
        voice.say(words)
    }


    func takeEnded() {
        cues = []
        stopFinding()
    }



    func startOneTake(parts: [OneTakePart], lengths: [Double], move: MatchMove, hold: PhoneHold) {
        cues = []
        self.hold = hold
        run = OneTakeRun(parts: parts, lengths: lengths, move: move)
        beginPart(at: 0)
    }


    private func beginPart(at now: Double) {
        guard var current = run, current.index < current.parts.count else { return }
        current.clock = now
        if current.parts[current.index] == .matchCut {
            current.finding = true
            run = current
            let move = current.move
            voice.say("\(move.title). Walk slowly towards the phone until the light goes off.")
            startFinding(move: move, zooms: false, hold: hold) { [weak self] size in

                if MatchCutStore.size(for: move) == nil, let size {
                    MatchCutStore.setSize(size, for: move)
                }
                self?.matchCutFound()
            }
            return
        }
        run = current
        scheduleSignals(for: current)
    }


    private func matchCutFound() {
        guard var current = run, let now = camera?.elapsed else { return }
        current.finding = false
        current.clock = now + 5
        run = current
        leadIn(to: now + 5, saying: "Got you. Your move in five.")
        cues.append(Cue(at: now + 5, action: .say("Go")))
        cues.sort { $0.at < $1.at }
        scheduleSignals(for: current)
    }



    private func scheduleSignals(for current: OneTakeRun) {
        let part = current.parts[current.index]
        let end = current.clock + current.lengths[current.index]
        if part == .clones && end - current.clock >= 60 {
            var nudge = current.clock + 30
            while nudge <= end - 60 {
                leadIn(to: nudge, saying: "New spot")
                nudge += 30
            }
            leadIn(to: end - 30, saying: "Walk out, and leave it empty")
        }
        if current.index + 1 < current.parts.count {
            let next = current.parts[current.index + 1]
            leadIn(to: end, saying: "Next: " + GuideStep(start: 0, end: nil, text: next.text(move: current.move)).headline)
        }
    }

    private func advance(at now: Double) {
        guard var current = run else { return }
        if current.finding {
            stopFinding()
            current.finding = false
        }
        cues = []
        current.index += 1
        if current.index < current.parts.count {
            current.starts.append(now)
            run = current
            beginPart(at: now)
        } else {
            current.walkBackAt = now
            run = current
            walkBack(saying: "That's everything. Walk back to the phone, and stop it when you get there.")
        }
    }



    func remoteNext(at now: Double) -> Bool {
        guard let current = run, current.walkBackAt == nil else { return false }
        if current.finding {
            goAnyway()
            return true
        }
        advance(at: now)
        return true
    }


    func finishOneTake() -> OneTakeRun? {
        let finished = run
        run = nil
        return finished
    }




    func liveSteps(now: Double) -> [GuideStep]? {
        guard let current = run else { return nil }
        var steps: [GuideStep] = []
        var clock = now
        for index in current.parts.indices {
            let text = current.parts[index].text(move: current.move)
            if index < current.starts.count {
                let start = current.starts[index]
                let end: Double
                if index + 1 < current.starts.count {
                    end = current.starts[index + 1]
                } else if let walkBack = current.walkBackAt {
                    end = walkBack
                } else if current.finding {
                    end = max(now, start) + 5 + current.lengths[index]
                } else {
                    end = current.clock + current.lengths[index]
                }
                steps.append(GuideStep(start: start, end: end, text: text))
                clock = end
            } else {
                steps.append(GuideStep(start: clock, end: clock + current.lengths[index], text: text))
                clock += current.lengths[index]
            }
        }
        steps.append(GuideStep(start: current.walkBackAt ?? clock, end: nil, text: OneTakePart.walkBackText))
        return steps
    }






    func startFinding(move: MatchMove, zooms: Bool, hold: PhoneHold, found: @escaping (Double?) -> Void) {
        guard let camera else { return }
        finding = Finding(target: MatchCutStore.size(for: move), zooms: zooms, found: found)
        finder.setUp(hold: hold, upperBodyOnly: move.measuresUpperBody)
        finder.onMeasure = { [weak self] height in
            self?.measured(height)
        }
        camera.setPersonFinder(finder)
        camera.setTorch(true)
    }




    func startFraming(size: Double, hold: PhoneHold, found: @escaping (Double?) -> Void) {
        guard let camera else { return }
        finding = Finding(target: size, zooms: true, found: found)
        finder.setUp(hold: hold, upperBodyOnly: false)
        finder.onMeasure = { [weak self] height in
            self?.measured(height)
        }
        camera.setPersonFinder(finder)
        camera.setTorch(true)
    }

    func stopFinding() {
        guard finding != nil else { return }
        finding = nil
        finder.onMeasure = nil
        camera?.setPersonFinder(nil)
        camera?.setTorch(false)
    }


    func goAnyway() {
        guard let current = finding else { return }
        let size = current.readings.last
        stopFinding()
        current.found(size)
    }

    private func measured(_ height: Double?) {
        guard var current = finding, let camera else { return }
        let now = CACurrentMediaTime()
        guard now >= current.settleUntil else { return }
        guard let height, height > 0.03 else {
            current.readings = []
            hint("Stand in the middle, facing the phone.", in: &current, at: now)
            finding = current
            return
        }
        current.readings.append(height)
        if current.readings.count > 3 {
            current.readings.removeFirst()
        }
        let average = current.readings.reduce(0, +) / Double(current.readings.count)
        let spread = (current.readings.max() ?? 0) - (current.readings.min() ?? 0)
        let still = current.readings.count == 3 && spread <= 0.06 * average
        if let target = current.target {
            let ratio = target / height
            WatchLink.shared.update(["size": height / target])
            if abs(ratio - 1) <= 0.07 {
                if still {
                    finish(current, size: target)
                    return
                }
            } else if current.zooms {
                let zoom = camera.displayZoom
                let wanted = zoom * ratio
                let reachable = min(max(wanted, camera.zoomLimits.lowerBound), min(camera.zoomLimits.upperBound, 10))
                if abs(reachable - zoom) / zoom > 0.02 {
                    camera.rampZoom(toDisplay: reachable)
                    current.readings = []
                    current.settleUntil = now + 0.4 + abs(log2(reachable / zoom)) / 4
                } else {

                    hint(wanted < zoom ? "Step back a little." : "Come a little closer.", in: &current, at: now)
                }
            } else {
                hint(ratio > 1 ? "Come a little closer." : "Step back a little.", in: &current, at: now)
            }
        } else if still {

            finish(current, size: average)
            return
        }
        finding = current
    }

    private func finish(_ current: Finding, size: Double?) {
        WatchLink.shared.update(["hint": nil, "size": 1.0])
        stopFinding()
        current.found(size)
    }

    private func hint(_ words: String, in current: inout Finding, at now: CFTimeInterval) {

        WatchLink.shared.update(["hint": words])
        guard now - current.lastHint > 6 else { return }
        current.lastHint = now
        voice.say(words)
    }
}
