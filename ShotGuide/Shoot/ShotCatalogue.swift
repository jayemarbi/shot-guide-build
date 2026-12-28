import Foundation


extension KeyedDecodingContainer {
    func soft<T: Decodable>(_ key: Key) -> T? {
        try? decodeIfPresent(T.self, forKey: key)
    }

    func soft<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        soft(key) ?? fallback
    }
}


struct FilmSpec: Decodable, Hashable {
    var native = false
    var shot = "MOMENT"
    var role: String? = nil
    var variant: String? = nil

    var lens = "wide"
    var fps = 30

    var mount = "handheld"
    var timeLapse = false

    var lengthS: Double? = nil
    var stopByItself = false

    enum CodingKeys: String, CodingKey {
        case native, shot, role, variant, lens, fps, mount
        case timeLapse = "time_lapse"
        case lengthS = "length_s"
        case stopByItself = "stop_by_self"
    }
}

extension FilmSpec {
    init(from decoder: Decoder) {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        native = c.soft(.native, native)
        shot = c.soft(.shot, shot)
        role = c.soft(.role)
        variant = c.soft(.variant)
        lens = c.soft(.lens, lens)
        fps = c.soft(.fps, fps)
        mount = c.soft(.mount, mount)
        timeLapse = c.soft(.timeLapse, timeLapse)
        lengthS = c.soft(.lengthS)
        stopByItself = c.soft(.stopByItself, stopByItself)
    }
}


struct NamedVariation: Decodable, Hashable {
    let key: String
    let name: String
    let oneLine: String
    let steps: [String]
    let contexts: [String]
    let needsExtra: String?
    let safety: String
    let light: String?
    let evidenceLabel: String

    enum CodingKeys: String, CodingKey {
        case key, name, steps, contexts, safety, light
        case oneLine = "one_line"
        case needsExtra = "needs_extra"
        case evidenceLabel = "evidence_label"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        name = try c.decode(String.self, forKey: .name)
        oneLine = c.soft(.oneLine, "")
        steps = c.soft(.steps, [])
        contexts = c.soft(.contexts, [])
        needsExtra = c.soft(.needsExtra)
        safety = c.soft(.safety, "")
        light = c.soft(.light)
        evidenceLabel = c.soft(.evidenceLabel, "")
    }
}


struct CatalogueShot: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let oneLine: String
    let objective: String
    let category: String
    let steps: [String]
    let expandedSteps: [String]
    let equipment: [String]
    let record: String
    let solo: String
    let mistakes: [String]
    let safety: String
    let variations: [String]
    let contexts: [String]
    let position: String
    let height: String
    let movement: String
    let subject: String
    let evidenceLabel: String

    let clips: [String]
    let needsExtra: String?
    let setup: String
    let setupAlone: String

    let planS: Double

    let places: [String]?

    let light: String
    let film: FilmSpec
    let landscapeOption: Bool
    let appStatus: String
    let masterLines: [String]
    let namedVariations: [NamedVariation]

    enum CodingKeys: String, CodingKey {
        case id, name, objective, category, steps, equipment, record, solo, mistakes, safety, variations, contexts
        case position, height, movement, subject, clips, setup, places, light, film, use, app
        case oneLine = "one_line"
        case expandedSteps = "expanded_steps"
        case evidenceLabel = "evidence_label"
        case needsExtra = "needs_extra"
        case setupAlone = "setup_alone"
        case planS = "plan_s"
        case namedVariations = "named_variations"
    }

    private enum UseKeys: String, CodingKey {
        case landscapeOption = "landscape_option"
    }

    private enum AppKeys: String, CodingKey {
        case status
        case masterLines = "master_lines"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        oneLine = c.soft(.oneLine, "")
        objective = c.soft(.objective, "")
        category = c.soft(.category, "")
        steps = c.soft(.steps, [])
        expandedSteps = c.soft(.expandedSteps, [])
        equipment = c.soft(.equipment, [])
        record = c.soft(.record, "")
        solo = c.soft(.solo, "")
        mistakes = c.soft(.mistakes, [])
        safety = c.soft(.safety, "")
        variations = c.soft(.variations, [])
        contexts = c.soft(.contexts, [])
        position = c.soft(.position, "")
        height = c.soft(.height, "")
        movement = c.soft(.movement, "")
        subject = c.soft(.subject, "")
        evidenceLabel = c.soft(.evidenceLabel, "")
        clips = c.soft(.clips, [])
        needsExtra = c.soft(.needsExtra)
        let ownSetup: String = c.soft(.setup, "handheld")
        setup = ownSetup
        setupAlone = c.soft(.setupAlone, ownSetup)
        planS = c.soft(.planS, 30.0)
        places = c.soft(.places)
        light = c.soft(.light, "any")
        film = c.soft(.film, FilmSpec())
        namedVariations = c.soft(.namedVariations, [])

        let use = try? c.nestedContainer(keyedBy: UseKeys.self, forKey: .use)
        landscapeOption = use?.soft(.landscapeOption) ?? false
        let app = try? c.nestedContainer(keyedBy: AppKeys.self, forKey: .app)
        appStatus = app?.soft(.status) ?? "none"
        masterLines = app?.soft(.masterLines) ?? []
    }
}


