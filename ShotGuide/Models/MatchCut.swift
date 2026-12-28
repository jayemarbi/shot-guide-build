import Foundation




enum MatchMove: Int, CaseIterable, Identifiable {
    case runAcross
    case leap
    case armsOut
    case spin
    case fallBack
    case snap
    case ridgeWalk

    var id: Int { rawValue }


    var title: String {
        switch self {
        case .runAcross: return "Run across"
        case .leap: return "Leap"
        case .armsOut: return "Arms out"
        case .spin: return "Spin"
        case .fallBack: return "Fall back"
        case .snap: return "Snap"
        case .ridgeWalk: return "Ridge walk"
        }
    }


    var summary: String {
        switch self {
        case .runAcross: return "Side-on, across the frame from one side to the other"
        case .leap: return "One big jump in the middle of the frame"
        case .armsOut: return "Back to the lens, arms rising out wide to the view"
        case .spin: return "One turn on the spot"
        case .fallBack: return "Falling backwards onto grass, sand or snow"
        case .snap: return "Close up, upright: snap your fingers"
        case .ridgeWalk: return "Tiny on the 5x, walking along a ridge or shoreline"
        }
    }


    var cut: String {
        switch self {
        case .runAcross: return "The edit cuts mid-stride, so one run carries on through every place."
        case .leap: return "The edit cuts at the top of the jump."
        case .armsOut: return "The edit cuts as your arms open."
        case .spin: return "The edit cuts when your back's to the lens."
        case .fallBack: return "The edit cuts mid-fall, so you land somewhere else."
        case .snap: return "The edit cuts on the snap."
        case .ridgeWalk: return "The edit changes the sky behind you every few steps."
        }
    }



    var fitsOneTake: Bool {
        self != .snap && self != .ridgeWalk
    }


    var measuresUpperBody: Bool {
        self == .snap
    }

    static func named(_ title: String?) -> MatchMove? {
        allCases.first { $0.title == title }
    }



    func places(in trips: [Trip]) -> Int {
        var seen = Set<String>()
        for trip in trips {
            let takes = trip.allTakes.filter {
                $0.shot == ShotType.matchCut.rawValue && $0.variant == title && $0.countsAsCoverage
            }
            guard !takes.isEmpty else { continue }
            var spotOf: [UUID: Int] = [:]
            for day in Set(takes.map { $0.dayNumber }) {
                for spot in trip.spots(onDay: day) {
                    for clip in spot.clips {
                        spotOf[clip.id] = spot.number
                    }
                }
            }
            for take in takes {

                let spot = spotOf[take.partOf ?? take.id] ?? spotOf[take.id]
                seen.insert("\(trip.id.uuidString)-\(take.dayNumber)-\(spot.map { String($0) } ?? "day")")
            }
        }
        return seen.count
    }
}



enum MatchCutStore {
    private static func sizeKey(_ move: MatchMove) -> String {
        "matchCut.size." + move.title
    }


    static func size(for move: MatchMove) -> Double? {
        let value = UserDefaults.standard.double(forKey: sizeKey(move))
        return value > 0 ? value : nil
    }

    static func setSize(_ size: Double?, for move: MatchMove) {
        if let size, size > 0 {
            UserDefaults.standard.set(size, forKey: sizeKey(move))
        } else {
            UserDefaults.standard.removeObject(forKey: sizeKey(move))
        }
    }


    static var lastMove: MatchMove {
        get { MatchMove(rawValue: UserDefaults.standard.integer(forKey: "matchCut.lastMove")) ?? .runAcross }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "matchCut.lastMove") }
    }
}
