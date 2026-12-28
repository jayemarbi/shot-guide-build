import Foundation



struct ScoreFactor: Identifiable, Hashable {

    let id: String
    let title: String
    let line: String
    let low: String
    let high: String


    let counts: Bool
}




enum Scores {
    private static func factor(_ id: String, _ title: String, _ line: String, _ low: String, _ high: String,
                               counts: Bool = true) -> ScoreFactor {
        ScoreFactor(id: id, title: title, line: line, low: low, high: high, counts: counts)
    }



    static func onlyHere(_ line: String = "Could you get this anywhere else?") -> ScoreFactor {
        factor("only-here", "Only here", line, "One in every town", "Nowhere else on earth")
    }

    static func value(_ line: String = "Worth what it cost?") -> ScoreFactor {
        factor("value", "Value", line, "A rip-off", "A steal")
    }

    static let crowds = factor("crowds", "Crowds", "How busy it was", "Had it to yourselves", "Shoulder to shoulder",
                               counts: false)
    static let effort = factor("effort", "Effort to reach", "How hard it is to get to", "From the car park",
                               "An all-day mission", counts: false)

    static let onCamera = factor("on-camera", "On camera", "How it came out in the footage", "Flat",
                                 "Better than in person", counts: false)

    static func swimming(_ line: String) -> ScoreFactor {
        factor("swimming", "Swimming", line, "Don't go in", "Perfect swim")
    }

    static let walkIn = factor("walk-in", "The walk in", "Getting there on foot", "A chore", "A highlight itself")
    static let sunset = factor("sunset", "Sunset", "Sunset or sunrise, if you saw it", "Nothing to see", "Unreal")
    static let fun = factor("fun", "Fun", "How much you enjoyed it", "Wouldn't again", "Again, right now")

    static func setting(_ line: String = "Where it is and what's around it") -> ScoreFactor {
        factor("setting", "Setting", line, "Anywhere", "Spectacular")
    }

    static func views(_ line: String) -> ScoreFactor {
        factor("views", "Views", line, "Nothing much", "Unreal")
    }

    static func guide(_ line: String) -> ScoreFactor {
        factor("guide", "Guide", line, "Useless", "Made the day")
    }

    static func facilities(_ line: String, counts: Bool = true) -> ScoreFactor {
        factor("facilities", "Facilities", line, "Nothing", "Everything you need", counts: counts)
    }

    static func atmosphere(_ line: String) -> ScoreFactor {
        factor("atmosphere", "Atmosphere", line, "Flat", "Buzzing, or magic")
    }

    static let service = factor("service", "Service", "How you were looked after", "Rude or slow", "Faultless")
    static let comfort = factor("comfort", "Comfort", "Bed, warmth, how you slept", "An awful night", "Best sleep ever")
    static let privacy = factor("privacy", "Privacy", "How alone you were", "Neighbours everywhere", "Nobody for miles",
                                counts: false)

    static func price(_ low: String, _ high: String) -> ScoreFactor {
        factor("price", "Price", "What things cost", low, high, counts: false)
    }




    static func factors(category: OutingCategory?, kind: String?) -> [ScoreFactor] {
        let list: [ScoreFactor]
        switch category {
        case .spot:
            list = spot(kind ?? "")
        case .experience:
            list = experience(kind ?? "")
        case .stay:
            list = stay(kind ?? "")
        default:
            return []
        }
        return list + [onCamera]
    }

