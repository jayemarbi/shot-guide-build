import Foundation


enum ShootPlanner {
    private struct Limits {
        let least: Int
        let most: Int
        let minutes: Double

        let longest: Double?

        let levels: [String]
    }

    private struct Need {
        let person: Bool
        let gear: String?
        let words: String
    }

    private struct Pick {
        let seq: Int
        let ref: String
        let level: String
        let when: String
        let covers: String
        let setup: String
        let prop: Bool

        let rec: Double
        let low: Bool
        let line: String?
        let alts: [String]
    }

    private static let levels = ["essential", "supporting", "creative"]
    private static let maxIdeas = 6
    static let resetMinutes = 0.15
    private static let sameSetupMinutes = 0.15
    static let needsTripod: Set<String> = ["SC-064", "SC-088"]
    static let needsGimbal: Set<String> = ["SC-091"]
    private static let lowInAnyDaylight: Set<String> = ["SC-003", "SC-033"]


    private static let needs: [String: Need] = [
        "Another person": Need(person: true, gear: nil, words: ""),
        "Other people": Need(person: true, gear: nil, words: ""),
        "Another person, or use the solo version": Need(person: false, gear: nil, words: ""),
        "Another person, or film it in two shots": Need(person: false, gear: nil, words: ""),
        "Another person and a second phone": Need(person: true, gear: "second-phone", words: "a second phone"),
        "Second phone": Need(person: false, gear: "second-phone", words: "a second phone"),
        "Something to hold the phone straight above": Need(person: false, gear: "overhead-mount",
                                                           words: "something to hold the phone straight above"),
        "A safe, legal high lookout": Need(person: false, gear: "high-lookout", words: "a safe, legal high lookout"),
        "Binoculars or a scope": Need(person: false, gear: "binoculars", words: "binoculars or a scope"),
        "A camera lens to reflect in": Need(person: false, gear: "camera-lens", words: "a camera lens to reflect in"),
        "A secure mount and strap": Need(person: false, gear: "secure-mount", words: "a secure mount and strap")
    ]

    private static func need(_ text: String) -> Need {
        let plain = text.components(separatedBy: " (").first ?? text
        return needs[plain] ?? Need(person: false, gear: plain, words: plain)
    }

    static func needsPerson(_ text: String?) -> Bool {
        guard let text, !text.isEmpty else { return false }
        return need(text).person
    }


    static func missing(_ text: String?, gear: Set<String>, people: Int, gearKnown: Bool = true) -> String? {
        guard let text, !text.isEmpty else { return nil }
        let wanted = need(text)
        if wanted.person && people < 2 { return "Needs another person" }
        if gearKnown, let item = wanted.gear, !gear.contains(item) { return "Needs " + wanted.words }
        return nil
    }


    static func reason(_ resolved: ResolvedShot, gear: Set<String>, people: Int, light: String) -> String? {
        if let missing = missing(resolved.needsExtra, gear: gear, people: people) { return missing }
        let id = resolved.shot.id
        if needsTripod.contains(id) && !gear.contains("tripod") { return "Needs the tripod" }
        if needsGimbal.contains(id) && !gear.contains("gimbal") { return "Needs the gimbal" }
        let want = resolved.light
        if want == "day" && light == "dark" { return "Needs daylight" }
        if want == "dark" && light != "dark" { return "Needs darkness" }
        if want == "low" && !(light == "golden" || (light == "day" && lowInAnyDaylight.contains(id))) {
            return "Best near sunrise or sunset"
        }
        return nil
    }



    static func setup(of shot: CatalogueShot, gear: Set<String>, people: Int) -> (name: String, prop: Bool) {
        var name = people < 2 ? shot.setupAlone : shot.setup
        if name == "gimbal" && !gear.contains("gimbal") && !needsGimbal.contains(shot.id) { name = "handheld" }
        return (name, name == "tripod" && !gear.contains("tripod"))
    }

    static func setupMinutes(_ setup: String) -> Double {
        setup == "tripod" || setup == "gimbal" ? 1.0 : 0.25
    }


    static func rounded(_ value: Double) -> Double {
        Double(String(format: "%.2f", value)) ?? value
    }


    static func line(for shot: CatalogueShot, context: String?) -> String? {
        context == "travel" && shot.appStatus == "exact" ? shot.masterLines.first : nil
    }


    private static func sum(_ values: [Double]) -> Double {
        var total = 0.0
        var lost = 0.0
        for value in values {
            let next = total + value
            if abs(total) >= abs(value) {
                lost += (total - next) + value
            } else {
                lost += (value - next) + total
            }
            total = next
        }
        return total + lost
    }

    private static func limits(_ mode: String) -> Limits {
        switch mode {
        case "standard":
            return Limits(least: 5, most: 8, minutes: 15, longest: 180, levels: ["essential", "supporting"])
        case "cinematic":
            return Limits(least: 8, most: 14, minutes: 40, longest: nil, levels: levels)
        default:
            return Limits(least: 3, most: 4, minutes: 6, longest: 90, levels: ["essential"])
        }
    }

    private static func rank(_ level: String) -> Int {
        levels.firstIndex(of: level) ?? levels.count
    }


