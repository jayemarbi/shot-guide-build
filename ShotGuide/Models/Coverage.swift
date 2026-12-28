import Foundation










enum ShotTier: String, Codable {

    case core

    case fullDay

    case extra


    var label: String? {
        switch self {
        case .core: return nil
        case .fullDay: return "full day"
        case .extra: return "extra"
        }
    }
}



struct CoverageRole: Hashable, Identifiable {
    let id: String
    let title: String
    let purpose: String

    var inShot: Bool? = nil

    var isOptional: Bool = false


    var isSubstitute: Bool = false
}

extension ShotType {


    var roles: [CoverageRole] {
        switch self {
        case .wide:
            return [
                CoverageRole(id: "establishing", title: "Establishing",
                             purpose: "A clean, cinematic view that shows the place, its scale and atmosphere, with no one in it.",
                             inShot: false),
                CoverageRole(id: "human-scale", title: "Me in the view",
                             purpose: "You, or the two of you, small in the big view: walking, standing, looking out or doing "
                                + "something natural.",
                             inShot: true),
                CoverageRole(id: "alternative", title: "Another angle",
                             purpose: "A clearly different shot of the place: a new viewpoint, height, side or lens, or a scene "
                                + "that's changing.",
                             inShot: false),
                CoverageRole(id: "vertical-hero", title: "Vertical hero",
                             purpose: "An upright, full-screen version of the best view, for reels that play full screen.",
                             inShot: false, isOptional: true),
                CoverageRole(id: "at-night", title: "At night",
                             purpose: "Where you're staying after dark, from outside: glowing windows, a lit tent, the van under "
                                + "the stars.", inShot: false, isOptional: true)
            ]
        case .bRoll:
            return [
                CoverageRole(id: "atmosphere", title: "Atmosphere",
                             purpose: "Light, weather and mood: mist, clouds, sun through the trees, rain on water.", inShot: false),
                CoverageRole(id: "people", title: "People",
                             purpose: "Someone doing something: walkers, a guide, a market, people at the lookout. Small or from "
                                + "behind is fine.", inShot: false),
                CoverageRole(id: "movement", title: "Movement",
                             purpose: "Something moving through the frame: traffic, flags, waves, birds, a train.", inShot: false),
                CoverageRole(id: "local", title: "Local character",
                             purpose: "What makes this place this place: signs, landmarks, buildings, local things.", inShot: false),
                CoverageRole(id: "lens-angle", title: "New lens or angle",
                             purpose: "A contrasting look: the 5x on something far away, or very low, very high or through "
                                + "something.", inShot: false),
                CoverageRole(id: "transition", title: "Transition",
                             purpose: "A shot that moves the edit on: walking past something close to the lens, a door, a pan "
                                + "away, a passing car.", inShot: false),
                CoverageRole(id: "nature", title: "Nature",
                             purpose: "Swap in when the place is missing one of the others: plants, animals or water, something "
                                + "alive in the scene.", inShot: false, isSubstitute: true),
                CoverageRole(id: "into-light", title: "Into the light",
                             purpose: "Swap in when the place is missing one of the others: face the sun for flare, glowing "
                                + "edges or silhouettes.", inShot: false, isSubstitute: true)
            ]
        case .detail:
            return [
                CoverageRole(id: "texture", title: "Texture",
                             purpose: "Rock, bark, sand, ice, the surface of the water.", inShot: false),
                CoverageRole(id: "object", title: "Object",
                             purpose: "A sign, a map, a ticket, your gear, a cup of coffee.", inShot: false),
                CoverageRole(id: "hands", title: "Hands",
                             purpose: "Your hand touching something: rock, water, a rail, a leaf.", inShot: false),
                CoverageRole(id: "foreground", title: "Foreground",
                             purpose: "Something close and sharp with the view soft behind it: flowers, a fence, leaves.",
                             inShot: false),
                CoverageRole(id: "only-here", title: "Only here",
                             purpose: "A small detail you'd only find here.", inShot: false),
                CoverageRole(id: "nature", title: "Nature",
                             purpose: "Swap in when the place is missing one of the others: a leaf, a flower, drops of water, "
                                + "an insect.", inShot: false, isSubstitute: true)
            ]
        case .pov:
            return [
                CoverageRole(id: "approach", title: "Approach",
                             purpose: "Heading towards something: the track ahead, the path to the view, the walk up to the door.",
                             inShot: false),
                CoverageRole(id: "through", title: "Moving through",
                             purpose: "Being in the place: through the forest, the market or along the water, looking around "
                                + "as you go.", inShot: false),

                CoverageRole(id: "mounted", title: "Mounted",
                             purpose: "What it's like doing it: on a chest or neck mount, hands free, for a jet boat, a bike or "
                                + "a paddle.", inShot: false, isOptional: true),
                CoverageRole(id: "from-bed", title: "From bed",
                             purpose: "Waking up to the view: from the pillow, out the window or the open door.", inShot: false,
                             isOptional: true)
            ]
        case .reveal:

            return [
                CoverageRole(id: "auto-zoom", title: "Auto zoom",
                             purpose: "From wide to the focal point, with the app doing the zoom.", inShot: false),
                CoverageRole(id: "walk-reveal", title: "Walk reveal",
                             purpose: "Walk or rise from behind something until the view opens up.", inShot: false),
                CoverageRole(id: "tilt-up", title: "Tilt up",
                             purpose: "From the water or the ground up to the view.", inShot: false)
            ]
        case .walkaway:
            return [
                CoverageRole(id: "into-view", title: "Into the view",
                             purpose: "Walking away from the lens into the view until you're small against it.", inShot: true),
                CoverageRole(id: "new-spot", title: "New spot or action",
                             purpose: "A second walk somewhere different, or with a new action: look back over your shoulder, "
                                + "take your partner's hand, stop at the edge.", inShot: true)
            ]
        case .moment:
            return [
                CoverageRole(id: "with-place", title: "With the place",
                             purpose: "Enjoying the place itself: touching the water, lying in the grass, taking in the view, "
                                + "exploring.", inShot: true),
                CoverageRole(id: "together", title: "Together",
                             purpose: "A real moment with your partner: laughing, a kiss, walking hand in hand, a spin. On your "
                                + "own, a real reaction.", inShot: true)
            ]
        case .onTheWay:

            return [
                CoverageRole(id: "getting-going", title: "Getting going",
                             purpose: "The start of the trip: bags going in, the airport, boarding, the first coffee.",
                             inShot: false),
                CoverageRole(id: "window", title: "Window",
                             purpose: "The world sliding past the glass of a plane, a train, a bus or the car.", inShot: false),
                CoverageRole(id: "road-ahead", title: "Road ahead",
                             purpose: "Where you're heading: the road through the windscreen, the track, the water over the bow.",
                             inShot: false),
                CoverageRole(id: "pulling-in", title: "Pulling in",
                             purpose: "Arriving: the welcome sign, the car park, the trailhead, the first sight of the place.",
                             inShot: false)
            ]
        case .slomo:

            return [
                CoverageRole(id: "water", title: "Water and motion",
                             purpose: "Water, waves, spray or snow, slowed right down.", inShot: false),
                CoverageRole(id: "you", title: "You in it",
                             purpose: "A jump, a splash or a hair flick, slowed right down.", inShot: true, isOptional: true)
            ]


        case .reaction:
            return [
                CoverageRole(id: "before", title: "Before",
                             purpose: "Your face just before it starts: the nerves, the excitement.", inShot: true,
                             isOptional: true),
                CoverageRole(id: "during", title: "During",
                             purpose: "Your face while it's happening, the action behind you.", inShot: true, isOptional: true),
                CoverageRole(id: "after", title: "Straight after",
                             purpose: "Your face the moment it's over, before it wears off.", inShot: true, isOptional: true)
            ]
        case .food:
            return [
                CoverageRole(id: "making", title: "Being made",
                             purpose: "The hands at work: the pour, the sizzle, the plating.", inShot: false, isOptional: true),
                CoverageRole(id: "close", title: "Close and slow",
                             purpose: "The dish on its own, close and slow, in window light.", inShot: false, isOptional: true),
                CoverageRole(id: "first-bite", title: "First bite",
                             purpose: "Close on the first bite: the fork or the hand coming in.", inShot: false,
                             isOptional: true),
                CoverageRole(id: "all-gone", title: "All gone",
                             purpose: "The empty plate: the end of it.", inShot: false, isOptional: true)
            ]
        case .wildlife:
            return [
                CoverageRole(id: "sighting", title: "First sighting",
                             purpose: "The moment it appears, rolling straight away.", inShot: false, isOptional: true),
                CoverageRole(id: "close", title: "Up close",
                             purpose: "Close on the 5x, braced on the rail or the tripod.", inShot: false, isOptional: true),
                CoverageRole(id: "action", title: "Doing something",
                             purpose: "A breach, a feed, a jump: the moment it does something.", inShot: false,
                             isOptional: true)
            ]
        case .timelapse:
            return [
                CoverageRole(id: "pitching", title: "Pitching up",
                             purpose: "The tent going up, sped up, with the campsite around it.", inShot: true, isOptional: true)
            ]
        case .fromOutside:
            return [
                CoverageRole(id: "another", title: "Another go",
                             purpose: "Someone else having their go, so viewers see what it looks like.", inShot: false),
                CoverageRole(id: "yours", title: "Your go",
                             purpose: "You having your go, filmed from outside for you.", inShot: true)
            ]
        default:
            return []
        }
    }