    private static func spot(_ kind: String) -> [ScoreFactor] {
        switch kind {
        case "hike":
            return [
                factor("payoff", "The payoff", "What's at the top or the end", "Nothing much", "Jaw-dropping"),
                factor("walk", "The walk", "Views and variety on the way", "A slog", "Every step's worth it"),
                factor("trail", "Trail", "Kept up and easy to follow", "Overgrown or lost", "A perfect path"),
                onlyHere(),
                factor("difficulty", "Difficulty", "How hard the walk is", "A stroll", "Brutal", counts: false),
                crowds,
            ]
        case "falls":
            return [
                factor("falls", "The falls", "Height, power, how they hit you", "A trickle", "Thundering"),
                walkIn,
                swimming("The pool at the bottom"),
                onlyHere(),
                effort,
                crowds,
            ]
        case "beach":
            return [
                factor("beach", "The beach", "Sand, water colour, setting", "Ordinary", "A postcard"),
                swimming("Clear, calm, safe water"),
                sunset,
                onlyHere(),
                facilities("Toilets, showers, shade, food", counts: false),
                crowds,
            ]
        case "lake":
            return [
                factor("water", "The water", "Colour, clarity, setting", "Murky", "Unreal colour"),
                swimming("Getting in"),
                walkIn,
                onlyHere(),
                effort,
                crowds,
            ]
        case "lookout":
            return [
                factor("views", "The view", "How far and how dramatic", "Meh", "Takes your breath away"),
                sunset,
                onlyHere(),
                effort,
                crowds,
            ]
        case "town":
            return [
                atmosphere("How it feels to wander"),
                factor("food", "Food and drink", "Eating and drinking around town", "Slim pickings", "Spoilt for choice"),
                factor("sights", "Sights", "Streets, buildings, things to see", "Nothing much", "Something everywhere"),
                factor("getting-around", "Getting around", "On foot or by transport", "A struggle", "Effortless"),
                onlyHere(),
                price("Cheap", "Eye-watering"),
                crowds,
            ]
        case "snow":
            return [
                factor("scenery", "Scenery", "The snowy views", "Grey slush", "A winter wonderland"),
                factor("snow", "The snow", "How much and how good", "Patchy ice", "Deep and fresh"),
                factor("fun", "Fun", "Sledding, skiing, snowballs", "Nothing to do", "Couldn't stop"),
                onlyHere(),
                factor("cold", "Cold", "How cold it was", "Mild", "Brutal", counts: false),
                crowds,
            ]
        case "drive":
            return [
                views("Along the way"),
                factor("stops", "Stops", "Pull-offs and lookouts worth stopping at", "None", "Can't stop stopping"),
                factor("road", "The road", "Fun to drive, in good shape", "Rough or scary", "A joy"),
                onlyHere(),
                factor("traffic", "Traffic", "How busy the road was", "Empty", "Bumper to bumper", counts: false),
            ]
        default:
            return [
                factor("wow", "Wow", "How much it impressed you", "Meh", "Speechless"),
                onlyHere(),
                value("Worth what it cost, if it cost anything"),
                effort,
                crowds,
            ]
        }
    }

    private static func experience(_ kind: String) -> [ScoreFactor] {
        switch kind {
        case "thrill":
            return [
                factor("rush", "The rush", "How hard the adrenaline hits", "Barely", "Heart through your chest"),
                fun,
                setting("Where you do it"),
                factor("crew", "Crew", "Briefing, safety, how looked-after you felt", "Sketchy", "Brilliant"),
                value("Worth what it cost, photos included"),
                onlyHere(),
                factor("scariness", "Scariness", "Nerves beforehand", "Not at all", "Legs shaking", counts: false),
            ]
        case "scenic":
            return [
                views("What you see from it"),
                factor("seat", "Your seat", "How well you could see", "Blocked or cramped", "Front row"),
                factor("commentary", "Commentary", "The guide or narration", "Dull", "Fascinating"),
                value(),
                onlyHere(),
                crowds,
            ]
        case "active":
            return [
                fun,
                setting("Where you do it"),
                guide("Teaching, knowledge, care"),
                factor("gear", "Gear", "What they gave you", "Worn out", "Top quality"),
                value(),
                onlyHere(),
                factor("fitness", "Fitness needed", "Who could do it", "Anyone", "Athletes only", counts: false),
                factor("thrill", "Thrill", "How much adrenaline", "Calm", "Wild", counts: false),
            ]
        case "animals":
            return [
                factor("animals", "The animals", "How many, how close, how good the sightings", "Barely saw any",
                       "Up close, and lots"),
                factor("ethics", "Ethics", "How well the animals are treated", "Uncomfortable", "Genuinely good for them"),
                guide("Knowledge and care"),
                setting("Their surroundings"),
                value(),
                onlyHere(),
                crowds,
            ]
        case "food":
            return [
                factor("food", "The food and drink", "How it tasted", "Forgettable", "Still thinking about it"),
                atmosphere("Setting, vibe, view"),
                service,
                value(),
                onlyHere("Local, and special to the place?"),
                price("Cheap eats", "A splurge"),
            ]
        case "culture":
            return [
                factor("interest", "Interest", "How interesting or moving", "Boring", "Unforgettable"),
                atmosphere("The feel of it"),
                factor("presentation", "Presentation", "How well it's told or put on", "Dry", "Brilliantly done"),
                value(),
                onlyHere(),
                crowds,
            ]
        case "relax":
            return [
                factor("relaxed", "How relaxed you felt", "Afterwards", "Wound up", "Melted"),
                setting("What's around you"),
                facilities("Clean, warm, towels, changing rooms"),
                value(),
                onlyHere(),
                crowds,
            ]
        default:
            return [fun, setting(), value(), onlyHere(), crowds]
        }
    }

