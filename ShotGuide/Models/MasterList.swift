import Foundation










enum LineTier: String, Hashable {

    case core

    case shown

    case extra
}


enum TravelMode: String, Codable, CaseIterable, Identifiable {
    case car
    case train
    case plane
    case boat
    case foot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .car: return "Car"
        case .train: return "Train"
        case .plane: return "Plane"
        case .boat: return "Boat"
        case .foot: return "Walk"
        }
    }

    var symbol: String {
        switch self {
        case .car: return "car.fill"
        case .train: return "tram.fill"
        case .plane: return "airplane"
        case .boat: return "ferry.fill"
        case .foot: return "figure.walk"
        }
    }


    var byLine: String {
        self == .foot ? "on foot" : "by " + rawValue
    }


    init(_ journey: JourneyMode) {
        switch journey {
        case .plane: self = .plane
        case .train: self = .train
        case .boat: self = .boat
        case .car: self = .car
        }
    }
}



struct TravelLeg: Codable, Hashable {

    var spot: Int?
    var mode: String
    var passenger: Bool

    var travelMode: TravelMode { TravelMode(rawValue: mode) ?? .car }


    var driving: Bool { travelMode == .car && !passenger }
}


struct ListCard: Identifiable {
    let id: String

    let title: String

    let hint: String
    let rows: [ShotRow]
}


struct CreativeIdea: Identifiable, Hashable {
    let id: String
    let title: String
    let how: String
    let shot: ShotType
    var role: String? = nil

    var couple = false


    func row(stop: Int?) -> ShotRow {
        var row = ShotRow(shot: shot, role: role, customLine: how)
        row.name = title
        row.shotLine = id
        row.stop = stop
        row.section = "creative"
        return row
    }
}


struct LineChoice: Identifiable, Hashable {
    let line: String
    let title: String
    var symbol: String = ""

    var id: String { line }
}

enum MasterList {

    static let version = 1



    private static func line(_ id: String, _ name: String, _ shot: ShotType, _ role: String? = nil, how: String,
                             seconds: Double, fps: Int? = nil, half: Int? = nil, on mount: Mount? = nil,
                             tier: LineTier = .core, also: [String]? = nil) -> ShotRow {
        var row = ShotRow(shot: shot, half: half, role: role, customLine: how, mountOverride: mount)
        row.name = name
        row.shotLine = id
        row.tier = tier
        row.fps = fps
        row.lineSeconds = seconds
        row.ticksWith = also
        return row
    }


    private static func placed(_ rows: [ShotRow], stop: Int?, section: String, setup: String) -> [ShotRow] {
        rows.map { row in
            var copy = row
            copy.stop = stop
            copy.section = section
            copy.setup = setup
            return copy
        }
    }


    static func suffix(_ stop: Int?) -> String {
        stop.map { "@\($0)" } ?? ""
    }



    private struct Words {
        let firstLook: String
        let angle: String
        let enjoying: String
        let upClose: String
        let makesIt: String

        let sound: String
    }

