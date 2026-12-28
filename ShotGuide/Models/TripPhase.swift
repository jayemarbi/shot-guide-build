import Foundation


struct ShotSlot: Identifiable, Hashable {
    let shot: ShotType


    let half: Int?

    var role: String? = nil

    var id: String { shot.rawValue + (half.map { "-\($0)" } ?? "") + (role.map { "." + $0 } ?? "") }

    var variantName: String? {
        guard let half, shot.variants.indices.contains(half) else { return nil }
        return shot.variants[half]
    }

    var title: String {
        guard let variantName else { return shot.title }
        return "\(shot.title) · \(variantName.uppercased())"
    }


    func target(for type: TripType) -> Int {
        half == nil ? type.target(for: shot) : 1
    }

    func counts(for type: TripType) -> Bool {
        type.counts(shot)
    }

    func tier(for type: TripType) -> ShotTier {
        type.tier(for: shot)
    }

    func lightDayTarget(for type: TripType) -> Int {
        half == nil ? type.lightDayTarget(for: shot) : 0
    }

    func summary(for type: TripType) -> String {
        half == nil ? type.summary(for: shot) : summary
    }

    var summary: String {
        switch (shot, half) {
        case (.whip, 0?): return "Whip away from the view to end this place"
        case (.whip, 1?): return "Whip in and land on the view to start here"
        case (.home, 0?): return "Packing, a last look out the window, the gate"
        case (.home, 1?): return "In bed at night, lit by your phone, back home"
        default: return shot.summary
        }
    }

    func takeCount(in trip: Trip, day: Int) -> Int {
        let takes = trip.allTakes.filter { $0.shot == shot.rawValue && $0.dayNumber == day }
        guard let variantName else { return takes.count }
        return takes.filter { $0.variant == variantName }.count
    }
}




struct ShotRow: Identifiable, Hashable {
    let shot: ShotType
    var half: Int? = nil
    var role: String? = nil

    var variant: Int? = nil

    var stop: Int? = nil

    var idea: UUID? = nil
    var beat: UUID? = nil


    var customLine: String? = nil

    var mountOverride: Mount? = nil

    var creative: String? = nil

    var section: String? = nil
    var extra: Bool? = nil

    var name: String? = nil


    var shotLine: String? = nil
    var tier: LineTier? = nil
    var ticksWith: [String]? = nil
    var fps: Int? = nil
    var lineSeconds: Double? = nil
    var setup: String? = nil

    var id: String {
        key + (variant.map { "~\($0)" } ?? "") + (creative.map { "*" + $0 } ?? "") + (extra == true ? "+" : "")
    }


    var plainID: String { plainKey + (variant.map { "~\($0)" } ?? "") }


    var key: String {

        (shotLine.map { "L." + $0 } ?? plainKey) + (stop.map { "@\($0)" } ?? "")
            + (beat.map { "#" + $0.uuidString } ?? "")
    }

    var plainKey: String {
        role.map { slot.key(role: $0) } ?? slot.key
    }


    var slot: ShotSlot { ShotSlot(shot: shot, half: half) }

    var roleInfo: CoverageRole? { role.flatMap { shot.role(withID: $0) } }


    var fixedVariant: Int? { half ?? variant }


    var title: String {
        if let name {
            return name
        }
        if let half, half < shot.variants.count {
            return "\(shot.title) · \(shot.variants[half].uppercased())"
        }
        if let roleInfo {
            return "\(shot.title) · \(roleInfo.title)"
        }
        if let variant, variant < shot.variants.count {
            return "\(shot.title) · \(shot.variants[variant])"
        }
        return shot.title
    }


    var shortTitle: String {
        name ?? roleInfo?.title ?? title
    }


    var inShot: Bool {
        roleInfo?.inShot ?? (shot.defaultGroup == .inShot)
    }


    var variantIndex: Int {
        if shot.rolesAreVariants, let role, let index = shot.roles.firstIndex(where: { $0.id == role }) {
            return index
        }
        return fixedVariant ?? 0
    }


    var plan: ShotPlan {
        var plan = shot.plan(take: 1, inShot: inShot, variant: variantIndex, role: shot.rolesAreVariants ? nil : role)

        if let fps {
            plan.fps = fps
        }
        return plan
    }

    var mount: Mount { mountOverride ?? plan.mount }

    var filming: Filming { plan.filming ?? shot.filming }


    var secondsPerTake: Double {

        if let lineSeconds {
            return lineSeconds * 2 + 50
        }
        let plan = self.plan
        let length: Double = plan.timelapseInterval != nil ? 600 : (plan.autoStop ?? plan.manualLength)
        let countdown = Double(plan.isInShot ? plan.countdown : 0)
        let setUp: Double
        switch mount {
        case .tripod: setUp = 75
        case .gimbal, .mounted: setUp = 45
        case .handheld: setUp = 30
        }
        return length + countdown + setUp
    }
}