    func roles(for type: TripType) -> [CoverageRole] {
        let counted = type.countsOptionalRoles(of: self)
        guard !counted.isEmpty else { return roles }
        return roles.map { role in
            var role = role
            if counted.contains(role.id) {
                role.isOptional = false
            }
            return role
        }
    }


    var rolesAreVariants: Bool { self == .reveal }

    func role(withID id: String) -> CoverageRole? {
        roles.first { $0.id == id }
    }



    var tier: ShotTier {
        switch self {
        case .wide, .bRoll, .detail, .pov, .reveal, .walkaway, .moment, .ambient:
            return .core
        case .reaction, .tele, .slomo:
            return .fullDay
        default:
            return .extra
        }
    }


    var lightDayTakes: Int {
        switch self {
        case .bRoll: return 3
        case .wide, .detail: return 2
        case .pov, .reveal, .moment: return 1
        default: return 0
        }
    }



    func nextRole(after current: String?, open: Set<String>, type: TripType) -> CoverageRole? {
        let roles = self.roles(for: type)
        let usual = roles.filter { !$0.isOptional && !$0.isSubstitute }
        let start = current.flatMap { id in usual.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0
        let rotated = Array(usual[min(start, usual.count)...]) + Array(usual[..<min(start, usual.count)])
        if let next = rotated.first(where: { open.contains($0.id) }) {
            return next
        }
        return roles.first { $0.isSubstitute && open.contains($0.id) }
    }
}



extension Clip {



