import Foundation





enum OneTakePart: String, CaseIterable, Codable, Identifiable {
    case emptyFrame
    case walkIn
    case inView
    case moment
    case matchCut
    case clones

    var id: String { rawValue }

    var title: String {
        switch self {
        case .emptyFrame: return "Empty frame"
        case .walkIn: return "Walk in"
        case .inView: return "In the view"
        case .moment: return "Your moment"
        case .matchCut: return "MATCH CUT move"
        case .clones: return "Clones"
        }
    }


    var shot: ShotType {
        switch self {
        case .emptyFrame, .inView: return .wide
        case .walkIn: return .walkaway
        case .moment: return .moment
        case .matchCut: return .matchCut
        case .clones: return .clone
        }
    }


    var defaultLength: Double {
        switch self {
        case .emptyFrame, .walkIn, .matchCut: return 30
        case .inView, .moment: return 60
        case .clones: return 150
        }
    }


    var inShot: Bool {
        self != .emptyFrame
    }



    var roleOrder: [String] {
        switch self {
        case .emptyFrame: return ["establishing", "alternative"]
        case .walkIn: return ["into-view", "new-spot"]
        case .inView: return ["human-scale", "alternative"]
        case .moment: return ["with-place"]
        case .matchCut, .clones: return []
        }
    }


    func text(move: MatchMove) -> String {
        switch self {
        case .emptyFrame:
            return "Empty frame: stay behind the phone, out of shot."
        case .walkIn:
            return "Walk in: past the phone and out into the view. Don't look back."
        case .inView:
            return "In the view: stop on a third line, small against it. Look out, take a few steps, sit, point something out."
        case .moment:
            return "Your moment: walk back about halfway. Touch the water, lie back in the grass, take in the view."
        case .matchCut:
            return "\(move.title): while the light's on, walk slowly towards the phone from further back and stop when it "
                + "goes off. Then 5 flashes, and do your move once."
        case .clones:
            return "Clones: something different at 3 or 4 spots, all about the same distance from the phone. In the last "
                + "30 seconds, walk out and leave it empty."
        }
    }


    func doing(move: MatchMove) -> String {
        let full = text(move: move)
        guard let colon = full.range(of: ": ") else { return full }
        let rest = full[colon.upperBound...]
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    static let walkBackText = "Walk back: to the phone, and stop it when you get there."


    static let lengthChoices: [Double] = [10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 420, 600]


    static let shots: [ShotType] = [.wide, .walkaway, .moment, .matchCut, .clone]



    static func filmedRanges(starts: [Double], walkBackAt: Double?, duration: Double) -> [(start: Double, end: Double)] {
        starts.indices.map { index -> (start: Double, end: Double) in
            let start = starts[index]
            let next = index + 1 < starts.count ? starts[index + 1] : (walkBackAt ?? duration)
            return (start: start, end: max(start, min(next, duration)))
        }
    }
}


struct OneTakeFill: Hashable {
    let part: OneTakePart
    let role: String?

    let adds: Bool


    var title: String {
        guard let role, let match = part.shot.role(withID: role) else { return part.shot.title }
        return "\(part.shot.title) · \(match.title)"
    }
}

extension Trip {


    func oneTakePlan(_ parts: [OneTakePart], day number: Int) -> [OneTakeFill] {
        var taken: Set<String> = []
        var result: [OneTakeFill] = []
        for part in parts {
            let slot = ShotSlot(shot: part.shot, half: nil)
            let coverage = self.coverage(for: slot, day: number)
            guard let firstRole = part.roleOrder.first else {
                let key = part.shot.rawValue
                result.append(OneTakeFill(part: part, role: nil, adds: !coverage.complete && !taken.contains(key)))
                taken.insert(key)
                continue
            }
            let covered = Set(coverage.roles.filter { $0.covered }.map { $0.role.id })
            let free = part.roleOrder.filter { !taken.contains(part.shot.rawValue + "." + $0) }
            let role = free.first(where: { !covered.contains($0) }) ?? free.first ?? firstRole
            taken.insert(part.shot.rawValue + "." + role)
            result.append(OneTakeFill(part: part, role: role, adds: coverage.openRoleIDs.contains(role)))
        }
        return result
    }
}


struct OneTakeSetup: Codable, Equatable {

    var leftOut: [String] = []

    var lengths: [String: Double] = [:]
    var move: Int = MatchMove.runAcross.rawValue