struct RowGroup: Identifiable {
    let id: String
    let title: String

    let mount: Mount?
    let rows: [ShotRow]
}



enum TripPhase: String, CaseIterable, Identifiable {
    case onTheWay
    case arriving
    case firstLook
    case atTheSpot
    case leaving
    case bRoll
    case atHome

    var id: String { rawValue }


    static let dayParts: [TripPhase] = [.onTheWay, .arriving, .firstLook, .atTheSpot, .leaving]

    var title: String {
        switch self {
        case .onTheWay: return "On the way"
        case .arriving: return "Arriving"
        case .firstLook: return "First look"
        case .atTheSpot: return "At the spot"
        case .leaving: return "Leaving"
        case .bRoll: return "B-roll"
        case .atHome: return "At home"
        }
    }


    var intro: String {
        switch self {
        case .onTheWay:
            return "The trip there, all in your hand. Never film while you're the one driving."
        case .arriving:
            return "Walking in, before you've seen the view. On the gimbal, or in your hand without one."
        case .firstLook:
            return "Your first two minutes. Film REACTION before you've seen the view, then REVEAL."
        case .atTheSpot:
            return "You in the view. The handheld shots first, then put the tripod up once for the rest."
        case .leaving:
            return "As you go: whip away from the view, then walk into where you're staying."
        case .bRoll:
            return "The place without you. Grab these any time, all day. All handheld except TIMELAPSE."
        case .atHome:
            return "Before and after the trip."
        }
    }


    var rows: [ShotRow] {
        switch self {
        case .onTheWay:
            return ["getting-going", "window", "road-ahead", "pulling-in"].map { ShotRow(shot: .onTheWay, role: $0) }
        case .arriving:
            return [ShotRow(shot: .pov, role: "through"), ShotRow(shot: .pov, role: "approach"), ShotRow(shot: .follow)]
        case .firstLook:
            return [ShotRow(shot: .reaction), ShotRow(shot: .reveal, role: "walk-reveal"),
                    ShotRow(shot: .reveal, role: "tilt-up"), ShotRow(shot: .reveal, role: "auto-zoom")]
        case .atTheSpot:
            return [
                ShotRow(shot: .whip, half: 1),
                ShotRow(shot: .wide, role: "establishing"),
                ShotRow(shot: .wide, role: "alternative"),
                ShotRow(shot: .wide, role: "vertical-hero"),
                ShotRow(shot: .slomo, role: "water"),
                ShotRow(shot: .wide, role: "human-scale"),
                ShotRow(shot: .walkaway, role: "into-view"),
                ShotRow(shot: .walkaway, role: "new-spot"),
                ShotRow(shot: .tele),
                ShotRow(shot: .moment, role: "with-place"),
                ShotRow(shot: .moment, role: "together"),
                ShotRow(shot: .slomo, role: "you")
            ]
        case .leaving:
            return [ShotRow(shot: .whip, half: 0), ShotRow(shot: .stay)]
        case .bRoll:
            return bRollGroups.flatMap { $0.rows }
        case .atHome:
            return [ShotRow(shot: .home, half: 0), ShotRow(shot: .home, half: 1), ShotRow(shot: .talk, variant: 0),
                    ShotRow(shot: .voiceover)]
        }
    }


    var creative: [ShotRow] {
        switch self {
        case .atTheSpot:
            return [ShotRow(shot: .oneTake), ShotRow(shot: .matchCut), ShotRow(shot: .clone), ShotRow(shot: .orbit),
                    ShotRow(shot: .dance), ShotRow(shot: .silhouette), ShotRow(shot: .talk, variant: 1)]
        case .arriving:
            return [ShotRow(shot: .hyperlapse)]
        default:
            return []
        }
    }



    private var mountOrder: [Mount] {
        switch self {
        case .firstLook: return [.handheld, .gimbal, .tripod]
        case .arriving, .leaving: return [.handheld, .gimbal, .tripod]
        default: return [.handheld, .tripod, .gimbal]
        }
    }


    var groups: [RowGroup] {
        switch self {
        case .bRoll:
            return bRollGroups
        case .atHome:
            return [RowGroup(id: "home", title: "At home", mount: nil, rows: rows)]
        default:
            let all = rows
            return mountOrder.compactMap { mount in
                let matching = all.filter { $0.mount == mount }
                return matching.isEmpty ? nil : RowGroup(id: mount.title, title: mount.title, mount: mount, rows: matching)
            }
        }
    }


