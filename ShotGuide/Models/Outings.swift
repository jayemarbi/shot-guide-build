import Foundation









enum OutingCategory: String, Codable, CaseIterable, Identifiable {
    case spot
    case experience
    case stay
    case trip
    case idea

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spot: return "Spot"
        case .experience: return "Experience"
        case .stay: return "Stay"
        case .trip: return "Journey"
        case .idea: return "Idea"
        }
    }

    var plural: String {
        switch self {
        case .spot: return "Spots"
        case .experience: return "Experiences"
        case .stay: return "Stays"
        case .trip: return "Journeys"
        case .idea: return "Ideas"
        }
    }


    var line: String {
        switch self {
        case .spot: return "Somewhere beautiful, and what's on the way"
        case .experience: return "Doing something"
        case .stay: return "Where you sleep, when it's special"
        case .trip: return "The big moves: planes, trains, boats, long drives"
        case .idea: return "A skit or a piece you plan"
        }
    }

    var symbol: String {
        switch self {
        case .spot: return "mountain.2.fill"
        case .experience: return "bolt.fill"
        case .stay: return "bed.double.fill"
        case .trip: return "airplane"
        case .idea: return "lightbulb.fill"
        }
    }


    var namePrompt: String {
        switch self {
        case .spot: return "Like Mt Harbour"
        case .experience: return "Like Jet boat ride"
        case .stay: return "Like Glass dome"
        case .trip: return "Like Sydney to San Francisco"
        case .idea: return "Like Eye test"
        }
    }


    var factsTitle: String {
        "\(title) facts"
    }
}


struct OutingPart: Identifiable, Hashable {
    let title: String
    let rows: [ShotRow]

    var section: ListSection = .spot

    var spot: Int? = nil

    var id: String { section.rawValue + "/" + title + (spot.map { "@\($0)" } ?? "") }
}



enum ListSection: String, Codable, CaseIterable, Identifiable {
    case travel
    case spot
    case bRoll
    case sounds
    case departure
    case between
    case arrival

    case beforeYouLeave
    case headingHome

    var id: String { rawValue }

    func title(for category: OutingCategory) -> String {
        switch self {
        case .travel: return "Travel"
        case .spot:
            switch category {
            case .experience: return "At the experience"
            case .stay: return "At the stay"
            default: return "At the spot"
            }
        case .bRoll: return "B-roll"
        case .sounds: return "Sounds"
        case .departure: return "Departure"
        case .between: return "In between"
        case .arrival: return "Arrival"
        case .beforeYouLeave: return "Before you leave"
        case .headingHome: return "Heading home"
        }
    }

    var symbol: String {
        switch self {
        case .travel: return "figure.hiking"
        case .spot: return "mountain.2.fill"
        case .bRoll: return "film.stack"
        case .sounds: return "waveform"
        case .departure: return "arrow.up.right"
        case .between: return "cloud.fill"
        case .arrival: return "arrow.down.right"
        case .beforeYouLeave: return "backpack.fill"
        case .headingHome: return "house.fill"
        }
    }


    var line: String {
        switch self {
        case .travel: return "Getting there: the trail, the drive, the signs"
        case .spot: return "The shots this place is for"
        case .bRoll: return "Any time of day: wildlife, food, the atmosphere"
        case .sounds: return "Filmed for the sound alone"
        case .departure: return "Where you leave from"
        case .between: return "Anything worth it on the way"
        case .arrival: return "Where you land"
        case .beforeYouLeave: return "Once, in the morning, about 2 min"
        case .headingHome: return "The way back, and the end of the day"
        }
    }



    var anotherChoices: [ShotType] {
        switch self {
        case .travel: return [.pov, .onTheWay, .bRoll, .detail, .follow]
        case .spot: return [.wide, .tele, .moment, .walkaway, .reveal, .slomo, .reaction, .detail]
        case .bRoll: return [.bRoll, .detail, .wildlife, .food, .timelapse, .slomo]
        case .sounds: return [.sounds, .ambient]
        case .departure, .between, .arrival: return [.onTheWay, .reaction, .bRoll, .detail, .wide]
        case .beforeYouLeave, .headingHome: return [.home, .bRoll, .detail, .food, .onTheWay]
        }
    }


    var anotherLine: String {
        switch self {
        case .travel: return "Anything on the way that fits Travel"
        case .spot: return "Anything here that fits"
        case .bRoll: return "Anything that fills out a reel"
        case .sounds: return "Close to the sound, the phone held still"
        case .departure, .between, .arrival, .beforeYouLeave, .headingHome: return "Anything that fits"
        }
    }
}


struct AddedSpot: Codable, Hashable {
    var name: String

    var main: Bool
}


enum JourneyMode: String, Codable, CaseIterable, Identifiable {
    case plane
    case train
    case boat
    case car

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plane: return "Plane"
        case .train: return "Train"
        case .boat: return "Boat"
        case .car: return "Car"
        }
    }

    var symbol: String {
        switch self {
        case .plane: return "airplane"
        case .train: return "tram.fill"
        case .boat: return "ferry.fill"
        case .car: return "car.fill"
        }
    }


    var tag: String { rawValue }
}


struct AddMore: Hashable {

    let title: String

    let partTitle: String

    let line: String
    let rows: [ShotRow]
}


struct OutingKind: Identifiable, Hashable {
    let id: String
    let category: OutingCategory
    let title: String
    let line: String
    let symbol: String

    let tripType: TripType
    let parts: [OutingPart]

    var extras: [ShotRow] = []
    var addMore: AddMore? = nil

    var drivingPart: OutingPart? = nil

    var note: String? = nil

    var warning: String? = nil

    var hint: String? = nil

    var hasTheirFootage = false

    var rows: [ShotRow] { parts.flatMap { $0.rows } }


    var count: Int { rows.count }
}


struct IdeaBeat: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var line: String

    var shot: String
    var role: String? = nil
    var variant: Int? = nil

    var shotType: ShotType { ShotType(rawValue: shot) ?? .bRoll }


    func row(idea: UUID) -> ShotRow {
        ShotRow(shot: shotType, role: role, variant: variant, idea: idea, beat: id, customLine: line)
    }


    var filmedLike: String {
        ShotRow(shot: shotType, role: role, variant: variant).title
    }
}

enum OutingKinds {
    private static func r(_ shot: ShotType, _ role: String? = nil, _ line: String, half: Int? = nil,
                          on mount: Mount? = nil) -> ShotRow {
        ShotRow(shot: shot, half: half, role: role, customLine: line, mountOverride: mount)
    }


    private static func n(_ name: String, _ shot: ShotType, _ role: String?, _ line: String, half: Int? = nil,
                          on mount: Mount? = nil) -> ShotRow {
        var row = r(shot, role, line, half: half, on: mount)
        row.name = name
        return row
    }


    static let journeyBRoll: [ShotRow] = [
        n("Food", .food, nil, "Plane food, a station snack, a coffee on deck"),
        n("Ticket and seat", .detail, "object", "The boarding pass, the ticket, your seat"),
        n("People around", .bRoll, "atmosphere", "The cabin, the carriage, the deck: life around you")
    ]