    var roleID: String? {
        guard let type = shotType else { return nil }
        let ids = type.roles.map { $0.id }
        if let role {
            return ids.contains(role) ? role : nil
        }
        guard !isAdded else { return nil }
        switch type {
        case .reveal:
            guard let variant, let index = type.variants.firstIndex(of: variant), index < ids.count else { return nil }
            return ids[index]
        case .walkaway:
            return take % 2 == 0 ? "new-spot" : "into-view"
        case .wide:
            if inShot {
                return "human-scale"
            }
            return take % 2 == 0 ? "alternative" : "establishing"
        case .slomo:
            return inShot ? "you" : "water"
        default:
            return nil
        }
    }



    var stoppedShort: Bool {
        guard !isAdded, !isPhoto else { return false }

        let ran = untrimmedSeconds ?? durationSeconds
        if let plannedLength, plannedLength > 0 {
            return ran < plannedLength * 0.6
        }
        return ran < 3
    }


    var technicallyAcceptable: Bool {
        checkPassed != false && !stoppedShort
    }



    var countsAsCoverage: Bool {

        usable != false && recovered != true
    }
}


enum CoverageStatus: String {

    case counts

    case extra

    case rejected
}


struct SlotCoverage {
    struct RoleLine: Identifiable {
        let role: CoverageRole

        let usable: Int

        let fillsTarget: Bool

        let notToday: Bool

        var id: String { role.id }
        var covered: Bool { usable > 0 }
    }


    let target: Int

    let done: Int

    let roles: [RoleLine]

    let unsorted: Int
    let statuses: [UUID: CoverageStatus]

    let notToday: Bool

    let filmed: Int