struct ResolvedShot: Identifiable, Hashable {

    let ref: String
    let shot: CatalogueShot
    let variation: NamedVariation?

    var id: String { ref }
    var name: String { variation?.name ?? shot.name }
    var oneLine: String { variation?.oneLine ?? shot.oneLine }
    var steps: [String] { variation?.steps ?? shot.steps }
    var safety: String { variation?.safety ?? shot.safety }
    var needsExtra: String? {
        if let variation { return variation.needsExtra }
        return shot.needsExtra
    }
    var light: String { variation?.light ?? shot.light }
    var contexts: [String] { variation?.contexts ?? shot.contexts }
}


struct LibraryFilter: Equatable {

    var context: String? = nil
    var category: String? = nil
    var aloneOnly = false
    var noTripod = false
    var lowLight = false
}


struct ShotCatalogue: Decodable {
    let version: String
    let shots: [CatalogueShot]
    let categories: [String]
    private let contextNames: [String: String]
    private let index: [String: Int]

    static let empty = ShotCatalogue(version: "", shots: [], categories: [])

    private struct ContextName: Decodable {
        let id: String
        let name: String
    }

    enum CodingKeys: String, CodingKey {
        case shots, categories, contexts
        case version = "catalogue_version"
    }

    init(version: String, shots: [CatalogueShot], categories: [String], contextNames: [String: String] = [:]) {
        self.version = version
        self.shots = shots
        self.categories = categories
        self.contextNames = contextNames
        var index: [String: Int] = [:]
        for (place, shot) in shots.enumerated() {
            index[shot.id] = place
        }
        self.index = index
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let shots = try c.decode([CatalogueShot].self, forKey: .shots)
        let contexts: [ContextName] = c.soft(.contexts, [])
        var names: [String: String] = [:]
        for context in contexts {
            names[context.id] = context.name
        }
        self.init(version: c.soft(.version, ""), shots: shots, categories: c.soft(.categories, []), contextNames: names)
    }


    func resolve(_ ref: String) -> ResolvedShot? {
        let parts = ref.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let id = parts.first, let place = index[id] else { return nil }
        let shot = shots[place]
        let key = parts.count > 1 ? parts[1] : ""
        if key.isEmpty {
            return ResolvedShot(ref: ref, shot: shot, variation: nil)
        }
        guard let variation = shot.namedVariations.first(where: { $0.key == key }) else { return nil }
        return ResolvedShot(ref: ref, shot: shot, variation: variation)
    }


    var all: [ResolvedShot] {
        var out: [ResolvedShot] = []
        for shot in shots {
            out.append(ResolvedShot(ref: shot.id, shot: shot, variation: nil))
            for variation in shot.namedVariations {
                out.append(ResolvedShot(ref: shot.id + "+" + variation.key, shot: shot, variation: variation))
            }
        }
        return out
    }


    func search(_ text: String, filter: LibraryFilter) -> [ResolvedShot] {
        let words = Self.folded(text).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return all.filter { item in
            if let context = filter.context, !item.contexts.contains(context) { return false }
            if let category = filter.category, item.shot.category != category { return false }
            if filter.aloneOnly && ShootPlanner.needsPerson(item.needsExtra) { return false }
            if filter.noTripod {
                let setup = filter.aloneOnly ? item.shot.setupAlone : item.shot.setup
                if setup == "tripod" || ShootPlanner.needsTripod.contains(item.shot.id) { return false }
            }
            if filter.lowLight && item.light != "low" && item.light != "dark" { return false }
            if words.isEmpty { return true }
            var parts = [item.name, item.oneLine, item.shot.category]
            for id in item.contexts {
                parts.append(id.replacingOccurrences(of: "-", with: " "))
                if let name = contextNames[id] { parts.append(name) }
            }
            let hay = Self.folded(parts.joined(separator: " "))
            return words.allSatisfy { hay.contains($0) }
        }
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