    private static func part(_ title: String, _ rows: [ShotRow]) -> OutingPart {
        OutingPart(title: title, rows: rows)
    }

    static func kinds(in category: OutingCategory) -> [OutingKind] {
        switch category {
        case .spot: return spots
        case .experience: return experiences
        case .stay: return stays
        case .trip: return [trip]
        case .idea: return ideas
        }
    }

    static func kind(_ id: String?, in category: OutingCategory) -> OutingKind? {
        let all = kinds(in: category)
        if category == .trip {
            return all.first
        }
        guard let id else { return nil }
        return all.first { $0.id == id }
    }


    static func creative(for category: OutingCategory) -> [ShotRow] {
        let whips = [ShotRow(shot: .whip, half: 1), ShotRow(shot: .whip, half: 0)]
        switch category {
        case .spot:
            return [ShotRow(shot: .oneTake), ShotRow(shot: .matchCut), ShotRow(shot: .clone), ShotRow(shot: .orbit),
                    ShotRow(shot: .dance), ShotRow(shot: .hyperlapse), ShotRow(shot: .silhouette)] + whips
        case .experience:
            return [ShotRow(shot: .dance), ShotRow(shot: .oneTake), ShotRow(shot: .matchCut)] + whips
        case .stay:
            return [ShotRow(shot: .dance), ShotRow(shot: .clone), ShotRow(shot: .hyperlapse)] + whips
        case .trip, .idea:
            return []
        }
    }




    private static let travelParts: Set<String> = ["Getting there", "Walking in", "On the trail", "On the road"]



    static func section(of row: ShotRow, inPart title: String) -> ListSection {
        if row.shot == .ambient || row.shot == .sounds {
            return .sounds
        }
        if title == "B-roll" {
            return .bRoll
        }
        if travelParts.contains(title) {
            return .travel
        }
        if (row.shot == .pov && row.role == "approach") || (row.shot == .bRoll && row.role == "local") {
            return .travel
        }
        return .spot
    }


    static func section(ofExtra row: ShotRow) -> ListSection {
        switch row.shot {
        case .ambient, .sounds: return .sounds
        case .wildlife, .timelapse, .reflection, .food, .bRoll: return .bRoll
        case .onTheWay: return .travel
        default: return .spot
        }
    }


    static let roadShots: [ShotRow] = [
        r(.detail, "object", "The side mirror, the road behind"),
        r(.fromOutside, "yours", "Your car passing through the view", on: .tripod),
        r(.onTheWay, "road-ahead", "The road ahead, from the passenger seat")
    ]


    static let foundSpotRows: [ShotRow] = [
        r(.wide, "establishing", "The place alone"),
        r(.wide, "human-scale", "You, small, in it"),
        r(.bRoll, "atmosphere", "Light and weather over it")
    ]


    static let foundSpotTravel: [ShotRow] = [
        r(.pov, "approach", "On the way to it")
    ]