    var complete: Bool { done >= target }


    var extras: Int {
        statuses.values.filter { $0 == .extra }.count
    }


    var openRoleIDs: Set<String> {
        guard !complete else { return [] }
        return Set(roles.filter { !$0.role.isOptional && !$0.covered && !$0.notToday }.map { $0.role.id })
    }


    var openOptionalRoles: [CoverageRole] {
        roles.filter { $0.role.isOptional && !$0.covered }.map { $0.role }
    }

    func line(for roleID: String) -> RoleLine? {
        roles.first { $0.role.id == roleID }
    }
}



enum CoverageLevel: Int, CaseIterable, Identifiable {
    case light
    case everyday
    case full

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .light: return "Light day"
        case .everyday: return "Everyday"
        case .full: return "Full day"
        }
    }
}

extension ShotSlot {


    func goal(_ level: CoverageLevel, type: TripType, target: Int) -> Int {
        switch tier(for: type) {
        case .core:
            return level == .light ? min(lightDayTarget(for: type), target) : target
        case .fullDay:
            return level == .full ? target : 0
        case .extra:
            return 0
        }
    }


    var key: String {
        shot.rawValue + (half.map { "-\($0)" } ?? "")
    }


    func key(role: String) -> String {
        key + "." + role
    }
}


struct DayCoverage {
    var doneByLevel: [CoverageLevel: Int] = [:]
    var targetByLevel: [CoverageLevel: Int] = [:]

    func done(_ level: CoverageLevel) -> Int { doneByLevel[level] ?? 0 }
    func target(_ level: CoverageLevel) -> Int { targetByLevel[level] ?? 0 }
    func complete(_ level: CoverageLevel) -> Bool { done(level) >= target(level) }
}

extension Trip {



    func coverage(for slot: ShotSlot, day number: Int) -> SlotCoverage {
        let tripDay = day(number)
        let type = tripDay.type
        let away = Set(tripDay.notToday ?? [])
        var target = slot.target(for: type)

        var takes = allTakes.filter { $0.shot == slot.shot.rawValue && $0.dayNumber == number }
        if let name = slot.variantName {
            takes = takes.filter { $0.variant == name }
        }
        takes.sort { $0.recordedAt < $1.recordedAt }

        var statuses: [UUID: CoverageStatus] = [:]
        for take in takes where !take.countsAsCoverage {
            statuses[take.id] = .rejected
        }
        let usable = takes.filter { $0.countsAsCoverage }

        let roles = slot.half == nil && !slot.shot.hasPlainVersion ? slot.shot.roles(for: type) : []
        var done = 0
        var lines: [SlotCoverage.RoleLine] = []
        var unsortedCount = 0
        var rowAway = false

        if roles.isEmpty {
            if usable.isEmpty && away.contains(slot.key) {
                rowAway = true
                target = 0
            }
            for take in usable {
                if done < target {
                    statuses[take.id] = .counts
                    done += 1
                } else {
                    statuses[take.id] = .extra
                }
            }
        } else {
            var byRole: [String: [Clip]] = [:]
            var unsorted: [Clip] = []
            for take in usable {
                if let id = take.roleID {
                    byRole[id, default: []].append(take)
                } else {
                    unsorted.append(take)
                }
            }
            let counted = roles.filter { !$0.isOptional && !$0.isSubstitute }

            let awayRoles = Set(roles.filter { byRole[$0.id] == nil && away.contains(slot.key(role: $0.id)) }.map { $0.id })
            let countedAway = counted.filter { awayRoles.contains($0.id) }.count
            let spare = max(0, counted.count - target)
            target = max(0, target - max(0, countedAway - spare))


            var filling: Set<String> = []
            for role in counted + roles.filter({ $0.isSubstitute }) where done < target {
                if let take = byRole[role.id]?.first {
                    statuses[take.id] = .counts
                    done += 1
                    filling.insert(role.id)
                }
            }
            for take in unsorted where done < target {
                statuses[take.id] = .counts
                done += 1
                unsortedCount += 1
            }
            for take in usable where statuses[take.id] == nil {
                statuses[take.id] = .extra
            }
            for role in roles {
                lines.append(SlotCoverage.RoleLine(role: role, usable: byRole[role.id]?.count ?? 0,
                                                   fillsTarget: filling.contains(role.id),
                                                   notToday: awayRoles.contains(role.id)))
            }
        }
        return SlotCoverage(target: target, done: done, roles: lines, unsorted: unsortedCount, statuses: statuses,
                            notToday: rowAway, filmed: takes.count)
    }