    private static func stay(_ kind: String) -> [ScoreFactor] {
        switch kind {
        case "unique":
            return [
                factor("wow", "Wow", "How special it is", "Ordinary", "Once in a lifetime"),
                setting("The view and surroundings"),
                comfort,
                facilities("Bathroom, kitchen, hot tub"),
                factor("host", "Host", "Check-in, help, keeping in touch", "Absent", "Above and beyond"),
                value(),
                privacy,
            ]
        case "cabin":
            return [
                setting("The view and surroundings"),
                factor("cosiness", "Cosiness", "Fire, warmth, the feel", "Cold and bare", "Never want to leave"),
                comfort,
                facilities("Kitchen, bathroom, water"),
                value(),
                factor("getting-there", "Getting there", "How you reach it", "Park at the door", "Hike in",
                       counts: false),
                privacy,
            ]
        case "camping":
            return [
                setting("The view and surroundings"),
                factor("pitch", "The pitch", "Flat, sheltered, room", "A rocky slope", "The perfect spot"),
                facilities("Toilets, showers, water"),
                factor("quiet", "Quiet at night", "How well you could sleep", "Party next door", "Silence"),
                factor("night-sky", "Night sky", "The stars, if it was clear", "Washed out", "The Milky Way"),
                value(),
                crowds,
            ]
        case "van":
            return [
                factor("van", "The van", "Layout, bed, how it lives", "Cramped", "Home on wheels"),
                factor("kit", "Kit", "Kitchen, heating, power, water", "Basic", "Everything works"),
                factor("parked", "Where you parked", "That night's spot", "A car park", "A dream spot"),
                factor("drives", "How it drives", "On the road", "A handful", "Easy"),
                value(),
            ]
        case "hotel":
            return [
                factor("room", "The room", "Bed, size, design", "Tired", "Stunning"),
                views("From the room and around it"),
                factor("location", "Location", "For getting around", "Out of the way", "The perfect base"),
                facilities("Pool, spa, restaurant"),
                service,
                factor("breakfast", "Breakfast", "If it was included", "Sad", "Worth getting up for"),
                value(),
            ]
        default:
            return [comfort, setting(), value(), onlyHere(), privacy]
        }
    }




    static func estimate(_ scores: [String: Int], factors: [ScoreFactor]) -> Double? {
        let counting = factors.filter { $0.counts }
        var total = 0.0
        var weight = 0.0
        for (index, item) in counting.enumerated() {
            guard let score = scores[item.id], (1...10).contains(score) else { continue }
            let share = index == 0 ? 2.0 : 1.0
            total += Double(score) * share
            weight += share
        }
        guard weight > 0 else { return nil }
        return (total / weight * 10).rounded() / 10
    }


    static func text(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}

extension Trip {

    var isScored: Bool {
        category == .spot || category == .experience || category == .stay
    }

    var scoreFactors: [ScoreFactor] {
        isScored ? Scores.factors(category: category, kind: kind) : []
    }


    var scoreFacts: TripFacts {
        dayFacts(1) ?? TripFacts()
    }

    var scoreEstimate: Double? {
        Scores.estimate(scoreFacts.scores, factors: scoreFactors)
    }


    var rankScore: Double? {
        scoreFacts.rating ?? scoreEstimate
    }


    var scoresLine: String {
        let scores = scoreFacts.scores
        return scoreFactors.compactMap { item in scores[item.id].map { "\(item.title) \($0)" } }
            .joined(separator: " · ")
    }


    var scoreText: String? {
        guard isScored else { return nil }
        let facts = scoreFacts
        let scores = facts.scores
        var lines: [String] = []
        if let rating = facts.rating {
            lines.append("Your score: \(TripFacts.score(rating))/10"
                + (scoreEstimate.map { " (estimate from the scores \(Scores.text($0)))" } ?? ""))
        } else if let estimate = scoreEstimate {
            lines.append("Estimate from the scores: \(Scores.text(estimate))/10")
        }
        let good = scoreFactors.filter { $0.counts }.compactMap { item in scores[item.id].map { "\(item.title) \($0)" } }
        let like = scoreFactors.filter { !$0.counts }.compactMap { item in scores[item.id].map { "\(item.title) \($0)" } }
        if !good.isEmpty {
            lines.append("How good it was: " + good.joined(separator: ", "))
        }
        if !like.isEmpty {
            lines.append("What it's like: " + like.joined(separator: ", "))
        }
        let verdict = facts.verdict.trimmingCharacters(in: .whitespacesAndNewlines)
        if !verdict.isEmpty {
            lines.append("In one line: " + verdict)
        }
        return lines.isEmpty ? nil : (["Score"] + lines).joined(separator: "\n")
    }
}
