import Foundation




struct ShootRecord: Codable {
    static let fileName = "shoot.json"

    struct ClipNote: Codable {
        var file: String
        var catalogID: String?
        var variation: String?
        var level: String?
        var planItem: String?
        var scriptID: String?
        var place: String?
        var title: String?
        var quick: Bool?
    }

    var schema = "shot-guide-shoot"
    var schemaVersion = 1
    var shoot: ShootPlan?
    var quickDay: String?

    var clips: [String: ClipNote] = [:]

    init(_ trip: Trip) {
        shoot = trip.shoot
        quickDay = trip.quickDay
        for clip in trip.clips where clip.catalogID != nil || clip.planItem != nil || clip.quick == true {
            clips[clip.id.uuidString] = ClipNote(
                file: clip.fileName, catalogID: clip.catalogID, variation: clip.variation, level: clip.level,
                planItem: clip.planItem, scriptID: clip.scriptID, place: clip.shootPlace, title: clip.shootTitle, quick: clip.quick)
        }
    }


    static func write(_ trip: Trip, to folder: URL) throws {
        let record = ShootRecord(trip)
        guard record.shoot != nil || record.quickDay != nil || !record.clips.isEmpty else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(record).write(to: folder.appendingPathComponent(fileName), options: .atomic)
    }


    static func restore(_ trip: inout Trip, from folder: URL) {
        guard trip.shoot == nil, let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)),
              let record = try? JSONDecoder().decode(ShootRecord.self, from: data), record.schemaVersion == 1 else { return }
        trip.shoot = record.shoot
        trip.quickDay = trip.quickDay ?? record.quickDay
        for index in trip.clips.indices {
            guard let note = record.clips[trip.clips[index].id.uuidString], trip.clips[index].catalogID == nil,
                  trip.clips[index].planItem == nil, trip.clips[index].quick == nil else { continue }
            trip.clips[index].catalogID = note.catalogID
            trip.clips[index].variation = note.variation
            trip.clips[index].level = note.level
            trip.clips[index].planItem = note.planItem
            trip.clips[index].scriptID = note.scriptID
            trip.clips[index].shootPlace = note.place
            trip.clips[index].shootTitle = note.title
            trip.clips[index].quick = note.quick
        }
    }


    static func columns(_ clip: Clip, trip: Trip) -> [String] {
        let plan = trip.shoot
        let mode = clip.quick == true ? "quick" : clip.catalogID == nil && clip.planItem == nil ? "" : plan?.source ?? "library"
        let context = [plan?.context ?? "", plan?.sub ?? ""].filter { !$0.isEmpty }.joined(separator: "/")
        let item = plan?.source == "planned" ? clip.planItem ?? "" : ""
        return [clip.catalogID ?? "", clip.variation ?? "", mode, clip.level ?? "", context, plan?.projectID ?? "",
                plan?.storyID ?? "", plan?.briefID ?? "", item, clip.scriptID ?? "", clip.shootPlace ?? ""]
    }
}

extension Trip {

    var isShoot: Bool { shoot != nil || quickDay != nil }

    fileprivate var clipCount: String {
        clips.count == 1 ? "1 clip" : "\(clips.count) clips"
    }

    var shootProgressLine: String {
        guard let shoot, !shoot.items.isEmpty else { return clipCount }
        let filmed = filmedItems
        return "\(shoot.items.filter { filmed.contains($0.id) }.count) of \(shoot.items.count)"
    }


    var shootLine: String {
        let calendar = Calendar.current
        let day = calendar.isDateInToday(createdAt) ? "Today"
            : calendar.isDateInYesterday(createdAt) ? "Yesterday" : createdAt.formatted(date: .abbreviated, time: .omitted)
        return day + " · " + clipCount
    }


    var filmedItems: Set<String> {
        Set(clips.filter { $0.quick != true && $0.countsAsCoverage }.compactMap { $0.planItem })
    }

    var nextItem: ShootItem? {
        shoot?.next(filmed: filmedItems)
    }


    var essentialsFilmed: Bool {
        guard let shoot else { return false }
        let filmed = filmedItems

        let essentials = shoot.items.filter { $0.level == "essential" }
        let wanted = essentials.isEmpty ? shoot.items : essentials
        return !wanted.isEmpty && wanted.allSatisfy { filmed.contains($0.id) }
    }
}

extension TripStore {

    func activeShoot(at now: Date = Date()) -> Trip? {
        openShoots.first { now.timeIntervalSince($0.lastActivity) < 12 * 3600 }
    }


    var openShoots: [Trip] {
        trips.filter { $0.completedAt == nil && $0.quickDay == nil && $0.category != .idea }
            .sorted { $0.lastActivity > $1.lastActivity }
    }


    func recentShots(at now: Date = Date()) -> Set<String> {
        var out = Set<String>()
        for clip in trips.flatMap({ $0.clips }) where now.timeIntervalSince(clip.recordedAt) < 30 * 86400 {
            guard let id = clip.catalogID, clip.countsAsCoverage else { continue }
            out.insert(clip.variation.map { id + "+" + $0 } ?? id)
        }
        return out
    }



    func quickCaptureShoot(open: UUID?, near place: WhereFinder.Place? = nil, now: Date = Date()) throws -> Trip {
        if let open, let trip = trip(id: open), trip.completedAt == nil {
            return trip
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let day = formatter.string(from: now)
        if let today = trips.first(where: { $0.quickDay == day && $0.completedAt == nil }) {
            return today
        }
        let made = try createOuting(category: .spot, kind: "other", name: "Quick captures", state: place?.state ?? "",
                                    countryCode: place?.countryCode ?? "", continent: place?.continent ?? "",
                                    town: place?.town ?? "", latitude: nil, longitude: nil)
        update(made.id) { $0.quickDay = day }
        return trip(id: made.id) ?? made
    }


    func startShoot(name: String, plan: ShootPlan, near place: WhereFinder.Place?, latitude: Double?,
                    longitude: Double?) throws -> Trip {
        let travel = plan.context == nil || plan.context == "travel"
        let made = try createOuting(category: travel ? .spot : .experience, kind: "other", name: name,
                                    state: place?.state ?? "", countryCode: place?.countryCode ?? "",
                                    continent: place?.continent ?? "", town: place?.town ?? "", latitude: latitude,
                                    longitude: longitude,
                                    gear: plan.gear)
        update(made.id) { $0.shoot = plan }
        return trip(id: made.id) ?? made
    }

    func updateShoot(_ tripID: UUID, _ change: (inout ShootPlan) -> Void) {
        update(tripID) { trip in
            guard var plan = trip.shoot else { return }
            change(&plan)
            trip.shoot = plan
        }
    }
}