    func dayCoverage(_ number: Int) -> DayCoverage {
        let type = day(number).type
        var result = DayCoverage()
        for slot in TripPhase.allSlots where slot.tier(for: type) != .extra {
            let coverage = self.coverage(for: slot, day: number)
            for level in CoverageLevel.allCases {
                let goal = slot.goal(level, type: type, target: coverage.target)
                result.doneByLevel[level, default: 0] += min(coverage.done, goal)
                result.targetByLevel[level, default: 0] += goal
            }
        }
        return result
    }


    func progress(of part: TripPhase, day number: Int) -> (done: Int, target: Int) {
        let type = day(number).type
        var done = 0
        var target = 0
        for slot in part.slots where slot.tier(for: type) != .extra {
            let coverage = self.coverage(for: slot, day: number)
            done += min(coverage.done, coverage.target)
            target += coverage.target
        }
        return (done, target)
    }
}






struct ClipSpot: Identifiable {
    let number: Int
    let clips: [Clip]

    var id: Int { number }



    var name: String? {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for name in clips.compactMap({ $0.displayName }) {
            if counts[name] == nil {
                order.append(name)
            }
            counts[name, default: 0] += 1
        }

        return order.max { (counts[$0] ?? 0) < (counts[$1] ?? 0) }
    }
}

extension Trip {


    static let spotDistance: Double = 250
    static let spotGap: TimeInterval = 20 * 60


    static func distanceMetres(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let radius = 6_371_000.0
        let phi1 = lat1 * Double.pi / 180
        let phi2 = lat2 * Double.pi / 180
        let dPhi = (lat2 - lat1) * Double.pi / 180
        let dLambda = (lon2 - lon1) * Double.pi / 180
        let a = sin(dPhi / 2) * sin(dPhi / 2) + cos(phi1) * cos(phi2) * sin(dLambda / 2) * sin(dLambda / 2)
        return 2 * radius * atan2(a.squareRoot(), (1 - a).squareRoot())
    }


    func spots(onDay number: Int) -> [ClipSpot] {
        let dayClips = clips(onDay: number).sorted { $0.recordedAt < $1.recordedAt }
        var result: [ClipSpot] = []
        var current: [Clip] = []


        var anchor: Clip? = nil
        for clip in dayClips {
            if let last = current.last {
                let startsNew: Bool
                if let anchor, let lat1 = anchor.latitude, let lon1 = anchor.longitude,
                   let lat2 = clip.latitude, let lon2 = clip.longitude {
                    startsNew = Self.distanceMetres(lat1, lon1, lat2, lon2) > Self.spotDistance
                } else {
                    startsNew = clip.recordedAt.timeIntervalSince(last.recordedAt) > Self.spotGap
                }
                if startsNew {
                    result.append(ClipSpot(number: result.count + 1, clips: current))
                    current = []
                    anchor = nil
                }
            }
            current.append(clip)
            if anchor == nil, clip.latitude != nil, clip.longitude != nil {
                anchor = clip
            }
        }
        if !current.isEmpty {
            result.append(ClipSpot(number: result.count + 1, clips: current))
        }
        return result
    }
}




struct ClipCoverageInfo {
    var status: CoverageStatus? = nil

    var scene: Int? = nil
    var sceneName: String? = nil
}

extension Trip {

    func coverageByClip() -> [UUID: ClipCoverageInfo] {
        var result: [UUID: ClipCoverageInfo] = [:]
        for tripDay in allDays {
            for slot in TripPhase.allSlots {
                for (id, status) in coverage(for: slot, day: tripDay.number).statuses {
                    result[id, default: ClipCoverageInfo()].status = status
                }
            }
            for spot in spots(onDay: tripDay.number) {
                for clip in spot.clips {
                    result[clip.id, default: ClipCoverageInfo()].scene = spot.number
                    result[clip.id, default: ClipCoverageInfo()].sceneName = spot.name
                }
            }
        }
        return result
    }
}
