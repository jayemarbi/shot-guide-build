import Foundation

struct Clip: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var fileName: String
    var shot: String
    var take: Int
    var variant: String?
    var recordedAt: Date
    var timeZoneID: String
    var durationSeconds: Double
    var latitude: Double?
    var longitude: Double?
    var light: String
    var lens: String
    var fps: Int
    var resolution: String
    var inShot: Bool
    var tags: [String]
    var favourite: Bool
    var notes: String

    var maskFileName: String? = nil

    var captionsFileName: String? = nil

    var transcript: String? = nil

    var marks: [Double]? = nil

    var name: String? = nil

    var day: Int? = nil


    var shake: Double? = nil
    var tilt: Double? = nil

    var check: String? = nil
    var checkPassed: Bool? = nil

    var zoom: Double? = nil

    var removedFromPhone: Bool? = nil

    var songName: String? = nil
    var songFile: String? = nil
    var songStart: Double? = nil


    var colourProfile: String? = nil

    var whiteBalance: WhiteBalance? = nil
    var iso: Int? = nil
    var shutter: Double? = nil


    var orientation: String? = nil


    var role: String? = nil


    var scene: Int? = nil


    var sceneConfirmed: Bool? = nil

    var plannedLength: Double? = nil

    var untrimmedSeconds: Double? = nil


    var usable: Bool? = nil

    var parts: [ClipPart]? = nil

    var partOf: UUID? = nil


    var about: String? = nil

    var stop: Int? = nil

    var idea: UUID? = nil
    var beat: UUID? = nil

    var theirs: Bool? = nil


    var look: String? = nil

    var creative: String? = nil


    var section: String? = nil

    var extra: Bool? = nil

    var shotLine: String? = nil

    var interrupted: Bool? = nil

    var recovered: Bool? = nil

    var sha256: String? = nil

    var checkedOn: [String]? = nil

    var aperture: Double? = nil


    var catalogID: String? = nil
    var variation: String? = nil
    var level: String? = nil
    var planItem: String? = nil
    var scriptID: String? = nil
    var shootPlace: String? = nil

    var shootTitle: String? = nil
    var quick: Bool? = nil

    var phone: String? = nil


    var thermal: String? = nil
    var battery: Int? = nil

    static let appleLog = "Apple Log"


    static let appleLog2 = "Apple Log 2"
    static let normalColour = "Normal"
    static let landscape = "Landscape"
    static let portrait = "Portrait"


    var orientationLabel: String? {
        guard let orientation else { return nil }
        if orientation == Clip.landscape || orientation == "Sideways" {
            return "landscape"
        }
        if orientation == Clip.portrait || orientation == "Upright" {
            return "portrait"
        }
        return nil
    }

    var shotType: ShotType? { ShotType(rawValue: shot) }

    var isLog: Bool { colourProfile == Clip.appleLog || colourProfile == Clip.appleLog2 }
    var isLog2: Bool { colourProfile == Clip.appleLog2 }


    var shutterText: String? {
        guard let shutter, shutter > 0 else { return nil }
        if shutter >= 1 {
            return String(format: "%.1fs", shutter)
        }
        return "1/\(Int((1 / shutter).rounded()))"
    }

    var dayNumber: Int { day ?? 1 }

    var isOnPhone: Bool { removedFromPhone != true }


    var displayName: String? {
        guard let name else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }


    var isAdded: Bool { lens.hasPrefix("Added") }

    var isPhoto: Bool {
        ["heic", "heif", "jpg", "jpeg", "png", "dng"].contains((fileName as NSString).pathExtension.lowercased())
    }


    var isAudio: Bool {
        ["m4a", "wav"].contains((fileName as NSString).pathExtension.lowercased())
    }
}



extension Clip {

    var canTrim: Bool {
        isOnPhone && !isPhoto && !isAudio
    }



    var trimLimits: (latestStart: Double?, earliestEnd: Double?) {
        guard let parts, let first = parts.min(by: { $0.start < $1.start }),
              let last = parts.max(by: { $0.end < $1.end }) else { return (nil, nil) }
        return (max(first.start, first.end - 3), min(last.end, last.start + 3))
    }