    static let spots: [OutingKind] = [
        OutingKind(
            id: "hike", category: .spot, title: "Hike", line: "Mountain and forest walks, summits and ridges",
            symbol: "figure.hiking", tripType: .mountain,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "The trailhead car park as you arrive")]),
                part("On the trail", [
                    r(.bRoll, "local", "The trailhead sign or a trail marker"),
                    r(.pov, "approach", "Boots on the trail, heading up"),
                    r(.follow, nil, "Your partner leading you up the trail")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face as the view opens up"),
                    r(.reveal, "walk-reveal", "Over the ridge or out of the trees")
                ]),
                part("At the top", [
                    r(.wide, "establishing", "The view alone, sky above for the title"),
                    r(.wide, "alternative", "Higher, lower or the other side"),
                    r(.wide, "human-scale", "You, small, in the big view"),
                    r(.tele, nil, "You tiny under the peak, on the 5x"),
                    r(.walkaway, "into-view", "Walking off along the ridge"),
                    r(.moment, "with-place", "Catching your breath at the top")
                ]),
                part("B-roll", [
                    r(.bRoll, "atmosphere", "Clouds, mist, light across the range"),
                    r(.detail, "texture", "Rock, bark and roots underfoot"),
                    r(.detail, "hands", "Your hand on the summit rock"),
                    r(.ambient, nil, "Wind and birdsong, 30 seconds")
                ])
            ],
            extras: [r(.wildlife, nil, "Wallabies, goats, eagles: on the 5x"),
                     r(.timelapse, nil, "Cloud rolling over the peaks"),
                     r(.wide, "vertical-hero", "The best view, upright")],
            addMore: AddMore(title: "Add a view", partTitle: "View",
                             line: "Another lookout or lake on the walk? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new view alone"),
                                    r(.wide, "human-scale", "You, small, in it"),
                                    r(.bRoll, "atmosphere", "Light and weather over it")]),
            note: "A hike past several lookouts or lakes is still one spot: Add a view at each one."),

        OutingKind(
            id: "falls", category: .spot, title: "Waterfall", line: "Falls, rainforest walks and swimming holes",
            symbol: "drop.fill", tripType: .falls,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "The car park or the track start")]),
                part("Walking in", [
                    r(.bRoll, "local", "The track sign"),
                    r(.pov, "through", "Through the rainforest to the falls")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face at the first sight of it"),
                    r(.reveal, "tilt-up", "From the pool up to the falls")
                ]),
                part("At the falls", [
                    r(.wide, "establishing", "The falls alone, before anyone walks in"),
                    r(.wide, "vertical-hero", "The whole drop, upright"),
                    r(.slomo, "water", "Where the water lands, slowed right down"),
                    r(.wide, "human-scale", "You, small, at the base"),
                    r(.walkaway, "into-view", "Across the rocks towards the spray"),
                    r(.moment, "with-place", "Hands in the spray, feet in the pool")
                ]),
                part("B-roll", [
                    r(.bRoll, "into-light", "Sun through the canopy"),
                    r(.detail, "hands", "Fingers through the water"),
                    r(.detail, "texture", "Moss, ferns and wet rock"),
                    r(.ambient, nil, "The roar of the falls")
                ])
            ],
            extras: [r(.reflection, nil, "The falls in a still rock pool"),
                     r(.slomo, "you", "A jump in, slowed right down"),
                     r(.wide, "alternative", "From the top, or the far side"),
                     r(.wildlife, nil, "Water dragons, birds, turtles")],
            addMore: AddMore(title: "Add a view", partTitle: "Falls",
                             line: "Another falls on the walk? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new falls alone"),
                                    r(.slomo, "water", "Where its water lands"),
                                    r(.wide, "human-scale", "You, small, at its base")]),
            note: "Two falls on one walk? Add a view at the second."),

        OutingKind(
            id: "beach", category: .spot, title: "Beach", line: "Beaches, headlands and coastal walks",
            symbol: "beach.umbrella.fill", tripType: .beach,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "The coast road or the car park")]),
                part("Walking in", [
                    r(.bRoll, "local", "The beach sign, the surf club"),
                    r(.pov, "approach", "Over the dunes onto the sand")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face as the sea comes into view"),
                    r(.reveal, "walk-reveal", "Over the dune to the water")
                ]),
                part("On the beach", [
                    r(.wide, "establishing", "The whole beach, sky above for the title"),
                    r(.slomo, "water", "A wave bursting on the rocks"),
                    r(.wide, "human-scale", "You, small, at the water's edge"),
                    r(.walkaway, "into-view", "Down the waterline, footprints behind"),
                    r(.moment, "with-place", "A swim, or feet in the water"),
                    r(.slomo, "you", "A run into the sea, spray flying")
                ]),
                part("B-roll", [
                    r(.bRoll, "movement", "Waves rolling in"),
                    r(.detail, "texture", "Sand, shells and rock pools"),
                    r(.detail, "hands", "Sand running through your fingers"),
                    r(.ambient, nil, "The waves")
                ])
            ],
            extras: [r(.wide, "alternative", "From the headland or the rocks"),
                     r(.reflection, nil, "Wet sand doubling the sky"),
                     r(.food, nil, "Fish and chips, an ice cream"),
                     r(.wildlife, nil, "Birds, crabs, dolphins offshore")],
            addMore: AddMore(title: "Add a view", partTitle: "Beach",
                             line: "Another beach on the walk? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new beach alone"),
                                    r(.wide, "human-scale", "You, small, on it"),
                                    r(.bRoll, "movement", "Its waves rolling in")]),
            note: "A coastal walk past several beaches: Add a view at each one."),

        OutingKind(
            id: "lake", category: .spot, title: "Lake or river", line: "Alpine lakes, rivers and still water",
            symbol: "water.waves", tripType: .general,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "The car park or the track start")]),
                part("Walking in", [
                    r(.bRoll, "local", "The sign or the jetty"),
                    r(.pov, "approach", "The last steps to the shore")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face as the water appears"),
                    r(.reveal, "tilt-up", "From the clear shallows up to the peaks")
                ]),
                part("At the water", [
                    r(.wide, "establishing", "The lake alone, sky above for the title"),
                    r(.reflection, nil, "The scene doubled in still water"),
                    r(.wide, "human-scale", "You, small, on the shore"),
                    r(.tele, nil, "You tiny across the water, under the peaks"),
                    r(.walkaway, "into-view", "Along the shore or out onto a rock"),
                    r(.moment, "with-place", "Feet in the water, skimming stones")
                ]),
                part("B-roll", [
                    r(.bRoll, "atmosphere", "Mist or light on the water"),
                    r(.ambient, nil, "Lapping water and birds")
                ])
            ],
            extras: [r(.slomo, "water", "A splash, a skimmed stone"),
                     r(.wildlife, nil, "Ducks, swans, a fish rising"),
                     r(.timelapse, nil, "Cloud and light over the water")],
            addMore: AddMore(title: "Add a view", partTitle: "View",
                             line: "Another lake or bend in the river? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new view alone"),
                                    r(.reflection, nil, "It doubled in still water"),
                                    r(.wide, "human-scale", "You, small, on its shore")]),
            note: "Still water comes first thing in the morning: REFLECTION needs no wind."),

        OutingKind(
            id: "lookout", category: .spot, title: "Lookout",
            line: "A view you drive or walk up to, often for sunrise or sunset", symbol: "binoculars.fill",
            tripType: .general,
            parts: [
                part("Getting there", [r(.onTheWay, "road-ahead", "The last bend on the drive up")]),
                part("First look", [
                    r(.reaction, nil, "Your face at the rail"),
                    r(.reveal, "walk-reveal", "The last steps to the view")
                ]),
                part("At the view", [
                    r(.wide, "establishing", "The whole view, sky above for the title"),
                    r(.wide, "human-scale", "You, small, at the rail"),
                    r(.tele, nil, "Layers of ridges, or a landmark, on the 5x"),
                    r(.moment, "with-place", "Coffee at the rail"),
                    r(.timelapse, nil, "The light changing, 10 minutes on the tripod")
                ]),
                part("B-roll", [
                    r(.bRoll, "atmosphere", "Clouds and light moving across"),
                    r(.detail, "foreground", "Grass or the rail sharp, the view soft")
                ])
            ],
            extras: [r(.walkaway, "into-view", "Out to the edge of the view"),
                     r(.wildlife, nil, "Birds riding the wind")],
            note: "One view, so no Add a view. TIMELAPSE counts here: the light is the main event."),

        OutingKind(
            id: "town", category: .spot, title: "Town or city", line: "Wandering streets, markets, cafés and landmarks",
            symbol: "building.2.fill", tripType: .city,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "The station, the bus, the first street")]),
                part("First look", [
                    r(.wide, "establishing", "The skyline or main street, sky above"),
                    r(.reveal, "auto-zoom", "From the street in to the landmark")
                ]),
                part("Wandering", [
                    r(.bRoll, "people", "Locals at work, the crowd, faces small"),
                    r(.bRoll, "movement", "Trams, bikes, traffic"),
                    r(.bRoll, "local", "Signs, shopfronts, the local thing"),
                    r(.detail, "only-here", "A detail you'd only find here"),
                    r(.ambient, nil, "The street, 30 seconds"),
                    r(.pov, "through", "Walking the streets"),
                    r(.follow, nil, "Your partner leading you through")
                ]),
                part("At the landmark", [
                    r(.wide, "human-scale", "You, small, in front of it"),
                    r(.tele, nil, "You tiny under the tower, on the 5x"),
                    r(.moment, "together", "Coffee at a café table")
                ]),
                part("Food", [
                    r(.food, "close", "The local dish, slowly, in window light"),
                    r(.food, "first-bite", "Close on the first bite")
                ])
            ],
            extras: [r(.bRoll, "atmosphere", "The lights coming on"),
                     r(.timelapse, nil, "Blue hour over the streets"),
                     r(.reflection, nil, "Lights in a puddle or a fountain")],
            addMore: AddMore(title: "Add a stop", partTitle: "Stop",
                             line: "A market, a café or a landmark you wander into? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new stop, sky above"),
                                    r(.bRoll, "local", "Its sign or shopfront"),
                                    r(.detail, "only-here", "A detail you'd only find there")]),
            note: "Each market, café or landmark you wander into: Add a stop."),

        OutingKind(
            id: "snow", category: .spot, title: "Snow", line: "Snowy walks, fields and peaks", symbol: "snowflake",
            tripType: .snow,
            parts: [
                part("Getting there", [r(.onTheWay, "road-ahead", "The snowy road in, from the passenger seat")]),
                part("Walking in", [
                    r(.pov, "approach", "Boots crunching through the snow"),
                    r(.follow, nil, "Your partner leading you through")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face at the first big view"),
                    r(.reveal, "walk-reveal", "Out from the trees onto the white")
                ]),
                part("In the snow", [
                    r(.wide, "establishing", "The snow alone, untouched"),
                    r(.slomo, "water", "Snow thrown up into the light"),
                    r(.wide, "human-scale", "You, small, against the white"),
                    r(.tele, nil, "You tiny under the snowy peak"),
                    r(.walkaway, "into-view", "Footprints behind you"),
                    r(.slomo, "you", "A fall back into the snow"),
                    r(.moment, "together", "A snowball fight, a hug")
                ]),
                part("B-roll", [
                    r(.detail, "texture", "Frost, ice crystals, fresh snow"),
                    r(.sounds, nil, "Boots crunching, close to the phone")
                ])
            ],
            extras: [r(.bRoll, "atmosphere", "Your breath in the cold"),
                     r(.wildlife, nil, "Deer or birds against the white"),
                     r(.timelapse, nil, "Cloud over the snowy peaks")],
            addMore: AddMore(title: "Add a view", partTitle: "View",
                             line: "Another big view on the way? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The new view alone"),
                                    r(.wide, "human-scale", "You, small, in it"),
                                    r(.slomo, "water", "Snow thrown up there")]),
            note: "The cold drains the battery: keep the phone in a warm pocket between shots."),

        OutingKind(
            id: "drive", category: .spot, title: "Scenic drive", line: "A drive with stops along the way",
            symbol: "car.fill", tripType: .road,
            parts: [
                part("On the road", [
                    r(.onTheWay, "road-ahead", "A bend into the view, from the passenger seat"),
                    r(.onTheWay, "window", "The view sliding past the glass"),
                    r(.detail, "object", "The side mirror, the road behind"),
                    r(.onTheWay, "pulling-in", "Into the first lookout"),
                    r(.fromOutside, "yours", "Your car passing through the view", on: .tripod)
                ]),
                part("At the stops", [
                    r(.reaction, nil, "Your face at the first big stop"),
                    r(.wide, "establishing", "The view from the pull-off, sky above"),
                    r(.reveal, "auto-zoom", "From the whole view in to the road below"),
                    r(.wide, "human-scale", "You, small, by the car or the rail"),
                    r(.tele, nil, "The road winding below, on the 5x"),
                    r(.walkaway, "into-view", "From the car to the edge"),
                    r(.moment, "together", "Sitting on the bonnet with the view")
                ]),
                part("B-roll", [
                    r(.bRoll, "atmosphere", "Clouds, light, the road winding off"),
                    r(.ambient, nil, "Wind at the top")
                ])
            ],
            extras: [r(.timelapse, nil, "Cloud over the pass")],
            addMore: AddMore(title: "Add a stop", partTitle: "Stop",
                             line: "Another pull-off worth stopping at? Adds 3 shots for it.",
                             rows: [r(.wide, "establishing", "The view from this stop"),
                                    r(.wide, "human-scale", "You, small, in it"),
                                    r(.bRoll, "atmosphere", "Light and weather there")]),
            note: "Only ever film from the passenger seat. Add a stop at each pull-off."),

        OutingKind(
            id: "other", category: .spot, title: "Something else", line: "A canyon, a desert, a garden: anything else",
            symbol: "map.fill", tripType: .general,
            parts: [
                part("Getting there", [r(.onTheWay, "pulling-in", "Arriving")]),
                part("Walking in", [
                    r(.bRoll, "local", "The sign at the start"),
                    r(.pov, "approach", "Heading towards it")
                ]),
                part("First look", [
                    r(.reaction, nil, "Your face at the first sight of it"),
                    r(.reveal, "walk-reveal", "Out from behind something onto it")
                ]),
                part("At the main thing", [
                    r(.wide, "establishing", "It alone, sky above for the title"),
                    r(.wide, "alternative", "Higher, lower or the other side"),
                    r(.wide, "human-scale", "You, small, in front of it"),
                    r(.tele, nil, "You tiny under it, on the 5x"),
                    r(.walkaway, "into-view", "Walking off into it"),
                    r(.moment, "with-place", "Touching it, taking it in")
                ]),
                part("B-roll", [
                    r(.bRoll, "atmosphere", "Light, weather, the mood"),
                    r(.detail, "texture", "The place up close"),
                    r(.ambient, nil, "Its own sound, 30 seconds")
                ])
            ],
            extras: [r(.slomo, "water", "Water, dust or a jump, slowed down"),
                     r(.wildlife, nil, "Anything alive worth a look"),
                     r(.timelapse, nil, "Light or cloud moving over it")],
            addMore: AddMore(title: "Add a view", partTitle: "View",
                             line: "Another view worth its own shots? Adds 3 for it.",
                             rows: [r(.wide, "establishing", "The new view alone"),
                                    r(.wide, "human-scale", "You, small, in it"),
                                    r(.bRoll, "atmosphere", "Light and weather over it")]),
            note: "When nothing else fits.")
    ]



    static let experiences: [OutingKind] = [
        OutingKind(
            id: "thrill", category: .experience, title: "Thrill ride", line: "Jet boats, bungy, skydives, ziplines, rafting",
            symbol: "bolt.fill", tripType: .general,
            parts: [
                part("Arriving", [
                    r(.bRoll, "local", "The sign, the booth, the jetty"),
                    r(.detail, "object", "The price board or your ticket")
                ]),
                part("Watching", [
                    r(.fromOutside, "another", "Another boat ripping past, on the 5x"),
                    r(.slomo, "water", "Their spray, the drop, the spin, slowed"),
                    r(.ambient, nil, "The engine, the wind, the screams")
                ]),
                part("Getting ready", [
                    r(.gearUp, nil, "The life jacket or harness going on"),
                    r(.reaction, "before", "Your face just before: nerves and all"),
                    r(.pov, "approach", "Walking down to the boat or the edge")
                ]),
                part("Your turn", [
                    r(.pov, "mounted", "Chest or neck mount, hands free"),
                    r(.reaction, "during", "Your face mid-ride, mounted facing you", on: .mounted),
                    r(.fromOutside, "yours", "You going, filmed from the shore for you")
                ]),
                part("After", [
                    r(.reaction, "after", "Soaked and buzzing"),
                    r(.detail, "hands", "Holding the photo package or certificate"),
                    r(.moment, "together", "The high five")
                ])
            ],
            note: "Your verdict is a TALK at home, written from the facts.",
            warning: "Check you're allowed a phone. Strap it on or mount it, never hold it loose.",
            hint: "Only one go? Film POV or your face, and set the other to Not today.",
            hasTheirFootage: true),

        OutingKind(
            id: "scenic", category: .experience, title: "Scenic ride",
            line: "Helicopters, scenic flights, gondolas, trains, ferries, balloons", symbol: "cablecar.fill",
            tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The sign, the station, the helipad"),
                    r(.detail, "object", "The ticket or boarding pass"),
                    r(.fromOutside, "another", "Another one lifting off or gliding up"),
                    r(.reaction, "before", "The excitement before you board"),
                    r(.pov, "approach", "Walking out to it, climbing in")
                ]),
                part("On board", [
                    r(.onTheWay, "window", "Lens to the glass, the world sliding past"),
                    r(.wide, "establishing", "The big view from the window or deck"),
                    r(.bRoll, "lens-angle", "Details far below, on the 5x"),
                    r(.bRoll, "movement", "The shadow on the land, the cable, the wake"),
                    r(.reaction, "during", "Your face at the window, the view behind"),
                    r(.ambient, nil, "The rotor, the rails, the wind"),
                    r(.pov, "through", "The cabin or the deck")
                ]),
                part("After", [
                    r(.reaction, "after", "Your face as you step off"),
                    r(.moment, "together", "The two of you after")
                ])
            ],
            note: "Sit on the side with the view. Dark clothes stop you reflecting in the glass."),

        OutingKind(
            id: "active", category: .experience, title: "Active",
            line: "Kayaking, snorkelling, surf lessons, horse rides, e-bikes, via ferratas", symbol: "oar.2.crossed",
            tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The hire shed or the sign"),
                    r(.detail, "object", "The gear laid out, the price board"),
                    r(.gearUp, nil, "The wetsuit, helmet or harness"),
                    r(.reaction, "before", "Your face before you set off")
                ]),
                part("Out there", [
                    r(.pov, "mounted", "The paddle, the handlebars, the reins"),
                    r(.reaction, "during", "Your face as you go, mounted facing you", on: .mounted),
                    r(.slomo, "water", "The paddle splash, the spray, the hooves"),
                    r(.bRoll, "atmosphere", "The place around you, on a break"),
                    r(.ambient, nil, "The paddle, the hooves, the wind")
                ]),
                part("You in it", [
                    r(.fromOutside, "yours", "You doing it, filmed from the shore or trail"),
                    r(.wide, "human-scale", "You, small, doing it in the landscape"),
                    r(.tele, nil, "You tiny out on the water, on the 5x")
                ]),
                part("After", [
                    r(.reaction, "after", "Tired, wet and happy"),
                    r(.moment, "together", "The two of you after")
                ])
            ],
            note: "A waterproof pouch or a lanyard for anything on the water."),

        OutingKind(
            id: "animals", category: .experience, title: "Animals",
            line: "Whale watching, sanctuaries, safaris, swimming with dolphins", symbol: "pawprint.fill",
            tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The sign, the boat, the gate"),
                    r(.detail, "object", "The ticket or the species board"),
                    r(.reaction, "before", "The excitement as you set off")
                ]),
                part("The animals", [
                    r(.wildlife, "sighting", "The moment it appears: keep rolling"),
                    r(.wildlife, "close", "On the 5x, braced on the rail"),
                    r(.wildlife, "action", "A breach, a feed, a jump"),
                    r(.slomo, "water", "The splash, the spout, the wingbeat"),
                    r(.ambient, nil, "The animal and the water")
                ]),
                part("Around them", [
                    r(.wide, "establishing", "The setting: the boat on the bay"),
                    r(.bRoll, "people", "The guide pointing, everyone at the rail"),
                    r(.reaction, "during", "Your face when you see it"),
                    r(.wide, "human-scale", "You at the rail, them behind you", on: .handheld)
                ]),
                part("After", [
                    r(.reaction, "after", "Still buzzing from what you saw"),
                    r(.moment, "together", "The two of you after")
                ])
            ],
            note: "Never feed, chase or use the flash. Keep the distance the guide sets."),

        OutingKind(
            id: "food", category: .experience, title: "Food and drink",
            line: "Cooking classes, food tours, markets, famous bakeries, wineries", symbol: "fork.knife",
            tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The shopfront, the sign, the queue"),
                    r(.detail, "object", "The menu and the prices"),
                    r(.bRoll, "people", "The kitchen or the stall at work"),
                    r(.pov, "approach", "Walking in the door")
                ]),
                part("The food", [
                    r(.food, "making", "Hands cooking, the pour, the plating"),
                    r(.food, "close", "The dish, slowly, in window light"),
                    r(.food, "first-bite", "Close on the fork or the hand"),
                    r(.reaction, "during", "Your face on the first bite"),
                    r(.detail, "hands", "Breaking it, passing it over"),
                    r(.sounds, nil, "The sizzle, the pour, the crunch"),
                    r(.moment, "together", "Cheers, sharing a plate")
                ]),
                part("After", [
                    r(.food, "all-gone", "The empty plate"),
                    r(.bRoll, "atmosphere", "The room, the market, the light")
                ])
            ],
            addMore: AddMore(title: "Add a dish", partTitle: "Dish",
                             line: "A food tour or a market? Adds 3 shots at each stop.",
                             rows: [r(.food, "close", "The next dish, close and slow"),
                                    r(.food, "first-bite", "Its first bite"),
                                    r(.reaction, "during", "Your face as you try it")]),
            note: "Ask before filming staff in the kitchen."),

        OutingKind(
            id: "culture", category: .experience, title: "Culture and events",
            line: "Festivals, shows, museums, cultural tours, night markets", symbol: "ticket.fill", tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The entrance, the banners, the sign"),
                    r(.detail, "object", "The ticket or the programme"),
                    r(.pov, "approach", "Walking in with the crowd")
                ]),
                part("During", [
                    r(.wide, "establishing", "The whole scene"),
                    r(.bRoll, "people", "The crowd, faces small"),
                    r(.bRoll, "movement", "Performers, dancers, fireworks"),
                    r(.reaction, "during", "Your face in the middle of it"),
                    r(.detail, "only-here", "Costumes, crafts, a detail"),
                    r(.food, "close", "The festival food"),
                    r(.ambient, nil, "The music and the crowd"),
                    r(.pov, "through", "Through the crowd and the stalls")
                ]),
                part("After", [
                    r(.bRoll, "atmosphere", "The lights at night, the end"),
                    r(.moment, "together", "The two of you in it")
                ])
            ],
            note: "Ask before filming performers or anyone up close."),

        OutingKind(
            id: "relax", category: .experience, title: "Relax", line: "Hot springs, spas, pools, beach clubs",
            symbol: "bathtub.fill", tripType: .general,
            parts: [
                part("Before", [
                    r(.bRoll, "local", "The sign, the entrance"),
                    r(.detail, "object", "The price board, the robe and towel"),
                    r(.pov, "approach", "Walking out to the pools")
                ]),
                part("In the water", [
                    r(.wide, "establishing", "The pools in their setting, empty if you can"),
                    r(.bRoll, "atmosphere", "Steam rising, light on the water"),
                    r(.detail, "hands", "Your hand through the warm water"),
                    r(.slomo, "water", "Water pouring, a splash"),
                    r(.ambient, nil, "The water, 30 seconds"),
                    r(.wide, "human-scale", "You, small, in the water"),
                    r(.moment, "together", "Properly relaxing")
                ]),
                part("After", [
                    r(.food, "close", "A drink or a bite after"),
                    r(.moment, "with-place", "Wrapped up after, taking it in")
                ])
            ],
            note: "Most pools don't allow filming other guests: go early, or frame them out.")
    ]



    static let stays: [OutingKind] = [
        OutingKind(
            id: "unique", category: .stay, title: "Unique stay",
            line: "Glass domes, treehouses, glass cabins, overwater villas", symbol: "sparkles", tripType: .general,
            parts: [
                part("Arriving", [
                    r(.wide, "establishing", "The stay in its setting, from outside"),
                    r(.pov, "approach", "Walking up to it"),
                    r(.stay, nil, "Through the door, your real reaction")
                ]),
                part("Inside", [
                    r(.detail, "only-here", "The best bit: the glass roof, the bath"),
                    r(.detail, "texture", "The linen, the fire, the wood"),
                    r(.pov, "through", "A slow look around: bed, bathroom, deck")
                ]),
                part("Night", [
                    r(.bRoll, "atmosphere", "Lights on, the fire, the stars"),
                    r(.sounds, nil, "The fire, rain on the roof"),
                    r(.wide, "at-night", "It glowing in the dark, from outside"),
                    r(.moment, "together", "The hot tub, a drink by the fire")
                ]),
                part("Morning", [
                    r(.pov, "from-bed", "Waking up to the view from the pillow"),
                    r(.reveal, "walk-reveal", "The curtains or the door opening"),
                    r(.moment, "with-place", "Morning coffee with the view"),
                    r(.timelapse, nil, "Sunrise or mist lifting, from the deck")
                ])
            ],
            note: "A stay runs into the next morning, so its list stays open overnight."),

        OutingKind(
            id: "cabin", category: .stay, title: "Cabin or hut", line: "Mountain huts and cabins in the woods",
            symbol: "house.lodge.fill", tripType: .general,
            parts: [
                part("Arriving", [
                    r(.wide, "establishing", "The hut, small in the landscape"),
                    r(.pov, "approach", "The last bit of the track"),
                    r(.stay, nil, "Through the door, your real reaction")
                ]),
                part("Inside", [
                    r(.detail, "object", "The fire, the bunks, the hut book"),
                    r(.food, "close", "Dinner on the hut stove"),
                    r(.moment, "together", "Cards by the fire")
                ]),
                part("Night", [
                    r(.sounds, nil, "The fire crackling"),
                    r(.bRoll, "atmosphere", "Lantern light, the stove"),
                    r(.wide, "at-night", "Warm light in the window, from outside")
                ]),
                part("Morning", [
                    r(.pov, "from-bed", "Out the window or the door to the view"),
                    r(.wide, "human-scale", "You, small, outside the hut"),
                    r(.moment, "with-place", "Coffee on the deck")
                ])
            ],
            note: "A stay runs into the next morning, so its list stays open overnight."),

        OutingKind(
            id: "camping", category: .stay, title: "Camping", line: "Tents and swags, campsites and overnight hikes",
            symbol: "tent.fill", tripType: .general,
            parts: [
                part("Setting up", [
                    r(.wide, "establishing", "The campsite in its setting"),
                    r(.detail, "hands", "Pegs, the zip, the stove"),
                    r(.timelapse, "pitching", "The tent going up, sped up")
                ]),
                part("Evening", [
                    r(.food, "close", "Dinner in the pan"),
                    r(.sounds, nil, "The fire, the stove"),
                    r(.moment, "together", "Cooking on the stove"),
                    r(.silhouette, nil, "By the tent at sunset")
                ]),
                part("Night", [
                    r(.bRoll, "atmosphere", "The fire, the headlamp"),
                    r(.wide, "at-night", "The tent glowing from inside")
                ]),
                part("Morning", [
                    r(.pov, "from-bed", "Unzipping the tent onto the view"),
                    r(.moment, "with-place", "Coffee in the doorway"),
                    r(.walkaway, "into-view", "A morning walk out to the view")
                ])
            ],
            note: "A stay runs into the next morning, so its list stays open overnight."),

        OutingKind(
            id: "van", category: .stay, title: "Campervan", line: "Vans and motorhomes, wherever you park up",
            symbol: "bus.fill", tripType: .road,
            parts: [
                part("Arriving", [
                    r(.onTheWay, "road-ahead", "Driving in to the site"),
                    r(.wide, "establishing", "The van parked in the view"),
                    r(.reveal, "walk-reveal", "The back doors opening onto the view")
                ]),
                part("Evening", [
                    r(.food, "close", "Dinner on the camp stove"),
                    r(.detail, "object", "The bed made up, the fairy lights"),
                    r(.sounds, nil, "The kettle, rain on the roof"),
                    r(.moment, "together", "Cooking at the back of the van")
                ]),
                part("Night", [
                    r(.bRoll, "atmosphere", "The lights, the dark around you"),
                    r(.wide, "at-night", "The van lit up under the sky")
                ]),
                part("Morning", [
                    r(.pov, "from-bed", "Waking with the doors open to the view"),
                    r(.moment, "with-place", "Coffee on the step"),
                    r(.timelapse, nil, "Sunrise or mist over the site"),
                    r(.onTheWay, "getting-going", "Packing up and pulling out")
                ])
            ],
            note: "A stay runs into the next morning, so its list stays open overnight."),

        OutingKind(
            id: "hotel", category: .stay, title: "Hotel or resort",
            line: "Only when it's worth showing: the pool, the view, the room", symbol: "bed.double.fill",
            tripType: .general,
            parts: [
                part("Arriving", [
                    r(.wide, "establishing", "The hotel or the pool, at its best"),
                    r(.bRoll, "local", "The lobby, the sign"),
                    r(.stay, nil, "Into the room, your real reaction")
                ]),
                part("The room", [
                    r(.detail, "only-here", "The bath, the balcony, the view"),
                    r(.pov, "through", "A slow look around the room"),
                    r(.reveal, "walk-reveal", "The curtains opening onto the view")
                ]),
                part("The pool", [
                    r(.wide, "human-scale", "You, small, in the pool with the view"),
                    r(.slomo, "you", "A jump into the pool, slowed down"),
                    r(.moment, "together", "On the balcony at sunset")
                ]),
                part("Morning", [
                    r(.food, "close", "Breakfast"),
                    r(.moment, "with-place", "Coffee on the balcony"),
                    r(.timelapse, nil, "The view at dusk or dawn")
                ])
            ],
            note: "An ordinary room needs no stay of its own: it's the trip's STAY shot.")
    ]






    static let trip = OutingKind(
        id: "trip", category: .trip, title: "Journey", line: "The big moves: planes, trains, boats, long drives",
        symbol: "airplane", tripType: .general, parts: journey(.plane, from: "", to: ""))



    static func journeyStop(_ section: ListSection) -> Int? {
        switch section {
        case .between: return 1
        case .arrival: return 2
        case .bRoll: return 3
        default: return nil
        }
    }

    static func journey(_ mode: JourneyMode, from origin: String, to destination: String,
                        masterList: Bool = false) -> [OutingPart] {


        let leaving = origin.isEmpty ? "" : " out of " + origin
        let away = origin.isEmpty ? "" : " from " + origin
        let into = destination.isEmpty ? "" : " into " + destination
        let inTo = destination.isEmpty ? "" : " in " + destination
        let departure: [ShotRow]
        let between: [ShotRow]
        let arrival: [ShotRow]
        switch mode {
        case .plane:
            departure = [n("Packing up", .home, nil, "Packing, a last look, the door", half: 0),
                         n("Departures board", .bRoll, "local", "The terminal sign or the board with your flight"),
                         n("To the gate", .onTheWay, "getting-going", "Bags, the gate, walking out to the plane"),
                         n("Takeoff", .onTheWay, "window", "Lens to the window, the ground dropping away\(leaving)")]
            between = [n("The view below", .onTheWay, "window", "Mountains, coastline, cloud: whatever's below"),
                       n("You at the window", .reaction, nil, "Your face lit by the window")]
            arrival = [n("Landing", .onTheWay, "pulling-in", "The ground coming up\(into)"),
                       n("Welcome sign", .bRoll, "local", "The first sign you're somewhere new\(inTo)"),
                       n("The ride out", .onTheWay, "road-ahead", "The first ride out of the airport")]
        case .train:
            departure = [n("Station sign", .bRoll, "local", "The station's name or the departures board"),
                         n("Boarding", .onTheWay, "getting-going", "The platform, climbing aboard"),
                         n("Pulling out", .onTheWay, "window", "The station sliding away\(leaving)")]
            between = [n("The view passing", .onTheWay, "window", "The world sliding past the glass"),
                       n("You at the window", .reaction, nil, "Your face at the window")]
            arrival = [n("Pulling in", .onTheWay, "pulling-in", "The station coming up\(into)"),
                       n("Station sign", .bRoll, "local", "The station's name\(inTo)")]
        case .boat:
            departure = [n("Wharf sign", .bRoll, "local", "The wharf or terminal sign"),
                         n("Boarding", .onTheWay, "getting-going", "The ramp, the deck"),
                         n("Pulling away", .onTheWay, "window", "The wake behind\(away)")]
            between = [n("Open water", .onTheWay, "window", "Open water, the coast sliding past"),
                       n("You in the wind", .reaction, nil, "Your face in the wind on deck")]
            arrival = [n("Coming in", .onTheWay, "pulling-in", "The shore getting closer\(into)"),
                       n("Welcome sign", .bRoll, "local", "The first sign\(inTo)")]
        case .car:
            departure = [n("Loading up", .onTheWay, "getting-going", "Bags in the boot, the first turn of the key"),
                         n("Pulling out", .onTheWay, "road-ahead", "The first stretch of road\(leaving)")]
            between = [n("Road ahead", .onTheWay, "road-ahead", "From the passenger seat"),
                       n("Side mirror", .detail, "object", "The road behind in the mirror"),
                       n("Car passing", .fromOutside, "yours", "Your car driving through the view", on: .tripod),
                       n("You by the car", .wide, "human-scale", "You by the car on an empty road")]
            arrival = [n("Driving in", .onTheWay, "pulling-in", "The road\(into)"),
                       n("Welcome sign", .bRoll, "local", "The town sign or the first sign\(inTo)")]
        }
        func stopped(_ rows: [ShotRow], _ section: ListSection) -> OutingPart {
            let stop = journeyStop(section)
            let rows = rows.map { row -> ShotRow in
                var copy = row
                copy.stop = stop
                copy.section = section.rawValue
                return copy
            }
            return OutingPart(title: section.title(for: .trip), rows: rows, section: section)
        }

        let outbound = masterList ? departure.filter { $0.shot != .home && $0.name != "Loading up" } : departure
        return [stopped(outbound, .departure), stopped(between, .between), stopped(arrival, .arrival)]
    }




    static let ideas: [OutingKind] = [
        OutingKind(id: "skit", category: .idea, title: "Skit", line: "A joke line and a bit of acting, like R46 or R47",
                   symbol: "theatermasks.fill", tripType: .general, parts: []),
        OutingKind(id: "recreation", category: .idea, title: "Scene recreation",
                   line: "A famous film moment acted out, like R21 or R40", symbol: "film.fill", tripType: .general,
                   parts: []),
        OutingKind(id: "talk", category: .idea, title: "Talk at home", line: "A script read to camera, like T04 or T18",
                   symbol: "text.bubble.fill", tripType: .general, parts: []),
        OutingKind(id: "other", category: .idea, title: "Something else", line: "Any other piece you plan",
                   symbol: "lightbulb.fill", tripType: .general, parts: [])
    ]


    static let beatChoices: [ShotRow] = [
        ShotRow(shot: .wide, role: "establishing"), ShotRow(shot: .wide, role: "human-scale"), ShotRow(shot: .tele),
        ShotRow(shot: .walkaway, role: "into-view"), ShotRow(shot: .moment, role: "with-place"),
        ShotRow(shot: .moment, role: "together"), ShotRow(shot: .pov, role: "approach"), ShotRow(shot: .pov, role: "through"),
        ShotRow(shot: .follow), ShotRow(shot: .reaction), ShotRow(shot: .slomo, role: "you"),
        ShotRow(shot: .detail, role: "hands"), ShotRow(shot: .bRoll, role: "people"),
        ShotRow(shot: .fromOutside, role: "yours"), ShotRow(shot: .talk, variant: 0)
    ]
}