    private static func slots(_ context: GuideContext, sub: String?) -> [GuideSlot] {
        var out = context.slots.filter { $0.sub == nil }
        var extra: [GuideSlot] = []
        if let sub {
            for row in context.slots where row.sub == sub {
                if let at = out.firstIndex(where: { $0.sub == nil && $0.covers == row.covers }) {
                    out[at] = row
                } else {
                    extra.append(row)
                }
            }
        }
        for level in levels {
            let add = extra.filter { $0.level == level }
            if add.isEmpty { continue }
            let own = rank(level)
            let at = out.firstIndex(where: { rank($0.level) >= own }) ?? out.count
            out.insert(contentsOf: add, at: at)
        }
        return out
    }


    private static func order(_ picks: [Pick], light: String) -> [Pick] {
        var out: [Pick] = []
        var previous: String? = nil
        for stage in ShootPlan.stages {
            var rest = picks.filter { $0.when == stage }
            if light == "golden" && stage == "main" {
                let low = rest.filter { $0.low }
                rest = rest.filter { !$0.low }
                out.append(contentsOf: low)
                if let last = low.last { previous = last.setup }
            }
            while let first = rest.first {
                let setup: String
                if let previous, rest.contains(where: { $0.setup == previous }) {
                    setup = previous
                } else {
                    setup = first.setup
                }
                out.append(contentsOf: rest.filter { $0.setup == setup })
                rest = rest.filter { $0.setup != setup }
                previous = setup
            }
            if let last = out.last { previous = last.setup }
        }
        return out
    }

    private static func costs(_ ordered: [Pick], moving: Bool) -> [Double] {
        var out: [Double] = []
        var previous: Pick? = nil
        for pick in ordered {
            var same = false
            if let previous {
                same = pick.setup == previous.setup && !(moving && pick.when != previous.when)
            }
            let setting: Double = same ? sameSetupMinutes : setupMinutes(pick.setup)
            out.append(setting + pick.rec + resetMinutes)
            previous = pick
        }
        return out
    }

    static func plan(context: String, sub: String?, mode: String, gear: Set<String>, people: Int, light: String,
                     lightEnd: String?, recent: Set<String>, catalogue: ShotCatalogue,
                     guides: ShootGuides) -> ShootPlan {
        var out = ShootPlan(source: "guided", context: context, sub: sub, mode: mode, gear: gear.sorted(),
                            people: people, light: light, lightEnd: lightEnd)
        guard let guide = guides.contexts.first(where: { $0.id == context }) else { return out }
        let limit = limits(mode)

        let moving = context == "travel" || context == "activity"
            || (context == "fitness" && (sub == nil || sub == "run" || sub == "cycle"))

        let rows = slots(guide, sub: sub).enumerated().sorted { a, b in
            let left = (rank(a.element.level), a.element.priority, a.offset)
            let right = (rank(b.element.level), b.element.priority, b.offset)
            return left < right
        }

        var used: Set<String> = []
        var picked: [Pick] = []
        for row in rows {
            let slot = row.element
            let atEnd = slot.when == "peak" || slot.when == "end"
            let now = atEnd ? (lightEnd ?? light) : light
            var refs = slot.shots
            if slot.level == "creative" {
                refs = refs.filter { !recent.contains($0) } + refs.filter { recent.contains($0) }
            }
            let fits = refs.filter { ref in
                guard !used.contains(ref), let found = catalogue.resolve(ref) else { return false }
                if let places = found.shot.places, !places.isEmpty {
                    guard let sub, places.contains(sub) else { return false }
                }
                if let longest = limit.longest, found.shot.planS > longest { return false }
                return reason(found, gear: gear, people: people, light: now) == nil
            }
            guard let first = fits.first, let found = catalogue.resolve(first) else { continue }
            used.insert(first)
            let held = setup(of: found.shot, gear: gear, people: people)
            picked.append(Pick(seq: row.offset, ref: first, level: slot.level, when: slot.when, covers: slot.covers,
                               setup: held.name, prop: held.prop, rec: found.shot.planS / 60,
                               low: found.shot.light == "low", line: line(for: found.shot, context: context),
                               alts: Array(fits.dropFirst())))
        }

        func inOrder(_ picks: [Pick]) -> [Pick] {
            order(picks.sorted { $0.seq < $1.seq }, light: light)
        }

        var core: [Pick] = []
        var more: [Pick] = []
        for pick in picked {
            var take = core.count < limit.least
            if !take && core.count < limit.most && limit.levels.contains(pick.level) {
                take = sum(costs(inOrder(core + [pick]), moving: moving)) <= limit.minutes + 1e-9
            }
            if take {
                core.append(pick)
            } else {
                more.append(pick)
            }
        }
        let ordered = inOrder(core)
        let spent = costs(ordered, moving: moving)

        func item(_ pick: Pick, minutes: Double) -> ShootItem {
            ShootItem(id: pick.ref, ref: pick.ref, level: pick.level, when: pick.when, covers: pick.covers,
                      setup: pick.setup, propPhone: pick.prop, minutes: rounded(minutes), line: pick.line,
                      alts: pick.alts.filter { !used.contains($0) })
        }

        out.items = zip(ordered, spent).map { item($0.0, minutes: $0.1) }
        out.ideas = more.prefix(maxIdeas).map { pick in
            var idea = item(pick, minutes: setupMinutes(pick.setup) + pick.rec + resetMinutes)
            if pick.level == "essential" { idea.level = "supporting" }
            return idea
        }
        out.minutes = rounded(sum(spent))
        return out
    }
}