    func includes(_ part: OneTakePart) -> Bool {
        !leftOut.contains(part.rawValue)
    }

    func length(of part: OneTakePart) -> Double {
        lengths[part.rawValue] ?? part.defaultLength
    }

    var parts: [OneTakePart] {
        OneTakePart.allCases.filter { includes($0) }
    }

    var matchMove: MatchMove {
        let chosen = MatchMove(rawValue: move) ?? .runAcross
        return chosen.fitsOneTake ? chosen : .runAcross
    }


    var total: Double {
        parts.reduce(0) { $0 + length(of: $1) }
    }

    mutating func toggle(_ part: OneTakePart) {
        if includes(part) {

            guard parts.count > 1 else { return }
            leftOut.append(part.rawValue)
        } else {
            leftOut.removeAll { $0 == part.rawValue }
        }
    }


    func steps() -> [GuideStep] {
        var clock = 0.0
        var steps: [GuideStep] = []
        for part in parts {
            let length = self.length(of: part)
            steps.append(GuideStep(start: clock, end: clock + length, text: part.text(move: matchMove)))
            clock += length
        }
        steps.append(GuideStep(start: clock, end: nil, text: OneTakePart.walkBackText))
        return steps
    }

    private static let key = "oneTake.setup"

    static func load() -> OneTakeSetup {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(OneTakeSetup.self, from: data) else {
            var fresh = OneTakeSetup()
            fresh.move = MatchCutStore.lastMove.fitsOneTake ? MatchCutStore.lastMove.rawValue : MatchMove.runAcross.rawValue
            return fresh
        }
        return saved
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}


struct ClipPart: Codable, Hashable, Identifiable {
    var id: UUID = UUID()

    var part: String
    var shot: String
    var take: Int
    var role: String? = nil

    var variant: String? = nil
    var inShot: Bool

    var start: Double
    var end: Double

    var usable: Bool? = nil

    var title: String {
        OneTakePart(rawValue: part)?.title ?? shot
    }


    var takeTitle: String {
        let type = ShotType(rawValue: shot)
        let name = type?.title ?? shot
        if let role, let match = type?.role(withID: role) {
            return "\(name) · \(match.title)"
        }
        if let variant {
            return "\(name) · \(variant)"
        }
        return name
    }
}

extension TakeDirector.OneTakeRun {



    func clipParts(duration: Double, fills: [OneTakeFill], firstTake: (ShotType) -> Int) -> [ClipPart] {
        let reached = Array(parts.prefix(starts.count))
        let ranges = OneTakePart.filmedRanges(starts: starts, walkBackAt: walkBackAt, duration: duration)
        var nextTakes: [ShotType: Int] = [:]
        var result: [ClipPart] = []
        for (index, part) in reached.enumerated() where index < ranges.count {
            let range = ranges[index]
            guard range.end - range.start >= 0.5 else { continue }
            let take = nextTakes[part.shot] ?? firstTake(part.shot)
            nextTakes[part.shot] = take + 1
            let fill = fills.first { $0.part == part }
            result.append(ClipPart(part: part.rawValue, shot: part.shot.rawValue, take: take, role: fill?.role,
                                   variant: part == .matchCut ? move.title : nil, inShot: part.inShot,
                                   start: range.start, end: range.end))
        }
        return result
    }
}

extension Clip {
    var isOneTake: Bool {
        shot == ShotType.oneTake.rawValue
    }



    var takes: [Clip] {
        guard isOneTake else { return [self] }
        return [self] + (parts ?? []).map { partTake($0) }
    }


    func partTake(_ part: ClipPart) -> Clip {
        var take = self
        take.id = part.id
        take.shot = part.shot
        take.take = part.take
        take.variant = part.variant
        take.role = part.role
        take.recordedAt = recordedAt.addingTimeInterval(part.start)
        take.durationSeconds = max(0, part.end - part.start)

        take.plannedLength = nil
        take.inShot = part.inShot

        take.usable = part.usable ?? usable
        take.favourite = false
        let inside = (marks ?? []).filter { $0 >= part.start && $0 < part.end }.map { $0 - part.start }
        take.marks = inside.isEmpty ? nil : inside
        take.parts = nil
        take.partOf = id
        return take
    }
}

extension Trip {

    var allTakes: [Clip] {
        clips.flatMap { $0.takes }
    }
}