    private static let words: [String: Words] = [
        "hike": Words(firstLook: "Where the track opens up", angle: "Looking up through the trees",
                      enjoying: "The best stretch of the track", upClose: "Boots on the trail",
                      makesIt: "The best view on the way", sound: "birds"),
        "falls": Words(firstLook: "The falls coming into view", angle: "Low by the water, looking up",
                       enjoying: "Behind the falls, or laughing in the spray", upClose: "Water around your feet",
                       makesIt: "The plunge pool", sound: "the falls"),
        "beach": Words(firstLook: "The sea coming into view", angle: "Over your shoulder at the waves",
                       enjoying: "Running into the water", upClose: "Feet in the wash",
                       makesIt: "Rock pools or the headland", sound: "the waves"),
        "lake": Words(firstLook: "The water through the trees", angle: "Side-on at the edge",
                      enjoying: "In or on the water", upClose: "Hand trailing in the water",
                      makesIt: "The reflection", sound: "the water"),
        "lookout": Words(firstLook: "Stepping up to the rail", angle: "Over your shoulder",
                         enjoying: "Arms out, taking it in", upClose: "Hand on the rail",
                         makesIt: "The best part of the view, zoomed", sound: "the wind"),
        "town": Words(firstLook: "Turning onto the main street", angle: "Side-on, walking past shops",
                      enjoying: "Trying something local", upClose: "Holding what you found",
                      makesIt: "The landmark", sound: "the street"),
        "snow": Words(firstLook: "The snow coming into view", angle: "Low, snow in front",
                      enjoying: "Sliding, or throwing snow", upClose: "Boots crunching in the snow",
                      makesIt: "The peaks, zoomed", sound: "the quiet"),
        "drive": Words(firstLook: "The best bend, parked", angle: "The car small on the road, somewhere safe",
                       enjoying: "The view rolling past, as a passenger", upClose: "The road ahead, as a passenger",
                       makesIt: "The pull-off view", sound: "the road"),
        "other": Words(firstLook: "It coming into view", angle: "Over your shoulder",
                       enjoying: "The activity, or something fun", upClose: "Up close, from inside it",
                       makesIt: "The thing people come for", sound: "the place"),
        "thrill": Words(firstLook: "The ride from the ground", angle: "From below, at the big moment",
                        enjoying: "On it, only where cameras are allowed", upClose: "Strapping in",
                        makesIt: "The biggest drop", sound: "the screams"),
        "scenic": Words(firstLook: "Boarding", angle: "Out of the window", enjoying: "The ride itself",
                        upClose: "Hand on the rail", makesIt: "The view only this gives",
                        sound: "the engine or the wind"),
        "active": Words(firstLook: "Gearing up", angle: "Side-on, from the edge", enjoying: "Doing it",
                        upClose: "Hands on the gear", makesIt: "The best moment of it", sound: "the activity"),
        "animals": Words(firstLook: "The first sighting", angle: "Their eye level, zoomed",
                         enjoying: "Watching them, feeding only where it's allowed",
                         upClose: "Zoomed in, never touching", makesIt: "The animal, zoomed", sound: "the animals"),
        "food": Words(firstLook: "The place from outside", angle: "The table from above",
                      enjoying: "The food stop set", upClose: "Holding the food", makesIt: "The dish they're known for",
                      sound: "the room"),
        "culture": Words(firstLook: "The entrance or the crowd", angle: "From the crowd's eye level",
                         enjoying: "Joining in", upClose: "Costumes, stalls, crafts", makesIt: "The main act",
                         sound: "the music or the crowd"),
        "unique": Words(firstLook: "Through the door, your real reaction", angle: "From the doorway, the whole room",
                        enjoying: "Settling in, the view from the bed", upClose: "The details that make it",
                        makesIt: "The view or feature it's known for", sound: "the quiet"),
        "relax": Words(firstLook: "The place to relax", angle: "From behind you, looking out", enjoying: "Settling in",
                       upClose: "Feet in the water", makesIt: "The setting", sound: "the quiet")
    ]

    private static func words(for kind: String?) -> Words {
        kind.flatMap { words[$0] } ?? words["other"]!
    }


    private static let waterKinds: Set<String> = ["falls", "beach", "lake"]


    private static func angle(_ kindAngle: String, index: Int) -> String {
        let all = [kindAngle, "Over your shoulder", "Side-on", "Facing you, closer", "Low, looking up",
                   "Framed by something in front", "A medium view of the place", "From inside it"]
        var options: [String] = []
        for option in all where !options.contains(option) {
            options.append(option)
        }
        return options[index % options.count]
    }





    static func walkIn(kind: String?, couple: Bool, quick: Bool, stop: Int?) -> [ListCard] {
        let asked: LineTier = quick ? .extra : .core
        let first = quick ? "First steps, or the way in"
            : (kind == "town" ? "Wandering in, through your eyes" : "Walking in, through your eyes")
        let rows = [
            line("W1", first, .pov, "approach", how: "Keep rolling as you go · 10 s", seconds: 10),
            line("W2", couple ? "Leading the way, hand in hand" : "You on the track", .walkaway, "into-view",
                 how: couple ? "Your partner films, following you · 6 s" : "Set the phone down, walk past or away · 6 s",
                 seconds: 6, tier: asked),
            line("W3", "The tricky bit, if there is one", .pov, "through",
                 how: "Stairs, rocks, the creek crossing · 5 s", seconds: 5, tier: asked),
            line("W4", "Feet on the track", .pov, "approach", how: "Phone low, your boots stepping past · 3 s",
                 seconds: 3, fps: 60, tier: .extra),
            line("W5", couple ? "How's it going, both of you?" : "How's it going?", .reaction,
                 how: "Front camera, only if it's real · 3 s", seconds: 3, tier: .extra),
            line("W6", "Past a leaf or rock to the view", .detail, "foreground", how: "Slide past it · 4 s",
                 seconds: 4, fps: 60, tier: .extra),
            line("W7", "How it really is", .bRoll, "people", how: "Mud, crowds, weather · 4 s", seconds: 4,
                 tier: .extra)
        ]
        return [ListCard(id: "walk" + suffix(stop), title: "Gimbal", hint: "Keep rolling as you go",
                         rows: placed(rows, stop: stop, section: "walkIn", setup: "walk"))]
    }