extension Trip {

    var isOuting: Bool { category != nil }

    var outingKind: OutingKind? {
        category.flatMap { OutingKinds.kind(kind, in: $0) }
    }





    var listParts: [OutingPart] {
        let parts = allListParts
        guard let gear else { return parts }
        return parts.compactMap { part in
            let rows = part.rows.filter { row in

                guard row.shotLine == nil, let key = row.mount.gearKey, !gear.contains(key) else { return true }
                return !listTakes(of: row).isEmpty
            }
            guard !rows.isEmpty else { return nil }
            return OutingPart(title: part.title, rows: rows, section: part.section, spot: part.spot)
        }
    }


    var allListParts: [OutingPart] {
        guard let kind = outingKind else { return [] }
        if category == .trip {
            let parts = OutingKinds.journey(journeyKind, from: journeyFrom ?? "", to: journeyTo ?? "",
                                            masterList: usesMasterList)
            guard usesMasterList else { return parts }

            let before = OutingPart(title: ListSection.beforeYouLeave.title(for: .trip),
                                    rows: MasterList.beforeYouLeave(couple: isCouple), section: .beforeYouLeave)
            let home = OutingPart(title: ListSection.headingHome.title(for: .trip),
                                  rows: MasterList.headingHome(mode: homeMode, passenger: passenger == true),
                                  section: .headingHome)
            return [before] + parts + [home]
        }
        if category == .idea {
            return []
        }
        if isMasterSpot {
            return masterSpotParts
        }
        let base = Self.split(kind.parts, spot: nil)
        var parts = base
        for (index, added) in (spots ?? []).enumerated() {
            let number = index + 1

            var travel = base.filter { $0.section == .travel && $0.title != "Getting there" }
            if travel.isEmpty {
                travel = [OutingPart(title: "On the way", rows: OutingKinds.foundSpotTravel, section: .travel)]
            }
            parts += travel.map { Self.moved($0, to: number, title: $0.title) }
            if added.main {
                parts += base.filter { $0.section == .spot }.map { Self.moved($0, to: number, title: $0.title) }
            } else {
                let rows = kind.addMore?.rows ?? OutingKinds.foundSpotRows
                parts.append(Self.moved(OutingPart(title: added.name, rows: rows, section: .spot), to: number,
                                        title: added.name))
            }
        }
        return parts
    }