    mutating func applyTrim(from start: Double, length: Double) -> [String] {
        if untrimmedSeconds == nil {
            untrimmedSeconds = durationSeconds
        }
        durationSeconds = length
        if let marks {
            let kept = marks.filter { $0 >= start && $0 <= start + length }.map { $0 - start }
            self.marks = kept.isEmpty ? nil : kept
        }
        if let parts {
            let moved = parts.compactMap { part -> ClipPart? in
                var part = part
                part.start = max(0, part.start - start)
                part.end = min(length, part.end - start)
                return part.end > part.start ? part : nil
            }
            self.parts = moved.isEmpty ? nil : moved
        }
        if let songStart {
            self.songStart = songStart + start
        }
        let stale = [maskFileName, captionsFileName].compactMap { $0 }
        maskFileName = nil
        captionsFileName = nil
        transcript = nil
        return stale
    }
}



struct TripFacts: Codable, Hashable {
    var distance = ""
    var time = ""
    var elevation = ""
    var difficulty = ""

    var cost = ""
    var parking = ""
    var gettingThere = ""
    var bestTime = ""
    var tips = ""

    var bookings = ""
    var facilities = ""
    var weather = ""
    var crowds = ""
    var bestBit = ""
    var downsides = ""
    var looksLike = ""
    var lines = ""


    var limits = ""

    var bring = ""

    var included = ""

    var checkIn = ""


    var rating: Double? = nil

    var scores: [String: Int] = [:]

    var verdict = ""

    var costs: [CostItem] = []
    var links: [FactLink] = []