    private var bRollGroups: [RowGroup] {
        [
            RowGroup(id: "broll", title: "B-roll", mount: nil, rows: ShotType.bRoll.roles.map { ShotRow(shot: .bRoll, role: $0.id) }),
            RowGroup(id: "detail", title: "Detail", mount: nil, rows: ShotType.detail.roles.map { ShotRow(shot: .detail, role: $0.id) }),
            RowGroup(id: "sound", title: "Sound", mount: nil, rows: [ShotRow(shot: .ambient), ShotRow(shot: .sounds)]),
            RowGroup(id: "more", title: "More", mount: nil,
                     rows: [ShotRow(shot: .wildlife), ShotRow(shot: .food), ShotRow(shot: .reflection)]),
            RowGroup(id: "tripod", title: "On the tripod", mount: .tripod, rows: [ShotRow(shot: .timelapse)])
        ]
    }


    var allRows: [ShotRow] {
        rows + creative
    }


    var slots: [ShotSlot] {
        var result: [ShotSlot] = []
        for row in allRows where !result.contains(row.slot) {
            result.append(row.slot)
        }
        return result
    }

    static var allSlots: [ShotSlot] {
        var result: [ShotSlot] = []
        for part in allCases {
            for slot in part.slots where !result.contains(slot) {
                result.append(slot)
            }
        }
        return result
    }


    static var allRows: [ShotRow] {
        allCases.flatMap { $0.allRows }
    }
}

extension TripPhase {

    var buttonLine: String {
        switch self {
        case .firstLook:
            return "Film REACTION before you look"
        case .leaving:
            return "WHIP · OUT, then where you're staying"
        case .bRoll:
            return "The place without you, all day"
        case .atHome:
            return "Before and after the trip"
        default:
            let groups = self.groups
            var line: String
            if groups.count == 1, let group = groups.first, let mount = group.mount {
                let count = group.rows.count
                line = "\(count) \(count == 1 ? "shot" : "shots"), all \(mount == .handheld ? "in your hand" : mount.phrase)"
            } else {
                line = groups.enumerated().map { index, group in
                    "\(index == 0 ? group.title : group.title.lowercased()) \(group.rows.count)"
                }.joined(separator: " · ")
            }
            if creative.count == 1, let only = creative.first {
                line += ", plus " + only.title
            } else if !creative.isEmpty {
                line += " · creative"
            }
            return line
        }
    }
}


enum RowStatus: Equatable {

    case notToday

    case filmed(Int)

    case progress(done: Int, target: Int)

    case optional

    case swapIn

    case extra

    case spare


    var stillNeeded: Int {
        if case .progress(let done, let target) = self {
            return max(0, target - done)
        }
        return 0
    }
}

extension Trip {

    func takes(of row: ShotRow, day number: Int) -> [Clip] {
        allTakes.filter { take in
            guard take.shot == row.shot.rawValue, take.dayNumber == number, take.countsAsCoverage else { return false }
            if let half = row.half {
                return row.shot.variants.indices.contains(half) && take.variant == row.shot.variants[half]
            }
            if let role = row.role {
                return take.roleID == role
            }
            if let variant = row.variant {
                return row.shot.variants.indices.contains(variant) && take.variant == row.shot.variants[variant]
            }
            return true
        }
    }


    func status(of row: ShotRow, day number: Int) -> RowStatus {
        let type = day(number).type
        let filmed = takes(of: row, day: number).count
        guard row.slot.tier(for: type) != .extra else {
            return filmed > 0 ? .filmed(filmed) : .extra
        }
        let coverage = self.coverage(for: row.slot, day: number)
        if let role = row.role, let line = coverage.line(for: role) {
            if line.notToday {
                return .notToday
            }
            if line.covered {
                return .filmed(line.usable)
            }
            if line.role.isOptional {
                return .optional
            }
            if line.role.isSubstitute {
                return .swapIn
            }
            return coverage.complete ? .spare : .progress(done: 0, target: 1)
        }
        if coverage.notToday {
            return .notToday
        }
        return .progress(done: coverage.done, target: coverage.target)
    }


    func isNotToday(_ row: ShotRow, day number: Int) -> Bool {
        day(number).notToday?.contains(row.key) == true
    }



    func canSetAside(_ row: ShotRow, day number: Int) -> Bool {
        let type = day(number).type
        guard row.slot.tier(for: type) != .extra, takes(of: row, day: number).isEmpty else { return false }
        if let role = row.roleInfo {
            let usual = row.shot.roles(for: type).first { $0.id == role.id }
            return usual.map { !$0.isOptional && !$0.isSubstitute } ?? false
        }
        return true
    }



    func minutesLeft(in rows: [ShotRow], day number: Int) -> Int? {
        let type = day(number).type
        let counting = rows.filter { $0.slot.tier(for: type) != .extra }
        guard !counting.isEmpty else { return nil }
        var seconds = 0.0
        for row in counting {
            seconds += Double(status(of: row, day: number).stillNeeded) * row.secondsPerTake
        }
        return Int((seconds / 60).rounded(.up))
    }
}