    var journeyKind: JourneyMode {
        journeyMode.flatMap { JourneyMode(rawValue: $0) } ?? .plane
    }


    private static func split(_ parts: [OutingPart], spot: Int?) -> [OutingPart] {
        var result: [OutingPart] = []
        for part in parts {
            for section in ListSection.allCases {
                let rows = part.rows.filter { OutingKinds.section(of: $0, inPart: part.title) == section }
                    .map { row -> ShotRow in
                        var copy = row
                        copy.stop = spot
                        copy.section = section.rawValue
                        return copy
                    }
                if !rows.isEmpty {
                    result.append(OutingPart(title: part.title, rows: rows, section: section, spot: spot))
                }
            }
        }
        return result
    }


    private static func moved(_ part: OutingPart, to spot: Int, title: String) -> OutingPart {
        let rows = part.rows.map { row -> ShotRow in
            var copy = row
            copy.stop = spot
            copy.section = part.section.rawValue
            return copy
        }
        return OutingPart(title: title, rows: rows, section: part.section, spot: spot)
    }


    func spotName(_ number: Int?) -> String {
        guard let number else { return detail ?? place }
        let added = spots ?? []
        return added.indices.contains(number - 1) ? added[number - 1].name : "Spot \(number + 1)"
    }


    func extras(in section: ListSection, spot: Int?) -> [ShotRow] {
        if category == .trip {

            guard section == .bRoll else { return [] }
            return OutingKinds.journeyBRoll.map { row -> ShotRow in
                var copy = row
                copy.stop = OutingKinds.journeyStop(.bRoll)
                copy.section = section.rawValue
                return copy
            }
        }
        guard let kind = outingKind, category != .idea else { return [] }
        var rows = kind.extras.filter { OutingKinds.section(ofExtra: $0) == section }
        if section == .travel {
            rows += OutingKinds.roadShots
        }
        let listed = Set(listRows.filter { $0.stop == spot }.map { $0.plainKey })
        return rows.filter { !listed.contains($0.plainKey) }.map { row -> ShotRow in
            var copy = row
            copy.stop = spot
            copy.section = section.rawValue
            return copy
        }
    }


