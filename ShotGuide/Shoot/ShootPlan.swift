import Foundation


struct ShootItem: Codable, Identifiable, Hashable {

    var id: String = ""
    var ref: String? = nil
    var title: String? = nil

    var level: String = "supporting"

    var when: String = "main"
    var covers: String = ""

    var setup: String = "handheld"
    var propPhone: Bool = false
    var minutes: Double = 0
    var line: String? = nil

    var alts: [String] = []
    var location: String? = nil
    var script: String? = nil
    var instructions: String? = nil
    var note: String? = nil
    var recordS: Double? = nil
    var orientation: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, ref, title, level, when, covers, setup, propPhone, minutes, line, alts
        case location, script, instructions, note, recordS, orientation
    }
}

extension ShootItem {
    init(from decoder: Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        id = c.soft(.id, id)
        ref = c.soft(.ref)
        title = c.soft(.title)
        level = c.soft(.level, level)
        when = c.soft(.when, when)
        covers = c.soft(.covers, covers)
        setup = c.soft(.setup, setup)
        propPhone = c.soft(.propPhone, propPhone)
        minutes = c.soft(.minutes, minutes)
        line = c.soft(.line)
        alts = c.soft(.alts, alts)
        location = c.soft(.location)
        script = c.soft(.script)
        instructions = c.soft(.instructions)
        note = c.soft(.note)
        recordS = c.soft(.recordS)
        orientation = c.soft(.orientation)
    }
}


struct ShootPlace: Codable, Identifiable, Hashable {
    var id: String = ""
    var name: String = ""
    var notes: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, notes
    }
}

extension ShootPlace {
    init(from decoder: Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        id = c.soft(.id, id)
        name = c.soft(.name, name)
        notes = c.soft(.notes)
    }
}


struct ShootScript: Codable, Identifiable, Hashable {
    var id: String = ""
    var title: String = ""

    var kind: String = "line"
    var text: String = ""

    enum CodingKeys: String, CodingKey {
        case id, title, kind, text
    }
}

extension ShootScript {
    init(from decoder: Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        id = c.soft(.id, id)
        title = c.soft(.title, title)
        kind = c.soft(.kind, kind)
        text = c.soft(.text, text)
    }
}


struct ShootPlan: Codable, Hashable {

    var source: String = "list"
    var context: String? = nil
    var sub: String? = nil

    var mode: String? = nil
    var gear: [String] = []
    var people: Int = 1

    var light: String? = nil
    var lightEnd: String? = nil

    var minutes: Double = 0
    var items: [ShootItem] = []

    var ideas: [ShootItem] = []

    var skipped: [String] = []
    var places: [ShootPlace] = []
    var scripts: [ShootScript] = []
    var objective: String? = nil
    var notes: String? = nil
    var briefID: String? = nil
    var projectID: String? = nil
    var storyID: String? = nil
    var currentPlace: String? = nil

    enum CodingKeys: String, CodingKey {
        case source, context, sub, mode, gear, people, light, lightEnd, minutes, items, ideas, skipped
        case places, scripts, objective, notes, briefID, projectID, storyID, currentPlace
    }


    static let stages = ["start", "way", "main", "peak", "end"]
}

extension ShootPlan {
    init(from decoder: Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        source = c.soft(.source, source)
        context = c.soft(.context)
        sub = c.soft(.sub)
        mode = c.soft(.mode)
        gear = c.soft(.gear, gear)
        people = c.soft(.people, people)
        light = c.soft(.light)
        lightEnd = c.soft(.lightEnd)
        minutes = c.soft(.minutes, minutes)
        items = c.soft(.items, items)
        ideas = c.soft(.ideas, ideas)
        skipped = c.soft(.skipped, skipped)
        places = c.soft(.places, places)
        scripts = c.soft(.scripts, scripts)
        objective = c.soft(.objective)
        notes = c.soft(.notes)
        briefID = c.soft(.briefID)
        projectID = c.soft(.projectID)
        storyID = c.soft(.storyID)
        currentPlace = c.soft(.currentPlace)
    }
}



extension ShootPlan {

