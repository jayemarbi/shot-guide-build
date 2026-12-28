import Foundation




struct CreativeShot: Codable, Identifiable, Hashable {
    let id: String

    let ref: String
    let title: String

    let row: String

    let kinds: [String]?

    let frame: Double?
    let what: String
    let how: [String]

    let edit: String?

    let still: String

    let saved: Date?

    let credit: String?

    var uses: [String]? = nil


    var spot: Spot? = nil

    struct Spot: Codable, Hashable {
        let x: Double
        let feet: Double
        let height: Double
    }


    func fits(_ shotRow: ShotRow) -> Bool {
        guard shotRow.idea == nil else { return false }
        if row.contains(".") {
            return shotRow.plainKey == row
        }
        return shotRow.shot.rawValue == row
    }


    func suits(kind: String?) -> Bool {
        guard let kinds, !kinds.isEmpty, let kind else { return true }
        return kinds.contains(kind)
    }


    var sourceLine: String {
        var pieces = ["From \(ref)"]
        if let saved {
            let days = Calendar.current.dateComponents([.day], from: saved, to: Date()).day ?? 0
            pieces.append(days <= 0 ? "saved today" : days == 1 ? "saved yesterday" : "saved \(days) days ago")
        }
        if let credit, !credit.isEmpty {
            pieces.append(credit)
        }
        return pieces.joined(separator: " · ")
    }
}

struct CreativePack: Codable {
    let version: Int
    let made: Date?
    let shots: [CreativeShot]
}


enum CreativeAmount: String, Codable, CaseIterable, Identifiable {
    case off
    case few
    case bigDay
    case all

    var id: String { rawValue }


    static let defaultKey = "creativeDefault"


    static var standard: CreativeAmount {
        UserDefaults.standard.string(forKey: defaultKey).flatMap { CreativeAmount(rawValue: $0) } ?? .bigDay
    }

    var title: String {
        switch self {
        case .off: return "Off"
        case .few: return "A few"
        case .bigDay: return "Big day"
        case .all: return "All of them"
        }
    }


    var perRow: Int {
        switch self {
        case .off: return 0
        case .few: return 1
        case .bigDay: return 3
        case .all: return 99
        }
    }

    var total: Int {
        switch self {
        case .off: return 0
        case .few: return 2
        case .bigDay: return 6
        case .all: return 999
        }
    }
}

extension Trip {
    var creativeChoice: CreativeAmount {
        creativeAmount.flatMap { CreativeAmount(rawValue: $0) } ?? CreativeAmount.standard
    }



    func creativePicks(from shots: [CreativeShot]) -> [String: [CreativeShot]] {
        guard category != .trip, category != .idea else { return [:] }
        let amount = creativeChoice
        let filmed = Set(clips.compactMap(\.creative))
        let skipped = Set(creativeSkipped ?? [])
        let rows = listRows.filter { !listIsAway($0) || listTakes(of: $0).contains { $0.creative != nil } }
        var picks: [String: [CreativeShot]] = [:]
        var count = 0
        for shot in shots where filmed.contains(shot.id)
            || (amount != .off && !skipped.contains(shot.id) && shot.suits(kind: kind)) {
            guard let row = rows.first(where: { shot.fits($0) }) else { continue }
            let isFilmed = filmed.contains(shot.id)
            if !isFilmed && (count >= amount.total || (picks[row.id]?.count ?? 0) >= amount.perRow) {
                continue
            }
            picks[row.id, default: []].append(shot)
            if !isFilmed {
                count += 1
            }
        }
        return picks
    }
}