    func anotherTakes(in section: ListSection, spot: Int?) -> [Clip] {
        let stop = category == .trip ? OutingKinds.journeyStop(section) : spot
        return clips.filter { $0.extra == true && $0.section == section.rawValue && $0.stop == stop }
    }

    var listRows: [ShotRow] {
        listParts.flatMap { $0.rows }
    }



    func listTakes(of row: ShotRow) -> [Clip] {
        if row.shotLine != nil {
            return lineTakes(of: row)
        }
        return allTakes.filter { take in
            guard take.shot == row.shot.rawValue, take.countsAsCoverage, take.idea == nil, take.theirs != true,
                  take.extra != true,
                  (take.stop ?? 0) == (row.stop ?? 0) else { return false }
            if let half = row.half {
                return row.shot.variants.indices.contains(half) && take.variant == row.shot.variants[half]
            }
            if let variant = row.variant {
                return row.shot.variants.indices.contains(variant) && take.variant == row.shot.variants[variant]
            }
            return take.roleID == row.role
        }
    }


    func listIsAway(_ row: ShotRow) -> Bool {
        day(1).notToday?.contains(row.key) == true && listTakes(of: row).isEmpty
    }


    func listStatus(of row: ShotRow) -> RowStatus {
        if !listTakes(of: row).isEmpty {
            return .progress(done: 1, target: 1)
        }
        if listIsAway(row) {
            return .notToday
        }
        return .progress(done: 0, target: 1)
    }