    private func stage(of item: ShootItem) -> Int? {
        if source != "planned" {
            return Self.stages.firstIndex(of: item.when)
        }
        guard let location = item.location else { return nil }
        return places.firstIndex { $0.id == location }
    }

    private func latestStage(filmed: Set<String>) -> Int? {
        items.filter { filmed.contains($0.id) }.compactMap { stage(of: $0) }.max()
    }


    func next(filmed: Set<String>) -> ShootItem? {
        let done = filmed.union(skipped)
        let latest = latestStage(filmed: filmed)
        return items.first { item in
            if done.contains(item.id) { return false }
            if item.level != "essential", let latest, let own = stage(of: item), own < latest { return false }
            return true
        }
    }


    func isCovered(filmed: Set<String>) -> Bool {
        essentialsLeft(filmed: filmed).isEmpty
    }

    func essentialsLeft(filmed: Set<String>) -> [ShootItem] {
        items.filter { $0.level == "essential" && !filmed.contains($0.id) && !skipped.contains($0.id) }
    }

    mutating func skip(_ id: String) {
        guard items.contains(where: { $0.id == id }), !skipped.contains(id) else { return }
        skipped.append(id)
    }

    mutating func unskip(_ id: String) {
        skipped.removeAll { $0 == id }
    }


    mutating func swap(_ id: String, to ref: String, catalogue: ShotCatalogue) {
        guard let at = items.firstIndex(where: { $0.id == id }), let resolved = catalogue.resolve(ref) else { return }
        var item = items[at]
        let old = item.ref
        if old == ref { return }

        if source != "planned" {
            if items.contains(where: { $0.id == ref }) { return }
            item.id = ref
        } else {
            item.title = resolved.name
            item.covers = resolved.name
            item.instructions = nil
            item.note = nil
            item.recordS = nil
        }
        item.ref = ref
        var alts = item.alts.filter { $0 != ref }
        if let old, !alts.contains(old) { alts.insert(old, at: 0) }
        item.alts = alts
        fit(&item, to: resolved)
        items[at] = item
        ideas.removeAll { $0.ref == ref }
        skipped.removeAll { $0 == id || $0 == item.id }
        total()
    }


    mutating func add(_ ref: String, catalogue: ShotCatalogue, level: String = "supporting", filmed: Set<String> = []) {
        guard !items.contains(where: { $0.id == ref }), let resolved = catalogue.resolve(ref) else { return }
        var item: ShootItem
        if let idea = ideas.first(where: { $0.ref == ref }) {
            item = idea
        } else {
            item = ShootItem(id: ref, ref: ref, covers: resolved.name)
            if source == "planned" { item.title = resolved.name }
            fit(&item, to: resolved)
        }
        item.id = ref
        item.level = level
        if source == "planned" {
            item.location = currentPlace
        } else if let latest = latestStage(filmed: filmed), let own = stage(of: item), own < latest {
            item.when = Self.stages[latest]
        }
        var at = items.count
        if let own = stage(of: item) {
            if let last = items.lastIndex(where: { (stage(of: $0) ?? Int.max) <= own }) {
                at = last + 1
            } else {
                at = 0
            }
        }
        items.insert(item, at: at)
        ideas.removeAll { $0.ref == ref }
        skipped.removeAll { $0 == ref }
        total()
    }

    mutating func remove(_ id: String) {
        items.removeAll { $0.id == id }
        skipped.removeAll { $0 == id }
        total()
    }


    private func fit(_ item: inout ShootItem, to resolved: ResolvedShot) {
        let setup = ShootPlanner.setup(of: resolved.shot, gear: Set(gear), people: people)
        item.setup = setup.name
        item.propPhone = setup.prop
        item.minutes = ShootPlanner.rounded(ShootPlanner.setupMinutes(setup.name) + resolved.shot.planS / 60
                                            + ShootPlanner.resetMinutes)
        item.line = ShootPlanner.line(for: resolved.shot, context: context)
    }

    private mutating func total() {
        minutes = ShootPlanner.rounded(items.reduce(0) { $0 + $1.minutes })
    }
}