    static func place(kind: String?, couple: Bool, quick: Bool, stop: Int?, angleIndex: Int) -> [ListCard] {
        let w = words(for: kind)
        let asked: LineTier = quick ? .extra : .core
        let water = kind.map { waterKinds.contains($0) } ?? false
        func card(_ id: String, _ title: String, _ hint: String, _ section: String, _ rows: [ShotRow]) -> ListCard {
            ListCard(id: id + suffix(stop), title: title, hint: hint,
                     rows: placed(rows, stop: stop, section: section, setup: id))
        }
        return [
            card("firstLook", "First look", "Handheld", "spot", [
                line("S1", w.firstLook, .pov, "approach", how: "Keep rolling, sound on · 10 s", seconds: 10),
                line("S2", couple ? "Their reaction" : "Your reaction", .reaction,
                     how: "Only if it's real, now or later · 3 s", seconds: 3, tier: asked)
            ]),
            card("tripod", "Main tripod", "One spot, start each from your watch", "spot", [
                line("S3", kind == "town" ? "The view, no one close" : "The view, no one in it", .wide, "establishing",
                     how: "10 s", seconds: 10),
                line("S4+S5", couple ? "Walk in together, then stay, small in the view"
                        : "Walk in, then stay, small in the view", .wide, "human-scale",
                     how: "Keep rolling as you walk in, then 6 s", seconds: 14),
                line("S6", "Looking out", .moment, "with-place", how: "5 s", seconds: 5, tier: .extra),
                line("S7", couple ? "Sitting together" : "Sitting or lying back", .moment, "with-place", how: "6 s",
                     seconds: 6, tier: .extra),
                line("S8", couple ? "Enjoying it together" : "Enjoying it, facing the camera", .moment, "together",
                     how: "Laughing, walking towards it · 4 s", seconds: 4, tier: .extra),
                line("S9", "Your move", .slomo, "you", how: "The same one at every spot · 3 s", seconds: 3, fps: 60,
                     tier: .extra),
                line("S10", "Zoomed in, from here", .tele, how: "5 s", seconds: 5, tier: .extra)
            ]),
            card("angle", "Another angle", "Tripod", "spot", [
                line("S11", angle(w.angle, index: angleIndex), .wide, "alternative",
                     how: "Something the first spot couldn't show · 6 s", seconds: 6, tier: asked)
            ]),
            card("enjoying", "Enjoying it", "", "spot", [
                line("S12", w.enjoying, .moment, "with-place",
                     how: (couple ? "Sharing it together" : "The activity, or something fun") + " · 6 s", seconds: 6,
                     fps: 60, tier: asked, also: ["S13"]),
                line("S13", "Something fun", .moment, "together", how: "Anything that makes you laugh · 6 s",
                     seconds: 6, fps: 60, tier: .extra)
            ]),
            card("upClose", "Up close", "Handheld", "spot", [
                line("S14", w.upClose, .detail, "hands", how: "3 s", seconds: 3, fps: 60, tier: asked),
                line("S15", "Close-ups", .detail, "texture", how: "A few, 3 s each", seconds: 9, fps: water ? 60 : nil,
                     tier: asked),
                line("S16", w.makesIt, .detail, "only-here", how: "What makes this place · 6 s", seconds: 6,
                     tier: asked),
                line("S17", "How it really is", .bRoll, "people", how: "Crowds, conditions, the way in · 4 s",
                     seconds: 4, tier: .extra),
                line("S18", "Leaving: walking away", .walkaway, "new-spot", how: "6 s", seconds: 6, tier: .extra)
            ]),
            card("sound", "Sound", "", "sounds", [
                line("N1", "Stand still: 20 s of " + w.sound, .ambient, how: "Phone down, no talking", seconds: 20,
                     tier: asked),
                line("N2", "A sound up close", .sounds, how: "10 s", seconds: 10, tier: .extra)
            ])
        ]
    }