    var listTarget: Int {
        countedRows.filter { !listIsAway($0) }.count
    }

    var listDone: Int {
        countedRows.filter { !listTakes(of: $0).isEmpty }.count
    }

    var listAwayCount: Int {
        countedRows.filter { listIsAway($0) }.count
    }


    func listMinutesLeft(_ rows: [ShotRow]) -> Int {
        let left = rows.filter { listTakes(of: $0).isEmpty && !listIsAway($0) }
        return Int((left.reduce(0) { $0 + $1.secondsPerTake } / 60).rounded(.up))
    }


    var progressLine: String {
        if isShoot { return shootProgressLine }
        if isOuting {
            if category == .idea {
                let beats = self.beats ?? []
                return beats.isEmpty ? "No shots yet" : "\(beats.count) \(beats.count == 1 ? "shot" : "shots")"
            }
            if usesMasterList {

                let minutes = minutesLeft(countedRows)
                return minutes == 0 ? "All done" : "about \(minutes) min"
            }
            return "\(listDone) of \(listTarget)"
        }
        return "\(doneTotal) of \(targetTotal)"
    }

    var isComplete: Bool {
        if isShoot { return shoot != nil && essentialsFilmed }
        if isOuting {
            return category != .idea && listTarget > 0 && listDone >= listTarget
        }
        return targetTotal > 0 && doneTotal >= targetTotal
    }


