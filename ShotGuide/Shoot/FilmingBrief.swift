import Foundation


enum FilmingBrief {
    struct Import {
        var name: String
        var plan: ShootPlan
        var warnings: [String]
    }


    enum Problem: LocalizedError {
        case invalid([String])

        var messages: [String] {
            switch self {
            case .invalid(let messages): return messages
            }
        }

        var errorDescription: String? {
            messages.joined(separator: "\n")
        }
    }

    private static let framing: [(key: String, allowed: [String])] = [
        ("orientation", ["portrait", "landscape"]),
        ("text_space", ["top", "bottom", "left", "right"]),
        ("subject", ["left", "centre", "right"])
    ]
    private static let kinds = ["talk", "voiceover", "line"]

    static func read(data: Data, catalogue: ShotCatalogue) throws -> Import {
        try read(data: data, catalogue: catalogue, guides: nil)
    }


    static func read(data: Data, catalogue: ShotCatalogue, guides: ShootGuides?) throws -> Import {
        guard var text = String(data: data, encoding: .utf8) else {
            throw Problem.invalid(["The file is not UTF-8 text."])
        }
        if text.unicodeScalars.first == "\u{FEFF}" {
            text.unicodeScalars.removeFirst()
        }
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
        } catch {
            throw Problem.invalid([notJSON(error)])
        }
        var errors: [String] = []
        var warnings: [String] = []
        check(parsed, catalogue: catalogue, guides: guides, errors: &errors, warnings: &warnings)
        guard errors.isEmpty, let brief = parsed as? [String: Any] else {
            throw Problem.invalid(errors)
        }
        return Import(name: brief["name"] as? String ?? "", plan: plan(from: brief, catalogue: catalogue),
                      warnings: warnings)
    }

    private static func notJSON(_ error: Error) -> String {
        let detail = (error as NSError).userInfo["NSDebugDescription"] as? String ?? ""
        if let found = detail.range(of: "line [0-9]+, column [0-9]+", options: .regularExpression) {
            return "The file is not valid JSON (\(detail[found]))."
        }
        return "The file is not valid JSON."
    }



    private static func isBool(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func bool(_ value: Any?) -> Bool? {
        guard let value, isBool(value) else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    private static func number(_ value: Any?) -> Double? {
        guard let value, !isBool(value), let number = value as? NSNumber else { return nil }
        return number.doubleValue
    }


    private static func whole(_ value: Any?) -> Int? {
        guard let value, !isBool(value), let number = value as? NSNumber,
              !CFNumberIsFloatType(number as CFNumber) else { return nil }
        return number.intValue
    }


    private static func words(_ value: Any?) -> String? {
        guard let text = value as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }


    private static func given(_ value: Any?) -> Any? {
        guard let value, !(value is NSNull) else { return nil }
        return value
    }

    private static func say(_ value: Any?) -> String {
        guard let value = given(value) else { return "null" }
        return "\(value)"
    }



    private static func check(_ parsed: Any, catalogue: ShotCatalogue, guides: ShootGuides?,
                              errors: inout [String], warnings: inout [String]) {
        guard let brief = parsed as? [String: Any] else {
            errors.append("This file is not a filming brief.")
            return
        }
        guard brief["schema"] as? String == "shot-guide-brief" else {
            errors.append("This file is not a Shot Guide filming brief (schema should be \"shot-guide-brief\").")
            return
        }
        guard let version = whole(brief["schema_version"]), version >= 1 else {
            errors.append("The brief has no valid schema_version.")
            return
        }
        if version > 1 {
            errors.append("This brief was made for a newer Shot Guide (version \(version)). "
                          + "Update the app, then import it again.")
            return
        }
        let id = brief["brief_id"] as? String ?? ""
        if id.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) == nil {
            errors.append("brief_id is missing, or uses characters other than letters, digits, - and _.")
        }
        if words(brief["name"]) == nil {
            errors.append("The brief needs a name.")
        }
        for key in ["project_id", "story_id", "objective", "made", "notes"] {
            if let value = brief[key], !(value is String) {
                errors.append("\(key) must be text.")
            }
        }
        if let guides {
            let context = given(brief["context"])
            let guide = guides.contexts.first { $0.id == context as? String }
            if context != nil && guide == nil {
                warnings.append("Unknown kind of shoot \"\(say(context))\".")
            }
            if let sub = given(brief["sub"]) {
                let known = guide?.subs.contains { $0.id == sub as? String } ?? false
                if !known { warnings.append("Unknown sub-type \"\(say(sub))\".") }
            }
        }
        for key in ["people", "minutes"] {
            if let value = given(brief[key]), (whole(value) ?? 0) <= 0 {
                errors.append("\(key) must be a whole number above zero.")
            }
        }
        if let gear = brief["gear"], !(gear is [String]) {
            errors.append("gear must be a list of words.")
        }

        var refs: [String: Set<String>] = [:]
        for (key, word) in [("locations", "location"), ("scripts", "script")] {
            var ids: Set<String> = []
            defer { refs[word] = ids }
            guard let rows = (brief[key] ?? [Any]()) as? [Any] else {
                errors.append("\(key) must be a list.")
                continue
            }
            for (place, value) in rows.enumerated() {
                guard let row = value as? [String: Any], let own = row["id"] as? String, !own.isEmpty else {
                    errors.append("\(word.capitalized) \(place + 1) needs an id.")
                    continue
                }
                if ids.contains(own) {
                    errors.append("Two \(key) share the id \"\(own)\".")
                }
                ids.insert(own)
                if word == "location" {
                    if words(row["name"]) == nil {
                        errors.append("Location \"\(own)\" needs a name.")
                    }
                    for (axis, limit) in [("latitude", 90.0), ("longitude", 180.0)] {
                        if let value = row[axis] {
                            if let degrees = number(value), abs(degrees) <= limit { continue }
                            errors.append("Location \"\(own)\" has an impossible \(axis).")
                        }
                    }
                } else {
                    if words(row["title"]) == nil || words(row["text"]) == nil {
                        errors.append("Script \"\(own)\" needs a title and text.")
                    }
                    if !kinds.contains(row["kind"] as? String ?? "") {
                        errors.append("Script \"\(own)\" kind must be talk, voiceover or line.")
                    }
                }
            }
        }

        guard let shots = brief["shots"] as? [Any], (1...60).contains(shots.count) else {
            errors.append("A brief needs between 1 and 60 shots.")
            return
        }
        var seen: Set<String> = []
        var anyRequired = false
        for (place, value) in shots.enumerated() {
            guard let shot = value as? [String: Any] else {
                errors.append("Shot \(place + 1) is not written correctly.")
                continue
            }
            let item = shot["item"]
            let text = words(item)
            var name = text.map { "Shot \"\($0)\"" } ?? "Shot \(place + 1)"
            if text == nil && whole(item) == nil {
                errors.append("Shot \(place + 1) needs an item name.")
            } else {
                let own = text ?? "\(whole(item) ?? 0)"
                if seen.contains(own) {
                    errors.append("Two shots share the item \"\(own)\".")
                } else {
                    seen.insert(own)
                    name = "Shot \"\(own)\""
                }
            }
            if let required = bool(shot["required"]) {
                if required { anyRequired = true }
            } else {
                errors.append("\(name): say whether it is required (true or false).")
            }
            if let level = given(shot["level"]), !["supporting", "creative"].contains(level as? String ?? "") {
                errors.append("\(name): level must be supporting or creative.")
            }
            if let written = shot["shot"] {
                if written is NSNull {
                    if words(shot["title"]) == nil {
                        errors.append("\(name): a custom shot needs a title.")
                    }
                } else if let ref = words(written) {
                    if catalogue.resolve(ref) == nil {
                        warnings.append("\(name): \"\(ref)\" is not in this catalogue, so it is shown as a custom shot.")
                    }
                } else {
                    errors.append("\(name): shot must be a catalogue id or null.")
                }
            } else {
                errors.append("\(name): give a catalogue shot, or null for a custom one.")
            }
            for key in ["title", "instructions"] {
                if let value = given(shot[key]), !(value is String) {
                    errors.append("\(name): \(key) must be text.")
                }
            }
            if let instructions = shot["instructions"] as? String, instructions.unicodeScalars.count > 200 {
                errors.append("\(name): instructions are \(instructions.unicodeScalars.count) characters; "
                              + "the limit is 200.")
            }
            for key in ["location", "script"] {
                if let value = given(shot[key]) {
                    if let own = value as? String, refs[key]?.contains(own) == true { continue }
                    errors.append("\(name): there is no \(key) called \"\(say(value))\".")
                }
            }
            if let value = given(shot["record_s"]), (number(value) ?? 0) <= 0 {
                errors.append("\(name): record_s must be a number of seconds above zero.")
            }
            if let value = given(shot["framing"]) {
                guard let frame = value as? [String: Any] else {
                    errors.append("\(name): framing is not written correctly.")
                    continue
                }
                for rule in framing {
                    if let chosen = given(frame[rule.key]), !rule.allowed.contains(chosen as? String ?? "") {
                        let list = rule.allowed.joined(separator: ", ")
                        errors.append("\(name): framing \(rule.key) must be one of \(list).")
                    }
                }
                if let note = given(frame["note"]), !(note is String) {
                    errors.append("\(name): the framing note must be text.")
                }
            }
        }
        if errors.isEmpty && !anyRequired {
            warnings.append("No shot is marked required, so the shoot counts as complete straight away.")
        }
    }




    private static func plan(from brief: [String: Any], catalogue: ShotCatalogue) -> ShootPlan {
        let gear = Set(brief["gear"] as? [String] ?? [])
        let gearKnown = brief["gear"] != nil
        let people = whole(brief["people"]) ?? 1
        var items: [ShootItem] = []
        var previous: String? = nil
        for value in brief["shots"] as? [Any] ?? [] {
            guard let shot = value as? [String: Any] else { continue }
            let written = shot["shot"] as? String
            let found = written.flatMap { catalogue.resolve($0) }
            let level = bool(shot["required"]) == true ? "essential" : (words(shot["level"]) ?? "supporting")
            let title = words(shot["title"]) ?? found?.name ?? written ?? ""
            var setup = "handheld"
            var prop = false
            if let found {
                if gearKnown {
                    let held = ShootPlanner.setup(of: found.shot, gear: gear, people: people)
                    setup = held.name
                    prop = held.prop
                } else {
                    setup = found.shot.setup
                }
            }
            let recordS = number(shot["record_s"])
            var length = recordS ?? found?.shot.film.lengthS ?? 30
            if length == 0 { length = 30 }
            let setting: Double = setup == previous ? 0.15 : ShootPlanner.setupMinutes(setup)
            let cost = setting + length / 60 + ShootPlanner.resetMinutes
            previous = setup

            let frame = shot["framing"] as? [String: Any] ?? [:]
            var notes: [String] = []
            if let found,
               let missing = ShootPlanner.missing(found.needsExtra, gear: gear, people: people, gearKnown: gearKnown) {
                notes.append(missing)
            }
            if let note = words(frame["note"]) { notes.append(note) }
            if let space = words(frame["text_space"]) { notes.append("Leave room for words at the \(space)") }
            if let subject = words(frame["subject"]) {
                notes.append(subject == "centre" ? "Keep the subject in the centre" : "Keep the subject on the \(subject)")
            }

            let itemName = shot["item"] as? String ?? "\(whole(shot["item"]) ?? 0)"
            var item = ShootItem(id: itemName, ref: found?.ref, title: title, level: level, when: "main",
                                 covers: title, setup: setup, propPhone: prop,
                                 minutes: ShootPlanner.rounded(cost))
            item.location = shot["location"] as? String
            item.script = shot["script"] as? String
            item.instructions = shot["instructions"] as? String
            item.note = notes.isEmpty ? nil : notes.joined(separator: ". ")
            item.recordS = recordS
            item.orientation = frame["orientation"] as? String
            items.append(item)
        }

        var out = ShootPlan(source: "planned", context: brief["context"] as? String, sub: brief["sub"] as? String,
                            gear: gear.sorted(), people: people, light: "day")
        out.items = items
        out.minutes = ShootPlanner.rounded(items.reduce(0) { $0 + $1.minutes })
        out.places = (brief["locations"] as? [[String: Any]] ?? []).map { row in
            ShootPlace(id: row["id"] as? String ?? "", name: row["name"] as? String ?? "",
                       notes: row["notes"] as? String)
        }
        out.scripts = (brief["scripts"] as? [[String: Any]] ?? []).map { row in
            ShootScript(id: row["id"] as? String ?? "", title: row["title"] as? String ?? "",
                        kind: row["kind"] as? String ?? "line", text: row["text"] as? String ?? "")
        }
        out.objective = brief["objective"] as? String
        out.notes = brief["notes"] as? String
        out.briefID = brief["brief_id"] as? String
        out.projectID = brief["project_id"] as? String
        out.storyID = brief["story_id"] as? String
        return out
    }
}