    static let quickChips: [LineChoice] = [
        LineChoice(line: "S2", title: "Your reaction"), LineChoice(line: "S11", title: "Another angle"),
        LineChoice(line: "S16", title: "What makes it"), LineChoice(line: "S12", title: "Enjoying it"),
        LineChoice(line: "N1", title: "Sound")
    ]





    static func travel(_ leg: TravelLeg) -> [ShotRow] {
        let mode = leg.travelMode
        let first: ShotRow
        switch mode {
        case .car where !leg.passenger:
            first = line("T1", "Dash timelapse", .timelapse, how: "Set it up before you drive · run it 10 min or more",
                         seconds: 8, on: .mounted)
        case .car:
            first = line("T1", "The view out the window", .onTheWay, "window", how: "5–8 s", seconds: 8)
        case .train:
            first = line("T1", "The view out the window, or the train pulling in", .onTheWay, "window",
                         how: "5–8 s", seconds: 8)
        case .plane:
            first = line("T1", "The window, or boarding", .onTheWay, "window", how: "5–8 s", seconds: 8)
        case .boat:
            first = line("T1", "The water passing, or leaving the dock", .onTheWay, "window", how: "5–8 s",
                         seconds: 8)
        case .foot:
            first = line("T1", "The street or path ahead", .pov, "approach", how: "5–8 s", seconds: 8)
        }
        let arriving: String
        switch mode {
        case .car: arriving = "Arriving: the door and first steps"
        case .train: arriving = "Arriving: stepping off"
        case .boat: arriving = "Arriving: onto the jetty"
        case .plane: arriving = "Arriving: out of arrivals"
        case .foot: arriving = "Arriving: the first steps in"
        }
        var rows = [
            first,
            line("T2", arriving, .onTheWay, "pulling-in", how: "4 s", seconds: 4),
            line("T3", "A view worth stopping for", .wide, "establishing",
                 how: mode == .car ? "Parked, never while moving · 6 s" : "6 s", seconds: 6, on: .handheld,
                 tier: .extra)
        ]
        if mode != .foot {
            let vehicle = mode == .car ? "car" : mode.rawValue
            rows.append(line("T4", "The \(vehicle) from outside", .fromOutside, "another",
                             how: "Somewhere safe, once a trip · 6 s", seconds: 6, tier: .extra))
        }
        return placed(rows, stop: leg.spot, section: "travel", setup: "travel")
    }




    static func bRoll(stop: Int?) -> [ShotRow] {
        placed([
            line("B1", "Animals", .wildlife, how: "Zoomed in, never approached · 5 s", seconds: 5, fps: 60, tier: .shown),
            line("B2", "Local life", .bRoll, "people", how: "People small, or from behind · 5 s", seconds: 5,
                 tier: .shown),
            line("B3", "The town and streets", .bRoll, "local", how: "5 s", seconds: 5, tier: .shown),
            line("B4", "Signs and textures", .detail, "object", how: "3 s", seconds: 3, tier: .shown),
            line("B5", "The light or weather changing", .bRoll, "atmosphere", how: "8 s", seconds: 8, tier: .shown)
        ], stop: stop, section: "bRoll", setup: "around")
    }


    static func food(stop: Int?, core: Bool) -> [ShotRow] {
        let shown: LineTier = core ? .core : .shown
        return placed([
            line("F1", "The place", .bRoll, "local", how: "4 s", seconds: 4, tier: shown),
            line("F2", "The food arriving", .food, how: "4 s", seconds: 4, tier: shown),
            line("F3", "The dish up close", .food, "close", how: "3 s", seconds: 3, fps: 60, tier: shown),
            line("F4", "First bite", .food, "first-bite", how: "Front camera, or your partner films · 3 s",
                 seconds: 3, tier: shown),
            line("F5", "Ordering", .bRoll, "people", how: "4 s", seconds: 4, tier: .extra),
            line("F6", "Being made", .food, "making", how: "4 s", seconds: 4, fps: 60, tier: .extra),
            line("F7", "The view from the table", .bRoll, "atmosphere", how: "4 s", seconds: 4, tier: .extra)
        ], stop: stop, section: "bRoll", setup: "food")
    }