    init() {}


    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func string(_ key: CodingKeys) throws -> String {
            try container.decodeIfPresent(String.self, forKey: key) ?? ""
        }
        distance = try string(.distance)
        time = try string(.time)
        elevation = try string(.elevation)
        difficulty = try string(.difficulty)
        cost = try string(.cost)
        parking = try string(.parking)
        gettingThere = try string(.gettingThere)
        bestTime = try string(.bestTime)
        tips = try string(.tips)
        bookings = try string(.bookings)
        facilities = try string(.facilities)
        weather = try string(.weather)
        crowds = try string(.crowds)
        bestBit = try string(.bestBit)
        downsides = try string(.downsides)
        looksLike = try string(.looksLike)
        lines = try string(.lines)
        limits = try string(.limits)
        bring = try string(.bring)
        included = try string(.included)
        checkIn = try string(.checkIn)
        rating = try container.decodeIfPresent(Double.self, forKey: .rating)
        scores = try container.decodeIfPresent([String: Int].self, forKey: .scores) ?? [:]
        verdict = try string(.verdict)
        costs = try container.decodeIfPresent([CostItem].self, forKey: .costs) ?? []
        links = try container.decodeIfPresent([FactLink].self, forKey: .links) ?? []
    }


    static func score(_ rating: Double) -> String {
        rating == rating.rounded() ? String(Int(rating)) : String(format: "%.1f", rating)
    }


    private func labelled(withRating: Bool = true) -> [(String, String)] {
        let ratingText: String = withRating ? (rating.map { Self.score($0) + "/10" } ?? "") : ""
        let all: [(String, String)] = [("Distance", distance), ("Time", time), ("Elevation gain", elevation), ("Difficulty", difficulty),
         ("Entry cost", cost), ("Parking", parking), ("Getting there", gettingThere), ("Best time to go", bestTime),
         ("Bookings and permits", bookings), ("Who can do it", limits), ("What to wear and bring", bring),
         ("What's included", included), ("Check-in and check-out", checkIn), ("Facilities", facilities),
         ("Weather on the day", weather),
         ("How busy", crowds), ("Rating", ratingText), ("Best bit", bestBit),
         ("Downsides", downsides), ("Looks like", looksLike), ("Lines and ideas", lines), ("Tips", tips)]
        return all.map { ($0.0, $0.1.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.1.isEmpty }
    }


    var isEmpty: Bool {
        labelled().isEmpty && costs.isEmpty && links.isEmpty && scores.isEmpty
            && verdict.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    var summary: String {
        ([distance, time, difficulty, cost] + [rating.map { Self.score($0) + "/10" } ?? ""])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }



    var text: String {
        text(withRating: true)
    }

    func text(withRating: Bool) -> String {
        labelled(withRating: withRating).map { "\($0.0): \($0.1)" }.joined(separator: "\n")
    }
}

struct Trip: Codable, Identifiable, Hashable {
    var id: UUID = UUID()


    var place: String
    var fileCode: String
    var state: String
    var country: String
    var countryCode: String
    var continent: String
    var latitude: Double?
    var longitude: Double?
    var createdAt: Date

    var folderPath: String
    var clips: [Clip] = []

    var facts: TripFacts? = nil

    var placeFacts: [String: TripFacts]? = nil

    var days: [TripDay]? = nil

    var costPeople: Int? = nil

    var currencyCode: String? = nil

    var town: String? = nil

    var talkScript: String? = nil
    var voiceoverScript: String? = nil



    var category: OutingCategory? = nil

    var kind: String? = nil

    var detail: String? = nil

    var nights: Int? = nil

    var onTrip: UUID? = nil

    var addedStops: Int? = nil

    var driving: Bool? = nil

    var endedAt: Date? = nil

    var ideaText: String? = nil
    var beats: [IdeaBeat]? = nil
    var inspiredBy: String? = nil


    var creativeAmount: String? = nil
    var creativeSkipped: [String]? = nil


    var spots: [AddedSpot]? = nil

    var region: String? = nil

    var journeyMode: String? = nil
    var journeyFrom: String? = nil
    var journeyTo: String? = nil
    var journeyConditions: String? = nil

    var partOfIdea: UUID? = nil


    var completedAt: Date? = nil


    var gear: [String]? = nil


    var pinned: Bool? = nil


    var listVersion: Int? = nil

    var couple: Bool? = nil

    var passenger: Bool? = nil

    var quickStop: Bool? = nil

    var legs: [TravelLeg]? = nil

    var shoot: ShootPlan? = nil

    var quickDay: String? = nil


    var regionLine: String {
        [town ?? "", state, country].filter { !$0.isEmpty }.joined(separator: ", ")
    }


    func town(onDay number: Int) -> String? {
        let own = day(number).town?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !own.isEmpty {
            return own
        }
        let tripTown = town?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return tripTown.isEmpty ? nil : tripTown
    }


    func whereLine(day number: Int) -> String {
        [region ?? "", town(onDay: number) ?? "", state, country].filter { !$0.isEmpty }.joined(separator: " · ")
    }


    func script(for shot: ShotType) -> String? {
        let text = (shot == .voiceover ? voiceoverScript : talkScript)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text, !text.isEmpty else { return nil }
        return text
    }


    func dayFacts(_ number: Int) -> TripFacts? {
        let place = day(number).place
        if let saved = placeFacts?[place] {
            return saved
        }
        return place == allDays.first?.place ? facts : nil
    }

    var allDays: [TripDay] {
        if let days, !days.isEmpty {
            return days.sorted { $0.number < $1.number }
        }
        return [TripDay(number: 1, startedAt: createdAt, place: place, fileCode: fileCode, type: .general,
                        latitude: latitude, longitude: longitude)]
    }

    var lastDayNumber: Int {
        allDays.last?.number ?? 1
    }

    func day(_ number: Int) -> TripDay {
        let all = allDays
        return all.first { $0.number == number } ?? all[0]
    }

    func clips(onDay number: Int) -> [Clip] {
        clips.filter { $0.dayNumber == number }
    }

    func takeCount(of shot: ShotType, day number: Int) -> Int {
        allTakes.filter { $0.shot == shot.rawValue && $0.dayNumber == number }.count
    }


    func targetTotal(day number: Int) -> Int {
        dayCoverage(number).target(.everyday)
    }

    func doneTotal(day number: Int) -> Int {
        dayCoverage(number).done(.everyday)
    }

    var targetTotal: Int {
        allDays.reduce(0) { $0 + targetTotal(day: $1.number) }
    }

    var doneTotal: Int {
        allDays.reduce(0) { $0 + doneTotal(day: $1.number) }
    }


    var dateLine: String {
        let all = allDays
        guard all.count > 1, let first = all.first, let last = all.last else {
            let formatter = DateFormatter()
            formatter.dateStyle = .long
            formatter.timeStyle = .none
            return formatter.string(from: createdAt)
        }
        let formatter = DateIntervalFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter.string(from: first.startedAt, to: last.startedAt) + " · \(all.count) days"
    }
}