    var lastActivity: Date {
        max(createdAt, clips.map { $0.recordedAt }.max() ?? createdAt)
    }



    var isOn: Bool {
        false
    }


    func tripDay(at date: Date = Date()) -> Int {
        var calendar = Calendar.current
        calendar.timeZone = .current
        let start = calendar.startOfDay(for: createdAt)
        let end = calendar.startOfDay(for: endedAt ?? date)
        return (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1
    }


    var outingLine: String {
        if isShoot { return shootLine }
        guard let category else {
            return ["Trip", regionLine].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        var pieces = [category.title]
        if category == .trip {

            pieces.append(journeyKind.title)
            if let conditions = journeyConditions, !conditions.isEmpty {
                pieces.append(conditions)
            }
            return pieces.joined(separator: " · ")
        }
        if let kind = outingKind {
            pieces.append(kind.title)
        }
        if let added = spots, !added.isEmpty {
            pieces.append("+\(added.count) \(added.count == 1 ? "spot" : "spots")")
        }
        if let town, !town.isEmpty {
            pieces.append(town)
        } else if !country.isEmpty {
            pieces.append(country)
        }
        return pieces.joined(separator: " · ")
    }

    var outingSymbol: String {
        if isShoot { return quickDay != nil ? "record.circle" : "list.bullet" }
        if category == .trip {
            return journeyKind.symbol
        }
        return outingKind?.symbol ?? category?.symbol ?? "map.fill"
    }
}