    static let referencePhotos: [LineChoice] = [
        LineChoice(line: "R1", title: "Name sign", symbol: "signpost.right.fill"),
        LineChoice(line: "R2", title: "Parking", symbol: "parkingsign"),
        LineChoice(line: "R3", title: "Trail map", symbol: "map.fill"),
        LineChoice(line: "R4", title: "Toilets and facilities", symbol: "toilet.fill"),
        LineChoice(line: "R5", title: "Rules and warnings", symbol: "exclamationmark.triangle.fill"),
        LineChoice(line: "R6", title: "Hours, prices, menu", symbol: "clock.fill"),
        LineChoice(line: "R7", title: "Tickets and receipts", symbol: "ticket.fill"),
        LineChoice(line: "R8", title: "Booking needed?", symbol: "calendar"),
        LineChoice(line: "R9", title: "Anything useful", symbol: "camera.fill")
    ]




    static func beforeYouLeave(couple: Bool) -> [ShotRow] {
        placed([
            line("J1", couple ? "Packing up together" : "Packing your bag", .home, how: "5 s", seconds: 5, half: 0),
            line("J2", couple ? "Heading out together" : "Heading out", .home, how: "Boots on, out the door · 5 s",
                 seconds: 5, half: 0),
            line("J3", "Morning light", .bRoll, "atmosphere", how: "5 s", seconds: 5, tier: .extra),
            line("J4", "Coffee or breakfast", .food, how: "4 s", seconds: 4, tier: .extra),
            line("J5", "Loading up", .onTheWay, "getting-going", how: "4 s", seconds: 4, tier: .extra)
        ], stop: nil, section: ListSection.beforeYouLeave.rawValue, setup: "leave")
    }


    static func headingHome(mode: TravelMode, passenger: Bool) -> [ShotRow] {
        let first = mode == .car && !passenger
            ? line("H1", "On the way home", .timelapse, how: "A dash timelapse, set up before you drive · 6–8 s finished",
                   seconds: 8, on: .mounted)
            : line("H1", "On the way home", .onTheWay, "window", how: "The view out the window · 6–8 s", seconds: 8)
        return placed([
            first,
            line("H2", "The end of the day", .home, how: "Boots off, the bag down · 4 s", seconds: 4, half: 1,
                 tier: .extra)
        ], stop: nil, section: ListSection.headingHome.rawValue, setup: "home")
    }




    static let creativeIdeas: [CreativeIdea] = [
        CreativeIdea(id: "C1", title: "Silhouette, arms up?", how: "Shoot into the light from here",
                     shot: .silhouette),
        CreativeIdea(id: "C2", title: "A reflection?", how: "Sunglasses, still water or a mirror", shot: .reflection),
        CreativeIdea(id: "C3", title: "Forced perspective?", how: "Hold up the view, or stand on something far away",
                     shot: .wide, role: "alternative"),
        CreativeIdea(id: "C4", title: "Framed through something?", how: "A window, a tent door or a gap in the rocks",
                     shot: .wide, role: "alternative"),
        CreativeIdea(id: "C5", title: "Legs up, or a feet POV?", how: "Your feet in front, the view beyond",
                     shot: .pov, role: "through"),
        CreativeIdea(id: "C6", title: "The jetty jump?", how: "Only where it's safe and allowed", shot: .slomo,
                     role: "you"),
        CreativeIdea(id: "C7", title: "The swing?", how: "A rope swing or a hammock, slowed down", shot: .slomo,
                     role: "you"),
        CreativeIdea(id: "C8", title: "Led by the hand?", how: "Your partner leads, the camera follows", shot: .follow,
                     couple: true),
        CreativeIdea(id: "C9", title: "A clone?", how: "You, twice, in the same frame", shot: .clone),
        CreativeIdea(id: "C10", title: "Night and day?", how: "The same frame now, and again after dark",
                     shot: .wide, role: "establishing"),
        CreativeIdea(id: "C11", title: "A sky timelapse?", how: "Clouds or the sunset, the phone dead still",
                     shot: .timelapse),
        CreativeIdea(id: "C12", title: "Underwater?", how: "Only in a case made for it", shot: .slomo,
                     role: "water"),
        CreativeIdea(id: "C13", title: "A night shot?", how: "Stars, lights or a glowing tent", shot: .wide,
                     role: "at-night")
    ]


    static func ideas(couple: Bool) -> [CreativeIdea] {
        creativeIdeas.filter { couple || !$0.couple }
    }
}



extension Trip {

    var usesMasterList: Bool {
        (listVersion ?? 0) >= MasterList.version && [.spot, .trip, .experience, .stay].contains(category)
    }


    var isMasterSpot: Bool {


        !isShoot && usesMasterList && [.spot, .experience, .stay].contains(category)
    }

    var isCouple: Bool { couple == true }


    var placeNumbers: [Int?] {
        [nil] + (spots ?? []).indices.map { Optional($0 + 1) }
    }


    func isQuickStop(_ spot: Int?) -> Bool {
        guard let spot else { return quickStop == true }
        let added = spots ?? []
        return added.indices.contains(spot - 1) ? !added[spot - 1].main : false
    }


    var currentPlace: Int? {
        let count = spots?.count ?? 0
        return count == 0 ? nil : count
    }


    var travelLegs: [TravelLeg] {
        let saved = legs ?? []
        return saved.isEmpty ? [TravelLeg(spot: nil, mode: TravelMode.car.rawValue, passenger: false)] : saved
    }


    func mainIndex(of spot: Int?) -> Int {
        var count = 0
        for place in placeNumbers {
            if place == spot {
                break
            }
            if !isQuickStop(place) {
                count += 1
            }
        }
        return count
    }

    func walkInCards(_ spot: Int?) -> [ListCard] {
        MasterList.walkIn(kind: kind, couple: isCouple, quick: isQuickStop(spot), stop: spot)
    }

    func placeCards(_ spot: Int?) -> [ListCard] {
        MasterList.place(kind: kind, couple: isCouple, quick: isQuickStop(spot), stop: spot,
                         angleIndex: mainIndex(of: spot))
    }


    var homeMode: TravelMode {
        TravelMode(journeyKind)
    }


    var masterSpotParts: [OutingPart] {
        var parts: [OutingPart] = []
        for leg in travelLegs {
            parts.append(OutingPart(title: "Travel", rows: MasterList.travel(leg), section: .travel, spot: leg.spot))
        }
        for place in placeNumbers {
            parts.append(OutingPart(title: "The walk in", rows: walkInCards(place).flatMap { $0.rows },
                                    section: .travel, spot: place))
            parts.append(OutingPart(title: spotName(place), rows: placeCards(place).flatMap { $0.rows },
                                    section: .spot, spot: place))
        }
        parts.append(OutingPart(title: "B-roll", rows: MasterList.bRoll(stop: nil) + MasterList.food(stop: nil, core: false),
                                section: .bRoll))
        return parts
    }


    var countedRows: [ShotRow] {
        listRows.filter { $0.tier == nil || $0.tier == .core }
    }


    func lineTakes(of row: ShotRow) -> [Clip] {
        guard let id = row.shotLine else { return [] }
        let lines = [id] + (row.ticksWith ?? [])
        return clips.filter { take in
            guard let taken = take.shotLine, lines.contains(taken), take.countsAsCoverage, take.idea == nil,
                  take.theirs != true, (take.stop ?? 0) == (row.stop ?? 0) else { return false }

            return take.extra != true || row.extra == true
        }
    }


    func minutesLeft(_ rows: [ShotRow]) -> Int {
        let left = rows.filter { listTakes(of: $0).isEmpty && !listIsAway($0) }
        let seconds = left.reduce(0.0) { $0 + $1.secondsPerTake }
        return Int((seconds / 60).rounded(.up))
    }


    func referencePhoto(_ line: String) -> Clip? {
        clips.filter { $0.shotLine == line && $0.section == "info" }.max { $0.recordedAt < $1.recordedAt }
    }
}
