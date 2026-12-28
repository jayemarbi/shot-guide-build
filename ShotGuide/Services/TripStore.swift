import Foundation





final class TripStore: ObservableObject {
    @Published private(set) var trips: [Trip] = []

    @Published private(set) var trimming: Set<UUID> = []

    @Published var trimNotice: String? = nil

    let documents: URL

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init() {
        documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: libraryURL, withIntermediateDirectories: true)
        load()
        fillTourSamples()

        Task { @MainActor in
            recoveredCount = await recoverOrphans()
        }
    }


    @Published var recoveredCount = 0





    @MainActor
    func recoverOrphans() async -> Int {
        var recovered = 0
        let fileManager = FileManager.default
        for trip in trips {
            let folder = folderURL(for: trip)
            guard let names = try? fileManager.contentsOfDirectory(atPath: folder.path) else { continue }
            var known = Set<String>()
            for clip in trip.clips {
                for name in [clip.fileName, clip.maskFileName, clip.captionsFileName, clip.songFile].compactMap({ $0 }) {
                    known.insert(name)
                }
            }
            let orphans = names.filter { name in
                let ext = (name as NSString).pathExtension.lowercased()
                return ["mov", "mp4", "m4v"].contains(ext) && !known.contains(name) && !name.hasPrefix(".")
                    && !name.hasPrefix(Self.songPrefix) && !name.hasSuffix("_mask.mov")
            }
            for name in orphans.sorted() {
                let url = folder.appendingPathComponent(name)
                guard let seconds = await Salvage.playableSeconds(url) else {
                    Salvage.setAside(url)
                    continue
                }

                let info = await MediaImporter.movieInfo(url)
                let attributes = try? fileManager.attributesOfItem(atPath: url.path)
                let date = info.date ?? (attributes?[.creationDate] as? Date) ?? Date()
                let latitude = info.latitude ?? trip.latitude
                let longitude = info.longitude ?? trip.longitude
                let day = trip.lastDayNumber
                let light = SunCalc.light(at: date, latitude: latitude, longitude: longitude)
                var clip = Clip(fileName: name, shot: ShotType.bRoll.rawValue,
                                take: nextTake(tripID: trip.id, shotName: ShotType.bRoll.rawValue, day: day),
                                variant: nil, recordedAt: date, timeZoneID: TimeZone.current.identifier,
                                durationSeconds: seconds, latitude: latitude, longitude: longitude,
                                light: light.label, lens: "Recovered", fps: info.fps,
                                resolution: info.resolution, inShot: false,
                                tags: light.tags + ["recovered"], favourite: false,
                                notes: "Recovered: the app closed while this was recording.", day: day)
                clip.section = "grab"
                clip.shotLine = "GRAB"
                clip.extra = true
                clip.stop = trip.currentPlace
                clip.recovered = true
                clip.interrupted = true
                addClip(clip, to: trip.id)
                recovered += 1
            }
        }
        return recovered
    }

    var libraryURL: URL {
        documents.appendingPathComponent("Library", isDirectory: true)
    }

    func folderURL(for trip: Trip) -> URL {
        documents.appendingPathComponent(trip.folderPath, isDirectory: true)
    }

    func trip(id: UUID) -> Trip? {
        trips.first { $0.id == id }
    }



    func load() {
        var found: [Trip] = []
        if let enumerator = FileManager.default.enumerator(at: libraryURL, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator where url.lastPathComponent == "trip.json" {
                if let data = try? Data(contentsOf: url), var trip = try? decoder.decode(Trip.self, from: data) {
                    ShootRecord.restore(&trip, from: url.deletingLastPathComponent())
                    found.append(trip)
                }
            }
        }
        trips = found.sorted { $0.createdAt > $1.createdAt }
    }

    private func write(_ trip: Trip) throws {
        let folder = folderURL(for: trip)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let json = try encoder.encode(trip)
        try json.write(to: folder.appendingPathComponent("trip.json"), options: .atomic)

        try ShootRecord.write(trip, to: folder)
        var others: [UUID: Trip] = [:]
        for other in trips where other.id != trip.id {
            others[other.id] = other
        }
        let csv = Self.catalogCSV(for: trip, others: others)
        try Data(csv.utf8).write(to: folder.appendingPathComponent("catalog.csv"), options: .atomic)
        let factsURL = folder.appendingPathComponent("facts.txt")
        if let text = factsText(for: trip) {
            try Data(text.utf8).write(to: factsURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: factsURL)
        }

        let costsURL = folder.appendingPathComponent("costs.csv")
        if let costs = Self.costsCSV(for: trip) {
            try Data(costs.utf8).write(to: costsURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: costsURL)
        }
    }

    private func replace(_ trip: Trip) {
        guard let index = trips.firstIndex(where: { $0.id == trip.id }) else { return }
        trips[index] = trip
        try? write(trip)

        if let parentID = trip.onTrip, let parent = self.trip(id: parentID) {
            try? write(parent)
        }
    }



    private func factsText(for trip: Trip) -> String? {
        let own = trip.factsText
        guard trip.category == .trip else { return own }
        let members = outings(on: trip.id)
        let costs = trip.allCosts + members.filter { $0.currency == trip.currency }.flatMap { $0.allCosts }
        guard !members.isEmpty, !costs.isEmpty else { return own }
        var lines = ["On this trip"] + members.map { "- \($0.place) (\($0.outingLine))" }
        lines += ["", "Spent, with them all: " + trip.totalLine(costs)]
        let elsewhere = members.filter { $0.currency != trip.currency && !$0.allCosts.isEmpty }
        if !elsewhere.isEmpty {
            lines.append("Plus costs in other currencies at " + elsewhere.map { $0.place }.joined(separator: ", ") + ".")
        }
        return [own?.trimmingCharacters(in: .newlines), lines.joined(separator: "\n")].compactMap { $0 }
            .joined(separator: "\n\n\n") + "\n"
    }



    @discardableResult
    func createTrip(place: String, fileCode: String, state: String, countryCode: String, continent: String,
                    town: String, latitude: Double?, longitude: Double?, type: TripType) throws -> Trip {
        let now = Date()
        let country = countryCode.isEmpty ? "" : GeoData.countryName(countryCode)
        let day = Self.dayString(now, timeZone: .current)
        let parents = [
            "Library",
            Self.safe(continent.isEmpty ? "Unknown continent" : continent),
            Self.safe(country.isEmpty ? "Unknown country" : country),
            Self.safe(state.isEmpty ? "Unknown state" : state)
        ]
        var folderName = Self.safe("\(day) \(place)")
        var relative = (parents + [folderName]).joined(separator: "/")
        var counter = 2
        while FileManager.default.fileExists(atPath: documents.appendingPathComponent(relative).path) {
            folderName = Self.safe("\(day) \(place) (\(counter))")
            relative = (parents + [folderName]).joined(separator: "/")
            counter += 1
        }
        let code = Self.fileCode(for: fileCode.isEmpty ? place : fileCode)
        var trip = Trip(
            place: place,
            fileCode: code,
            state: state,
            country: country,
            countryCode: countryCode,
            continent: continent,
            latitude: latitude,
            longitude: longitude,
            createdAt: now,
            folderPath: relative)
        let townName = town.trimmingCharacters(in: .whitespacesAndNewlines)
        trip.town = townName.isEmpty ? nil : townName
        trip.days = [TripDay(number: 1, startedAt: now, place: place, fileCode: code, type: type,
                             latitude: latitude, longitude: longitude)]
        try write(trip)
        trips.insert(trip, at: 0)
        return trip
    }

    func deleteTrip(_ id: UUID) {
        guard let trip = self.trip(id: id) else { return }
        try? FileManager.default.removeItem(at: folderURL(for: trip))
        trips.removeAll { $0.id == id }
    }




    var activeTrip: Trip? {
        trips.filter { $0.isOn }.max { $0.createdAt < $1.createdAt }
    }


    func outings(on tripID: UUID) -> [Trip] {
        trips.filter { $0.onTrip == tripID }.sorted { $0.createdAt < $1.createdAt }
    }


    var ideas: [Trip] {
        trips.filter { $0.category == .idea }
    }





    @discardableResult
    func createOuting(category: OutingCategory, kind: String?, name: String, detail: String? = nil, nights: Int? = nil,
                      state: String, countryCode: String, continent: String, town: String, latitude: Double?,
                      longitude: Double?, driving: Bool = false, ideaText: String? = nil,
                      inspiredBy: String? = nil, region: String? = nil, journeyMode: JourneyMode? = nil,
                      journeyFrom: String? = nil, journeyTo: String? = nil, journeyConditions: String? = nil,
                      partOfIdea: UUID? = nil, gear: [String]? = nil, pinned: Bool = false) throws -> Trip {
        let now = Date()
        let country = countryCode.isEmpty ? "" : GeoData.countryName(countryCode)
        let townName = town.trimmingCharacters(in: .whitespacesAndNewlines)
        var parents = ["Library"]
        let stem: String
        if category == .trip {

            parents.append(OutingCategory.trip.plural)
            stem = "\(Self.dayString(now, timeZone: .current)) \(name)"
        } else {
            parents += [
                Self.safe(continent.isEmpty ? "Unknown continent" : continent),
                Self.safe(country.isEmpty ? "Unknown country" : country),
                Self.safe(state.isEmpty ? "Unknown state" : state)
            ]
            if !townName.isEmpty {
                parents.append(Self.safe(townName))
            }
            parents.append(category.plural)
            stem = "\(Self.dayString(now, timeZone: .current)) \(name)"
        }
        var folderName = Self.safe(stem)
        var relative = (parents + [folderName]).joined(separator: "/")
        var counter = 2
        while FileManager.default.fileExists(atPath: documents.appendingPathComponent(relative).path) {
            folderName = Self.safe("\(stem) (\(counter))")
            relative = (parents + [folderName]).joined(separator: "/")
            counter += 1
        }
        let code = Self.fileCode(for: name)
        var outing = Trip(place: name, fileCode: code, state: state, country: country, countryCode: countryCode,
                          continent: continent, latitude: latitude, longitude: longitude, createdAt: now,
                          folderPath: relative)
        outing.town = townName.isEmpty ? nil : townName
        outing.category = category
        outing.kind = category == .trip ? nil : kind
        let trimmedDetail = detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        outing.detail = trimmedDetail.isEmpty ? nil : trimmedDetail
        outing.nights = category == .stay ? max(1, nights ?? 1) : nil
        if category == .spot || category == .experience || category == .stay {
            outing.gear = gear
        }
        outing.pinned = pinned ? true : nil

        if [.spot, .trip, .experience, .stay].contains(category) {
            outing.listVersion = MasterList.version
        }
        let type = OutingKinds.kind(kind, in: category)?.tripType ?? .general
        outing.days = [TripDay(number: 1, startedAt: now, place: name, fileCode: code, type: type, latitude: latitude,
                               longitude: longitude)]
        let trimmedRegion = region?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        outing.region = trimmedRegion.isEmpty ? nil : trimmedRegion
        func clean(_ text: String?) -> String? {
            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        switch category {
        case .trip:

            outing.journeyMode = (journeyMode ?? .plane).rawValue
            outing.journeyFrom = clean(journeyFrom)
            outing.journeyTo = clean(journeyTo)
            outing.journeyConditions = clean(journeyConditions)
            outing.driving = journeyMode == .car
        case .idea:
            let text = ideaText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            outing.ideaText = text.isEmpty ? nil : text
            let from = inspiredBy?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            outing.inspiredBy = from.isEmpty ? nil : from
            outing.partOfIdea = partOfIdea

            outing.beats = [IdeaBeat(title: "Shot", line: "", shot: ShotType.moment.rawValue, role: "with-place")]
        case .spot, .experience, .stay:
            break
        }
        try write(outing)
        trips.insert(outing, at: 0)
        return outing
    }


    func update(_ tripID: UUID, _ change: (inout Trip) -> Void) {
        guard var trip = self.trip(id: tripID) else { return }
        change(&trip)
        replace(trip)
    }



    @discardableResult
    func addReferencePhoto(_ data: Data, line: String, tripID: UUID, latitude: Double?, longitude: Double?) -> Bool {
        guard let trip = self.trip(id: tripID) else { return false }
        let date = Date()
        let day = trip.lastDayNumber
        let take = nextTake(tripID: tripID, shotName: "INFO", day: day)
        guard let url = newClipURL(tripID: tripID, shotName: "INFO", take: take, date: date, day: day,
                                   fileExtension: "jpg") else { return false }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return false
        }
        let lat = latitude ?? trip.latitude
        let lon = longitude ?? trip.longitude
        let light = SunCalc.light(at: date, latitude: lat, longitude: lon)
        var clip = Clip(fileName: url.lastPathComponent, shot: "INFO", take: take, variant: nil, recordedAt: date,
                        timeZoneID: TimeZone.current.identifier, durationSeconds: 0, latitude: lat, longitude: lon,
                        light: light.label, lens: "Reference photo", fps: 0, resolution: "", inShot: false,
                        tags: light.tags, favourite: false, notes: "", day: day)
        clip.shotLine = line
        clip.section = "info"
        clip.extra = true
        clip.stop = trip.currentPlace
        addClip(clip, to: tripID)
        return true
    }


    func setCompleted(_ done: Bool, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        trip.completedAt = done ? Date() : nil
        replace(trip)
    }


    func endTrip(_ id: UUID) {
        guard var trip = self.trip(id: id), trip.category == .trip else { return }
        trip.endedAt = Date()
        replace(trip)
    }


    func resumeTrip(_ id: UUID) {
        guard var trip = self.trip(id: id), trip.category == .trip else { return }
        if let current = activeTrip, current.id != id {
            endTrip(current.id)
        }
        trip.endedAt = nil
        replace(trip)
    }



    func setKind(_ kind: String, tripID: UUID) {
        guard var trip = self.trip(id: tripID), let category = trip.category,
              let found = OutingKinds.kind(kind, in: category) else { return }
        trip.kind = kind
        var days = trip.allDays
        if !days.isEmpty {
            days[0].type = found.tripType
        }
        trip.days = days

        if found.addMore == nil {
            trip.addedStops = nil
        }
        replace(trip)
    }



    func addSpot(name: String, main: Bool, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = (trip.spots?.count ?? 0) + 2
        trip.spots = (trip.spots ?? []) + [AddedSpot(name: trimmed.isEmpty ? "Spot \(number)" : trimmed, main: main)]
        replace(trip)
    }


    func removeLastSpot(tripID: UUID) {
        guard var trip = self.trip(id: tripID), let added = trip.spots, !added.isEmpty,
              !trip.clips.contains(where: { $0.stop == added.count }) else { return }
        trip.spots = added.count > 1 ? Array(added.dropLast()) : nil

        trip.legs?.removeAll { $0.spot == added.count }
        replace(trip)
    }


    func updateSpot(_ number: Int, name: String, main: Bool, tripID: UUID) {
        guard var trip = self.trip(id: tripID), var added = trip.spots, added.indices.contains(number - 1) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            added[number - 1].name = trimmed
        }
        added[number - 1].main = main
        trip.spots = added
        replace(trip)
    }


    func setJourney(mode: JourneyMode, from: String, to: String, conditions: String, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        func clean(_ text: String) -> String? {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        trip.journeyMode = mode.rawValue
        trip.journeyFrom = clean(from)
        trip.journeyTo = clean(to)
        trip.journeyConditions = clean(conditions)
        trip.driving = mode == .car
        replace(trip)
    }


    func setIdeaPartOf(_ earlier: UUID?, ideaID: UUID) {
        guard var idea = self.trip(id: ideaID), earlier != ideaID else { return }
        idea.partOfIdea = earlier
        replace(idea)
    }


    func addStop(tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        trip.addedStops = (trip.addedStops ?? 0) + 1
        replace(trip)
    }


    func removeLastStop(tripID: UUID) {
        guard var trip = self.trip(id: tripID), let added = trip.addedStops, added > 0,
              !trip.clips.contains(where: { $0.stop == added }) else { return }
        trip.addedStops = added > 1 ? added - 1 : nil
        replace(trip)
    }


    func setDriving(_ driving: Bool, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        trip.driving = driving
        replace(trip)
    }


    func markTheirs(_ clipIDs: [UUID], tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        for index in trip.clips.indices where clipIDs.contains(trip.clips[index].id) {
            trip.clips[index].theirs = true
        }
        replace(trip)
    }


    func setIdeaText(_ text: String, ideaID: UUID) {
        guard var idea = self.trip(id: ideaID) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard idea.ideaText != (trimmed.isEmpty ? nil : trimmed) else { return }
        idea.ideaText = trimmed.isEmpty ? nil : trimmed
        replace(idea)
    }


    func saveBeat(_ beat: IdeaBeat, ideaID: UUID) {
        guard var idea = self.trip(id: ideaID) else { return }
        var beats = idea.beats ?? []
        if let index = beats.firstIndex(where: { $0.id == beat.id }) {
            beats[index] = beat
        } else {
            beats.append(beat)
        }
        idea.beats = beats
        replace(idea)
    }

    func deleteBeat(_ beatID: UUID, ideaID: UUID) {
        guard var idea = self.trip(id: ideaID) else { return }
        idea.beats = (idea.beats ?? []).filter { $0.id != beatID }
        replace(idea)
    }


    func ideaTakes(ideaID: UUID, beatID: UUID) -> [Clip] {
        trips.flatMap { trip in
            trip.allTakes.filter { $0.idea == ideaID && $0.beat == beatID && $0.countsAsCoverage }
        }
    }


    func beatsFilmed(_ idea: Trip) -> Int {
        (idea.beats ?? []).filter { !ideaTakes(ideaID: idea.id, beatID: $0.id).isEmpty }.count
    }


    func isFilmed(_ idea: Trip) -> Bool {
        let beats = idea.beats ?? []
        return !beats.isEmpty && beatsFilmed(idea) == beats.count
    }



    func updateFacts(_ facts: TripFacts, tripID: UUID, day number: Int) {
        let scored = trip(id: tripID)?.isScored ?? false
        changeFacts(tripID: tripID, day: number) { saved in
            var updated = facts
            updated.costs = saved.costs
            updated.links = saved.links

            updated.scores = saved.scores
            updated.verdict = saved.verdict
            if scored {
                updated.rating = saved.rating
            }
            saved = updated
        }
    }


    func updateScore(tripID: UUID, scores: [String: Int], rating: Double?, verdict: String) {
        changeFacts(tripID: tripID, day: 1) { saved in
            saved.scores = scores
            saved.rating = rating
            saved.verdict = verdict.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }


    func updateCosts(_ costs: [CostItem], tripID: UUID, day number: Int) {
        changeFacts(tripID: tripID, day: number) { $0.costs = costs }
    }


    func updateLinks(_ links: [FactLink], tripID: UUID, day number: Int) {
        changeFacts(tripID: tripID, day: number) { $0.links = links }
    }



    func updateCostSettings(tripID: UUID, people: Int, currency: String) {
        guard var trip = self.trip(id: tripID) else { return }
        trip.costPeople = max(1, people)
        trip.currencyCode = currency
        Money.lastPeople = people
        replace(trip)
    }


    private func changeFacts(tripID: UUID, day number: Int, _ change: (inout TripFacts) -> Void) {
        guard var trip = self.trip(id: tripID) else { return }
        let place = trip.day(number).place
        var facts = trip.dayFacts(number) ?? TripFacts()
        change(&facts)
        var all = trip.placeFacts ?? [:]
        all[place] = facts.isEmpty ? nil : facts
        trip.placeFacts = all.isEmpty ? nil : all
        if place == trip.allDays.first?.place {

            trip.facts = nil
        }
        replace(trip)
    }





    @discardableResult
    func addDay(tripID: UUID, place: String?, town: String? = nil, type: TripType, latitude: Double?,
                longitude: Double?) -> Int? {
        guard var trip = self.trip(id: tripID) else { return nil }
        var days = trip.allDays
        guard let last = days.last else { return nil }
        let number = last.number + 1
        let newPlace = (place ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let day: TripDay
        if newPlace.isEmpty {
            day = TripDay(number: number, startedAt: Date(), place: last.place, fileCode: last.fileCode, type: type,
                          latitude: latitude ?? last.latitude, longitude: longitude ?? last.longitude)
        } else {
            let newTown = (town ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            day = TripDay(number: number, startedAt: Date(), place: newPlace, fileCode: Self.fileCode(for: newPlace), type: type,
                          latitude: latitude, longitude: longitude, town: newTown.isEmpty ? nil : newTown)
        }
        days.append(day)
        trip.days = days
        replace(trip)
        return number
    }


    func setTown(_ town: String, day number: Int, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        let trimmed = town.trimmingCharacters(in: .whitespacesAndNewlines)
        var days = trip.allDays
        if let index = days.firstIndex(where: { $0.number == number }), days[index].town != nil {
            days[index].town = trimmed.isEmpty ? nil : trimmed
            trip.days = days
        } else {
            trip.town = trimmed.isEmpty ? nil : trimmed
        }
        replace(trip)
    }


    func setNotToday(_ key: String, away: Bool, day number: Int, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        var days = trip.allDays
        guard let index = days.firstIndex(where: { $0.number == number }) else { return }
        var keys = days[index].notToday ?? []
        keys.removeAll { $0 == key }
        if away {
            keys.append(key)
        }
        days[index].notToday = keys.isEmpty ? nil : keys
        trip.days = days
        replace(trip)
    }


    func setCreativeAmount(_ amount: CreativeAmount, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        trip.creativeAmount = amount == .bigDay ? nil : amount.rawValue
        replace(trip)
    }


    func setCreativeSkipped(_ id: String, skipped: Bool, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        var ids = trip.creativeSkipped ?? []
        ids.removeAll { $0 == id }
        if skipped {
            ids.append(id)
        }
        trip.creativeSkipped = ids.isEmpty ? nil : ids
        replace(trip)
    }


    func setScript(_ text: String, for shot: ShotType, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if shot == .voiceover {
            trip.voiceoverScript = trimmed.isEmpty ? nil : trimmed
        } else {
            trip.talkScript = trimmed.isEmpty ? nil : trimmed
        }
        replace(trip)
    }

    func setType(_ type: TripType, day number: Int, tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        var days = trip.allDays
        guard let index = days.firstIndex(where: { $0.number == number }) else { return }
        days[index].type = type
        trip.days = days
        replace(trip)
    }




    func nextTake(tripID: UUID, shot: ShotType, day: Int) -> Int {
        nextTake(tripID: tripID, shotName: shot.rawValue, day: day)
    }

    func nextTake(tripID: UUID, shotName: String, day: Int) -> Int {
        guard let trip = self.trip(id: tripID) else { return 1 }

        return (trip.allTakes.filter { $0.shot == shotName && $0.dayNumber == day }.map { $0.take }.max() ?? 0) + 1
    }



    func newClipURL(tripID: UUID, shotName: String, take: Int, date: Date, day: Int, fileExtension: String) -> URL? {
        guard let trip = self.trip(id: tripID) else { return nil }
        let folder = folderURL(for: trip)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let code = trip.day(day).fileCode
        let dateText = Self.dayString(date, timeZone: .current)
        var number = take
        var url = folder.appendingPathComponent(
            Self.clipName(code: code, day: dateText, shotName: shotName, take: number, fileExtension: fileExtension))
        while FileManager.default.fileExists(atPath: url.path) {
            number += 1
            url = folder.appendingPathComponent(
                Self.clipName(code: code, day: dateText, shotName: shotName, take: number, fileExtension: fileExtension))
        }
        return url
    }


    func expectedFileName(for clip: Clip, in trip: Trip) -> String {
        let zone = TimeZone(identifier: clip.timeZoneID) ?? .current
        let fileExtension = (clip.fileName as NSString).pathExtension
        return Self.clipName(
            code: trip.day(clip.dayNumber).fileCode,
            day: Self.dayString(clip.recordedAt, timeZone: zone),
            shotName: clip.shot,
            take: clip.take,
            name: clip.displayName,
            fileExtension: fileExtension.isEmpty ? "mov" : fileExtension)
    }



    func applyFileName(clipID: UUID, tripID: UUID) {
        guard var trip = self.trip(id: tripID), let index = trip.clips.firstIndex(where: { $0.id == clipID }) else { return }
        var clip = trip.clips[index]
        let wanted = expectedFileName(for: clip, in: trip)
        guard wanted != clip.fileName else { return }
        let folder = folderURL(for: trip)
        let fileManager = FileManager.default
        var newName = wanted
        if clip.isOnPhone {
            newName = Self.freeName(wanted, in: folder)
            do {
                try fileManager.moveItem(at: folder.appendingPathComponent(clip.fileName), to: folder.appendingPathComponent(newName))
            } catch {
                return
            }
        }
        let newBase = (newName as NSString).deletingPathExtension
        if let mask = clip.maskFileName {
            let newMask = newBase + "_mask.mov"
            try? fileManager.moveItem(at: folder.appendingPathComponent(mask), to: folder.appendingPathComponent(newMask))
            clip.maskFileName = newMask
        }
        if let captions = clip.captionsFileName {
            let newCaptions = newBase + ".srt"
            try? fileManager.moveItem(at: folder.appendingPathComponent(captions), to: folder.appendingPathComponent(newCaptions))
            clip.captionsFileName = newCaptions
        }
        clip.fileName = newName
        trip.clips[index] = clip
        replace(trip)
    }



    func setShot(_ shotName: String, role: String? = nil, variant: String? = nil, stop: Int? = nil, clipID: UUID,
                 tripID: UUID) {
        guard var trip = self.trip(id: tripID), let index = trip.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let changesShot = trip.clips[index].shot != shotName
        guard changesShot || trip.clips[index].role != role || trip.clips[index].variant != variant
            || trip.clips[index].stop != stop else { return }

        trip.clips[index].stop = stop
        if changesShot {
            let day = trip.clips[index].dayNumber
            let others = trip.clips.filter { $0.shot == shotName && $0.dayNumber == day && $0.id != clipID }
            trip.clips[index].shot = shotName
            trip.clips[index].take = (others.map { $0.take }.max() ?? 0) + 1
        }

        trip.clips[index].role = role
        trip.clips[index].variant = variant
        replace(trip)
        if changesShot {
            applyFileName(clipID: clipID, tripID: tripID)
        }
    }


    func setName(_ name: String?, clipID: UUID, tripID: UUID) {
        guard var trip = self.trip(id: tripID), let index = trip.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let wanted: String? = trimmed.isEmpty ? nil : trimmed
        guard trip.clips[index].displayName != wanted else { return }
        trip.clips[index].name = wanted
        replace(trip)
        applyFileName(clipID: clipID, tripID: tripID)
    }


    func addTags(_ tags: [String], clipID: UUID, tripID: UUID) {
        guard var trip = self.trip(id: tripID), let index = trip.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let new = tags.filter { !trip.clips[index].tags.contains($0) }
        guard !new.isEmpty else { return }
        trip.clips[index].tags += new
        replace(trip)
    }


    static func freeName(_ wanted: String, in folder: URL) -> String {
        let base = (wanted as NSString).deletingPathExtension
        let fileExtension = (wanted as NSString).pathExtension
        var candidate = wanted
        var counter = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path) {
            candidate = "\(base)-\(counter).\(fileExtension)"
            counter += 1
        }
        return candidate
    }


    var freeBytes: Int64? {
        (try? documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }


    var spaceFraction: Double? {
        guard let values = try? documents.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                                    .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity, total > 0,
              let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return Double(max(free, 0)) / Double(total)
    }


    var minutesOfVideoLeft: Int? {
        freeBytes.map { Int(max($0, 0) / 200_000_000) }
    }


    var spaceLeftText: String? {
        guard let minutes = minutesOfVideoLeft else { return nil }
        if minutes >= 120 {
            return "About \(minutes / 60) hours of 4K space left"
        }
        return "About \(minutes) min of 4K space left"
    }

    func addClip(_ clip: Clip, to tripID: UUID) {
        guard var trip = self.trip(id: tripID) else { return }
        var clip = clip

        if trip.category == .trip {
            let tag = trip.journeyKind.tag
            if !clip.tags.contains(tag) {
                clip.tags.append(tag)
            }
        }
        trip.clips.append(clip)
        replace(trip)
    }

    func updateClip(_ clip: Clip, in tripID: UUID) {
        guard var trip = self.trip(id: tripID), let index = trip.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        trip.clips[index] = clip
        replace(trip)
    }

    func deleteClip(_ clipID: UUID, from tripID: UUID) {
        guard var trip = self.trip(id: tripID), let clip = trip.clips.first(where: { $0.id == clipID }) else { return }

        let folder = folderURL(for: trip)
        for name in [clip.fileName, clip.maskFileName, clip.captionsFileName].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        trip.clips.removeAll { $0.id == clipID }
        replace(trip)
    }

    func clipURL(_ clip: Clip, in trip: Trip) -> URL {
        folderURL(for: trip).appendingPathComponent(clip.fileName)
    }





    func trimRoomShort(keeping bytes: Int64) -> Int64? {
        guard let free = freeBytes else { return nil }
        let needed = bytes + ClipTrimmer.spareBytes
        return free < needed ? needed - free : nil
    }


    func trimRoomProblem(keeping bytes: Int64) -> String? {
        guard let short = trimRoomShort(keeping: bytes) else { return nil }
        return "There isn't room on your phone to trim it: free up about \(ClipTrimmer.sizeText(short)), or Reset to "
            + "keep it whole."
    }




    @MainActor
    func trimClip(_ clipID: UUID, in tripID: UUID, cut: TrimCut) async throws {
        guard let trip = self.trip(id: tripID), let clip = trip.clips.first(where: { $0.id == clipID }),
              clip.canTrim else { throw ClipTrimmer.TrimError.cantTrim }
        guard !trimming.contains(clipID) else { throw ClipTrimmer.TrimError.busy }
        let source = clipURL(clip, in: trip)
        let fileName = clip.fileName
        let total = clip.durationSeconds
        let kept = (cut.endSeconds ?? total) - cut.startSeconds
        let bytes = Int64(Self.fileSize(source) ?? 0)

        if let expected = cut.fileBytes, bytes > 0, expected != bytes {
            throw ClipTrimmer.TrimError.changed
        }
        let keptBytes = total > 0 ? Int64(Double(bytes) * min(max(kept / total, 0), 1)) : bytes
        if trimRoomShort(keeping: keptBytes) != nil {
            throw ClipTrimmer.TrimError.noSpace
        }

        trimming.insert(clipID)
        defer { trimming.remove(clipID) }
        let keepAlive = BackgroundTime("Trimming a take")
        defer { keepAlive.end() }
        let fileExtension = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("trim-" + UUID().uuidString)
            .appendingPathExtension(fileExtension)
        defer { try? FileManager.default.removeItem(at: copy) }
        try await ClipTrimmer.export(source, to: copy, cut: cut)
        let length = try await ClipTrimmer.length(of: copy)
        guard length.isFinite, length > 0 else { throw ClipTrimmer.TrimError.cantTrim }


        guard var latest = self.trip(id: tripID), let index = latest.clips.firstIndex(where: { $0.id == clipID }),
              latest.clips[index].fileName == fileName, latest.clips[index].isOnPhone,
              FileManager.default.fileExists(atPath: source.path) else { throw ClipTrimmer.TrimError.changed }
        _ = try FileManager.default.replaceItemAt(source, withItemAt: copy)
        Thumbnails.forget(source)
        let stale = latest.clips[index].applyTrim(from: cut.startSeconds, length: length)
        let folder = folderURL(for: latest)
        for name in stale {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        replace(latest)
    }


    static let songPrefix = "SONG_"



    func attachSong(_ source: URL, name: String, tripID: UUID) -> String? {
        guard let trip = self.trip(id: tripID) else { return nil }
        let folder = folderURL(for: trip)
        let slug = Self.nameSlug(name)
        let fileExtension = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let fileName = Self.songPrefix + (slug.isEmpty ? "Song" : slug) + "." + fileExtension
        let destination = folder.appendingPathComponent(fileName)
        if !FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                try FileManager.default.copyItem(at: source, to: destination)
            } catch {
                return nil
            }
        }
        return fileName
    }




    static let exportFolderName = "Shot Guide"

    struct CopySummary {

        let path: String
        let copied: Int
        let alreadyThere: Int

        let verified: Set<String>

        var creative: CreativeLibrary.Update? = nil

        var drive: URL? = nil
        var inside: String = ""
    }




    func copyTrip(_ trip: Trip, to picked: URL,
                  progress: @escaping (Int, Int) -> Void,
                  completion: @escaping (Result<CopySummary, Error>) -> Void) {
        let source = folderURL(for: trip)
        let inside = Self.pathInsideLibrary(trip.folderPath)

        let scored = trips.filter { $0.isScored }
        let known = Set(trips.map(\.id))
        DispatchQueue.global(qos: .userInitiated).async {
            let fileManager = FileManager.default
            let accessing = picked.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    picked.stopAccessingSecurityScopedResource()
                }
            }
            do {

                let root = picked.lastPathComponent == Self.exportFolderName
                    ? picked
                    : picked.appendingPathComponent(Self.exportFolderName, isDirectory: true)
                let target = root.appendingPathComponent(inside, isDirectory: true)
                try fileManager.createDirectory(at: target, withIntermediateDirectories: true)

                try? CameraReport.make().write(to: root.appendingPathComponent(CameraReport.fileName),
                                               atomically: true, encoding: .utf8)

                if trip.category == .spot {
                    try? fileManager.createDirectory(at: target.appendingPathComponent("Drone", isDirectory: true),
                                                     withIntermediateDirectories: true)
                }

                Self.applyRenames(for: trip, at: target)


                let items = try fileManager.contentsOfDirectory(
                    at: source, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey], options: [.skipsHiddenFiles])
                    .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true }
                    .sorted { lhs, rhs in
                        let lhsVideo = Self.isVideo(lhs)
                        let rhsVideo = Self.isVideo(rhs)
                        if lhsVideo != rhsVideo {
                            return lhsVideo
                        }
                        return lhs.lastPathComponent < rhs.lastPathComponent
                    }


                if let leftovers = try? fileManager.contentsOfDirectory(atPath: target.path) {
                    for name in leftovers where name.hasSuffix(Self.partialSuffix) {
                        try? fileManager.removeItem(at: target.appendingPathComponent(name))
                    }
                }
                let stamp = Self.replacedStamp()
                var copied = 0
                var alreadyThere = 0
                var verified: Set<String> = []
                for (index, item) in items.enumerated() {
                    DispatchQueue.main.async { progress(index + 1, items.count) }
                    let name = item.lastPathComponent
                    let copy = target.appendingPathComponent(name)
                    if Self.isVideo(item), fileManager.fileExists(atPath: copy.path), Self.sameFile(item, copy) {

                        if Self.isClip(item) {
                            alreadyThere += 1
                        }
                        verified.insert(name)

                        Self.stripExtendedAttributes(copy)
                        continue
                    }


                    let partial = target.appendingPathComponent(name + Self.partialSuffix)
                    try? fileManager.removeItem(at: partial)
                    Self.stripExtendedAttributes(item)


                    if Self.isVideo(item), Self.simulateFailure(trip) {
                        let data = try Data(contentsOf: item, options: .mappedIfSafe)
                        try data.prefix(data.count / 2).write(to: partial)
                        throw CopyError.simulated
                    }
                    try fileManager.copyItem(at: item, to: partial)
                    guard Self.sameFile(item, partial) else {
                        try? fileManager.removeItem(at: partial)
                        throw CopyError.notVerified(name)
                    }
                    if fileManager.fileExists(atPath: copy.path) {
                        if Self.isVideo(item) {


                            let aside = target.appendingPathComponent(Self.replacedFolderName, isDirectory: true)
                                .appendingPathComponent(stamp, isDirectory: true)
                            try fileManager.createDirectory(at: aside, withIntermediateDirectories: true)
                            var keep = aside.appendingPathComponent(name)
                            var number = 2
                            while fileManager.fileExists(atPath: keep.path) {
                                keep = aside.appendingPathComponent("\(number) \(name)")
                                number += 1
                            }
                            let before = try? fileManager.attributesOfItem(atPath: copy.path)
                            try fileManager.moveItem(at: copy, to: keep)

                            Self.noteReplaced(in: aside, kept: keep.lastPathComponent, original: inside + "/" + name,
                                              size: (before?[.size] as? NSNumber)?.int64Value ?? 0,
                                              modified: before?[.modificationDate] as? Date,
                                              newSize: Int64(Self.fileSize(item) ?? 0), trip: trip.place)
                        } else if Self.sameContents(copy, partial) {
                            try fileManager.removeItem(at: copy)
                        } else {


                            let history = target.appendingPathComponent(Self.historyFolderName, isDirectory: true)
                                .appendingPathComponent(stamp, isDirectory: true)
                            try fileManager.createDirectory(at: history, withIntermediateDirectories: true)
                            let keep = history.appendingPathComponent(name)
                            try? fileManager.removeItem(at: keep)
                            try fileManager.moveItem(at: copy, to: keep)
                        }
                    }
                    try fileManager.moveItem(at: partial, to: copy)
                    Self.stripExtendedAttributes(copy)
                    if Self.isClip(item) {
                        copied += 1
                    }
                    if Self.isVideo(item), Self.sameFile(item, copy) {
                        verified.insert(name)
                    }
                }

                Self.writeRatings(scored, known: known, at: root)

                let creative: CreativeLibrary.Update? = nil

                let parts = [root.lastPathComponent] + inside.split(separator: "/").map(String.init)
                let summary = CopySummary(path: parts.joined(separator: " › "), copied: copied, alreadyThere: alreadyThere,
                                          verified: verified, creative: creative, drive: picked, inside: inside)
                DispatchQueue.main.async { completion(.success(summary)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }





    func makePieces(for trip: Trip, to picked: URL,
                    progress: @escaping @MainActor (String) -> Void) async -> ClipPieces.Summary {
        var summary = ClipPieces.Summary()
        let fileManager = FileManager.default
        let accessing = picked.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                picked.stopAccessingSecurityScopedResource()
            }
        }
        let root = picked.lastPathComponent == Self.exportFolderName
            ? picked
            : picked.appendingPathComponent(Self.exportFolderName, isDirectory: true)
        let folder = root.appendingPathComponent(Self.pathInsideLibrary(trip.folderPath), isDirectory: true)
            .appendingPathComponent(ClipPieces.folderName, isDirectory: true)
        let onDrive = ((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []).filter { ClipPieces.isPiece($0) }


        let bases = Set(trip.clips.map { ClipPieces.base(of: $0.fileName) })
        for name in onDrive where !bases.contains(ClipPieces.pieceBase(name)) {
            try? fileManager.removeItem(at: folder.appendingPathComponent(name))
        }

        for clip in trip.clips where clip.canTrim {
            let source = clipURL(clip, in: trip)
            let bytes = Int64(Self.fileSize(source) ?? 0)
            let base = ClipPieces.base(of: clip.fileName)
            let existing = onDrive.filter { ClipPieces.pieceBase($0) == base }
            guard bytes > ClipPieces.limitBytes else {

                for name in existing {
                    try? fileManager.removeItem(at: folder.appendingPathComponent(name))
                }
                continue
            }
            let count = ClipPieces.count(for: bytes)
            let expected = (1...count).map { ClipPieces.pieceName(clip.fileName, part: $0, of: count) }
            let changed = (try? source.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            let upToDate = existing.count == expected.count && expected.allSatisfy { name in
                guard existing.contains(name) else { return false }
                let values = try? folder.appendingPathComponent(name)
                    .resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                guard (values?.fileSize ?? 0) > 0 else { return false }
                guard let changed, let made = values?.contentModificationDate else { return true }
                return made >= changed
            }
            if upToDate {
                summary.kept += 1
                continue
            }
            for name in existing {
                try? fileManager.removeItem(at: folder.appendingPathComponent(name))
            }
            let what = (clip.shotType?.title ?? clip.shot) + " \(clip.take)"
            do {
                try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
                _ = try await ClipPieces.save(source, fileName: clip.fileName, bytes: bytes, into: folder) { part, total in
                    await progress("Saving \(what) in pieces for editing: \(part) of \(total)…")
                }
                summary.made.append(what)
            } catch {
                let left = ((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? [])
                    .filter { ClipPieces.isPiece($0) && ClipPieces.pieceBase($0) == base }
                for name in left {
                    try? fileManager.removeItem(at: folder.appendingPathComponent(name))
                }
                summary.failed.append(what)
            }
        }


        if ((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []).allSatisfy({ $0.hasPrefix(".") }) {
            try? fileManager.removeItem(at: folder)
        }
        return summary
    }



    private static func applyRenames(for trip: Trip, at target: URL) {
        let fileManager = FileManager.default
        guard let data = try? Data(contentsOf: target.appendingPathComponent("trip.json")) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let onDrive = try? decoder.decode(Trip.self, from: data) else { return }
        var before: [UUID: Clip] = [:]
        for clip in onDrive.clips {
            before[clip.id] = clip
        }
        for clip in trip.clips {
            guard let old = before[clip.id] else { continue }
            let pairs: [(String?, String?)] = [
                (old.fileName, clip.fileName),
                (old.maskFileName, clip.maskFileName),
                (old.captionsFileName, clip.captionsFileName)
            ]
            for (from, to) in pairs {
                guard let from, let to, from != to else { continue }
                let source = target.appendingPathComponent(from)
                let destination = target.appendingPathComponent(to)
                if fileManager.fileExists(atPath: source.path) && !fileManager.fileExists(atPath: destination.path) {
                    try? fileManager.moveItem(at: source, to: destination)
                }
            }
        }
    }

    struct FreeUpResult {

        var removed = 0

        var waiting = 0

        var mismatched = 0

        var backupMade: Date? = nil

        var backupStale = false


        var askSeparate: (String, String, String, String)? = nil
    }




    @MainActor
    func freeUpSpace(tripID: UUID, copy: CopySummary, progress: @escaping @MainActor (String) -> Void) async -> FreeUpResult {
        var result = FreeUpResult()
        guard let trip = self.trip(id: tripID), let drive = copy.drive else { return result }
        let folder = folderURL(for: trip)
        let candidates = trip.clips.filter { clip in
            guard clip.isOnPhone, copy.verified.contains(clip.fileName) else { return false }

            if let mask = clip.maskFileName, !copy.verified.contains(mask) { return false }
            return true
        }
        guard !candidates.isEmpty else { return result }
        let inside = copy.inside
        struct Check {
            let hash: String?
            let volume: String?
            let backedUp: Bool
        }
        let (checks, made, driveName) = await Task.detached(priority: .userInitiated) {
            () async -> ([UUID: Check], Date?, String?) in
            let accessing = drive.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    drive.stopAccessingSecurityScopedResource()
                }
            }
            let root = drive.lastPathComponent == TripStore.exportFolderName
                ? drive
                : drive.appendingPathComponent(TripStore.exportFolderName, isDirectory: true)
            let target = root.appendingPathComponent(inside, isDirectory: true)
            let backup = FileCheck.backedUp(at: root)

            let current = FileCheck.isRecent(backup?.made)
            let volume = FileCheck.volumeID(of: target)
            var checks: [UUID: Check] = [:]
            for (index, clip) in candidates.enumerated() {
                await progress("Checking \(index + 1) of \(candidates.count) byte for byte before it comes off…")
                let phone = FileCheck.sha256(folder.appendingPathComponent(clip.fileName))
                var match = phone != nil && phone == FileCheck.sha256(target.appendingPathComponent(clip.fileName))
                if match, let mask = clip.maskFileName {
                    let mine = FileCheck.sha256(folder.appendingPathComponent(mask))
                    match = mine != nil && mine == FileCheck.sha256(target.appendingPathComponent(mask))
                }
                let hash = match ? phone : nil
                checks[clip.id] = Check(hash: hash, volume: volume,
                                        backedUp: current && (hash.map { backup?.hashes.contains($0) ?? false } ?? false))
            }
            return (checks, backup?.made, FileCheck.volumeName(of: target))
        }.value
        result.backupMade = made
        result.backupStale = made != nil && !FileCheck.isRecent(made)

        guard var current = self.trip(id: tripID) else { return result }
        for index in current.clips.indices {
            let clip = current.clips[index]
            guard clip.isOnPhone, let check = checks[clip.id] else { continue }
            guard let hash = check.hash else {
                result.mismatched += 1
                continue
            }

            var drives = clip.sha256 == nil || clip.sha256 == hash ? (clip.checkedOn ?? []) : []
            current.clips[index].sha256 = hash
            FileCheck.remember(name: driveName, for: check.volume)
            if let volume = check.volume, !drives.contains(volume) {
                drives.append(volume)
            }
            current.clips[index].checkedOn = drives

            var secondDrive = false
            if let volume = check.volume {
                for other in drives where other != volume {
                    switch FileCheck.areSeparate(volume, other) {
                    case true?:
                        secondDrive = true
                    case nil:
                        if result.askSeparate == nil {
                            result.askSeparate = (volume, driveName ?? "this drive", other, FileCheck.name(of: other))
                        }
                    case false?:
                        break
                    }
                }
            }
            guard check.backedUp || secondDrive else {
                result.waiting += 1
                continue
            }
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(clip.fileName))
            if let mask = clip.maskFileName {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(mask))
            }
            current.clips[index].removedFromPhone = true
            result.removed += 1
        }
        replace(current)
        return result
    }


    static func pathInsideLibrary(_ folderPath: String) -> String {
        let prefix = "Library/"
        return folderPath.hasPrefix(prefix) ? String(folderPath.dropFirst(prefix.count)) : folderPath
    }


    static let mediaExtensions: Set<String> = ["mov", "mp4", "m4v", "m4a", "wav", "heic", "heif", "jpg", "jpeg", "png", "dng"]

    static func isVideo(_ url: URL) -> Bool {
        mediaExtensions.contains(url.pathExtension.lowercased())
    }




    static let partialSuffix = ".partial"

    static let replacedFolderName = "_Replaced"

    static let historyFolderName = "_History"



    static func noteReplaced(in folder: URL, kept: String, original: String, size: Int64, modified: Date?,
                             newSize: Int64, trip: String) {
        let url = folder.appendingPathComponent("replaced.json")
        var entries: [[String: Any]] = []
        if let data = try? Data(contentsOf: url),
           let old = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            entries = old
        }
        let iso = ISO8601DateFormatter()
        var entry: [String: Any] = [
            "kept_as": kept,
            "original_path": original,
            "outing": trip,
            "size": size,
            "replaced_at": iso.string(from: Date()),
            "replaced_by_size": newSize,
            "why": "A different version of this clip came from the phone (trimmed since, or this copy was cut short).",
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        ]
        if let modified {
            entry["modified"] = iso.string(from: modified)
        }
        entries.append(entry)
        if let data = try? JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url, options: .atomic)
        }
    }


    static func sameContents(_ a: URL, _ b: URL) -> Bool {
        guard let left = try? Data(contentsOf: a), let right = try? Data(contentsOf: b) else { return false }
        return left == right
    }

    enum CopyError: LocalizedError {
        case notVerified(String)
        case simulated
        var errorDescription: String? {
            switch self {
            case .notVerified(let name):
                return "\(name) didn't copy correctly (the copy on the drive doesn't match the phone's)."
            case .simulated:
                return "Test: the copy was stopped halfway on purpose, as if the drive was pulled out."
            }
        }
    }


    static func simulateFailure(_ trip: Trip) -> Bool {
        guard trip.place.lowercased().contains("copy fail test") else { return false }
        let key = "simulatedCopyFailure-" + trip.id.uuidString
        guard !UserDefaults.standard.bool(forKey: key) else { return false }
        UserDefaults.standard.set(true, forKey: key)
        return true
    }

    static func replacedStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        return formatter.string(from: Date())
    }



    static func sameFile(_ a: URL, _ b: URL) -> Bool {
        guard let size = fileSize(a), size == fileSize(b) else { return false }
        guard let left = try? FileHandle(forReadingFrom: a), let right = try? FileHandle(forReadingFrom: b) else { return false }
        defer {
            try? left.close()
            try? right.close()
        }
        let chunk = 1_048_576
        let offsets: [UInt64] = size > chunk * 2 ? [0, UInt64(size - chunk)] : [0]
        for offset in offsets {
            do {
                try left.seek(toOffset: offset)
                try right.seek(toOffset: offset)
                guard try left.read(upToCount: chunk) == right.read(upToCount: chunk) else { return false }
            } catch {
                return false
            }
        }
        return true
    }




    static func stripExtendedAttributes(_ url: URL) {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return }
            let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
            guard size > 0 else { return }
            var buffer = [CChar](repeating: 0, count: size)
            let read = listxattr(path, &buffer, size, XATTR_NOFOLLOW)
            guard read > 0 else { return }
            let names = buffer[0..<read].split(separator: 0).map {
                String(decoding: $0.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            }
            for name in names {
                _ = removexattr(path, name, XATTR_NOFOLLOW)
            }
        }
    }


    static func isClip(_ url: URL) -> Bool {
        isVideo(url) && !url.lastPathComponent.hasSuffix("_mask.mov") && !url.lastPathComponent.hasPrefix(songPrefix)
    }

    static func fileSize(_ url: URL) -> Int? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
    }



    func exportTrip(_ trip: Trip, completion: @escaping (Result<URL, Error>) -> Void) {
        let source = folderURL(for: trip)
        let relative = Self.exportFolderName + "/" + Self.pathInsideLibrary(trip.folderPath)
        let destination = documents.appendingPathComponent(Self.safe(source.lastPathComponent) + ".zip")
        DispatchQueue.global(qos: .userInitiated).async {
            let fileManager = FileManager.default
            let staging = fileManager.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
            defer { try? fileManager.removeItem(at: staging) }
            do {
                let stagedTrip = staging.appendingPathComponent(relative, isDirectory: true)
                try fileManager.createDirectory(at: stagedTrip, withIntermediateDirectories: true)
                for item in try fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
                    let target = stagedTrip.appendingPathComponent(item.lastPathComponent)
                    do {
                        try fileManager.linkItem(at: item, to: target)
                    } catch {
                        try fileManager.copyItem(at: item, to: target)
                    }
                }
                let root = staging.appendingPathComponent(Self.exportFolderName, isDirectory: true)
                var coordinatorError: NSError?
                var copyError: Error?
                NSFileCoordinator().coordinate(readingItemAt: root, options: [.forUploading], error: &coordinatorError) { zipURL in
                    do {
                        if fileManager.fileExists(atPath: destination.path) {
                            try fileManager.removeItem(at: destination)
                        }
                        try fileManager.copyItem(at: zipURL, to: destination)
                    } catch {
                        copyError = error
                    }
                }
                if let coordinatorError { throw coordinatorError }
                if let copyError { throw copyError }
                DispatchQueue.main.async { completion(.success(destination)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    var freeSpaceText: String {
        guard let values = try? documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let bytes = values.volumeAvailableCapacityForImportantUsage else { return "" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + " free"
    }



    static func clipName(code: String, day: String, shotName: String, take: Int, name: String? = nil,
                         fileExtension: String) -> String {
        var base = "\(code)_\(day)_\(shotName)_\(String(format: "%02d", take))"
        let slug = name.map { nameSlug($0) } ?? ""
        if !slug.isEmpty {
            base += "_" + slug
        }
        return base + "." + fileExtension
    }


    static func nameSlug(_ text: String) -> String {
        let plain = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        let words = plain.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let joined = words.joined(separator: "-")
        let ascii = joined.unicodeScalars.filter { $0.isASCII }.map { String($0) }.joined()
        return String(ascii.prefix(40)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }


    static func fileCode(for text: String) -> String {
        let plain = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        let words = plain.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let code = words.map { word -> String in
            let first = word.prefix(1).uppercased()
            return first + word.dropFirst()
        }.joined()
        let ascii = code.unicodeScalars.filter { $0.isASCII }.map { String($0) }.joined()
        return ascii.isEmpty ? "Trip" : String(ascii.prefix(40))
    }


    static func safe(_ text: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let cleaned = text.components(separatedBy: bad).joined(separator: "-")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "Untitled" : cleaned
    }

    static func dayString(_ date: Date, timeZone: TimeZone) -> String {
        format(date, "yyyy-MM-dd", timeZone: timeZone)
    }


    static func monthString(_ date: Date, timeZone: TimeZone) -> String {
        format(date, "yyyy-MM", timeZone: timeZone)
    }

    static func timeString(_ date: Date, timeZone: TimeZone) -> String {
        format(date, "HH:mm:ss", timeZone: timeZone)
    }

    private static func format(_ date: Date, _ pattern: String, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    static let catalogColumns = [
        "file", "place", "state", "country", "continent", "latitude", "longitude", "date", "time", "light",
        "shot", "take", "in_shot", "lens", "fps", "resolution", "length_s", "tags", "favourite", "notes",
        "variant", "mask_file", "captions_file", "transcript", "marks_s",
        "name", "trip", "day", "trip_type", "shake_dps", "tilt_deg", "take_check", "zoom", "on_phone",
        "song", "song_file", "song_start_s",
        "profile", "white_balance_k", "tint", "iso", "shutter",
        "orientation",

        "role", "role_name", "purpose", "scene", "scene_name", "scene_status", "planned_s", "usable", "coverage",

        "part_of", "part", "part_start_s", "part_end_s",


        "town", "about",


        "category", "kind", "stop", "idea", "beat", "theirs", "on_trip",

        "look",


        "section", "spot", "another", "journey",

        "shot_line", "who",


        "interrupted", "recovered",

        "aperture", "phone",

        "thermal", "battery",


        "catalogue_id", "variation", "shoot_mode", "level", "context", "project_id", "story_id", "brief_id",
        "brief_item", "script_id", "shoot_place"
    ]



    static func costsCSV(for trip: Trip) -> String? {
        let rows = trip.costsByPlace.flatMap { entry in entry.costs.map { (place: entry.place, cost: $0) } }
        guard !rows.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let people = trip.people
        var lines = [["Place", "Day", "Added", "Cost", "Kind", "Amount", "Currency", "People", "Each"].joined(separator: ",")]
        for row in rows {
            let day = row.cost.day ?? 1
            formatter.timeZone = trip.timeZone(onDay: day)
            let fields = [row.place, String(day), formatter.string(from: row.cost.addedAt), row.cost.name,
                          row.cost.kind?.title ?? "", String(format: "%.2f", row.cost.amount), trip.currency,
                          String(people), String(format: "%.2f", row.cost.amount / Double(people))]
            lines.append(fields.map { csvField($0) }.joined(separator: ","))
        }

        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }



    private static func catalogTail(_ clip: Clip, trip: Trip, others: [UUID: Trip]) -> [String] {
        var idea: Trip? = nil
        if let ideaID = clip.idea {
            idea = others[ideaID] ?? (trip.id == ideaID ? trip : nil)
        }
        var beatTitle = ""
        if let beatID = clip.beat, let beat = idea?.beats?.first(where: { $0.id == beatID }) {
            beatTitle = beat.title
        }
        var stop = ""
        if let number = clip.stop {
            stop = String(number + 1)
        }
        var onTrip = ""
        if let tripID = trip.onTrip, let parent = others[tripID] {
            onTrip = parent.place
        }
        let town: String = trip.town(onDay: clip.dayNumber) ?? ""
        let about: String = clip.about ?? ""
        let category: String = trip.category?.rawValue ?? ""
        let kind: String = trip.kind ?? ""
        let ideaName: String = idea?.place ?? ""
        let theirs: String = clip.theirs == true ? "yes" : ""
        let look: String = clip.look ?? ""
        let section: String = clip.section ?? ""
        let spot: String = trip.category == .trip || trip.category == .idea ? "" : trip.spotName(clip.stop)
        let another: String = clip.extra == true ? "yes" : ""
        var journey = ""
        if trip.category == .trip {
            journey = [trip.journeyKind.rawValue, trip.journeyFrom ?? "", trip.journeyTo ?? "",
                       trip.journeyConditions ?? ""].joined(separator: " | ")
        }
        let shotLine: String = clip.shotLine ?? ""
        let who: String = trip.usesMasterList ? (trip.isCouple ? "couple" : "solo") : ""
        let interrupted: String = clip.interrupted == true ? "yes" : ""
        let recovered: String = clip.recovered == true ? "yes" : ""
        let aperture: String = clip.aperture.map { String(format: "%.2f", $0) } ?? ""
        return [town, about, category, kind, stop, ideaName, beatTitle, theirs, onTrip, look, section, spot, another,
                journey, shotLine, who, interrupted, recovered, aperture, clip.phone ?? "",
                clip.thermal ?? "", clip.battery.map { String($0) } ?? ""] + ShootRecord.columns(clip, trip: trip)
    }



    static func catalogCSV(for trip: Trip, others: [UUID: Trip] = [:]) -> String {
        var lines = [catalogColumns.joined(separator: ",")]
        let coverage = trip.coverageByClip()
        for clip in trip.clips.sorted(by: { $0.recordedAt < $1.recordedAt }) {
            let info = coverage[clip.id] ?? ClipCoverageInfo()
            let tail = catalogTail(clip, trip: trip, others: others)
            lines.append((catalogRow(clip, trip: trip, coverage: info) + ["", "", "", ""] + tail)
                .map { csvField($0) }.joined(separator: ","))

            for part in clip.parts ?? [] {
                var partInfo = info
                partInfo.status = coverage[part.id]?.status
                let partColumns = [clip.shot + " " + String(clip.take), part.title, String(format: "%.1f", part.start),
                                   String(format: "%.1f", part.end)]
                lines.append((catalogRow(clip.partTake(part), trip: trip, coverage: partInfo) + partColumns + tail)
                    .map { csvField($0) }.joined(separator: ","))
            }
        }

        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func catalogRow(_ clip: Clip, trip: Trip, coverage: ClipCoverageInfo) -> [String] {
        let zone = TimeZone(identifier: clip.timeZoneID) ?? .current
        let day = trip.day(clip.dayNumber)
        let first: [String] = [
            clip.fileName,
            day.place,
            trip.state,
            trip.country,
            trip.continent,
            clip.latitude.map { String(format: "%.6f", $0) } ?? "",
            clip.longitude.map { String(format: "%.6f", $0) } ?? "",
            dayString(clip.recordedAt, timeZone: zone),
            timeString(clip.recordedAt, timeZone: zone),
            clip.light,
            clip.shot,
            String(clip.take),
            clip.inShot ? "yes" : "no",
            clip.lens,
            String(clip.fps),
            clip.resolution,
            String(format: "%.1f", clip.durationSeconds),
            clip.tags.joined(separator: "; "),
            clip.favourite ? "yes" : "no",
            clip.notes,
            clip.variant ?? "",
            clip.maskFileName ?? "",
            clip.captionsFileName ?? "",
            clip.transcript ?? "",
            (clip.marks ?? []).map { String(format: "%.1f", $0) }.joined(separator: "; ")
        ]
        let added: [String] = [
            clip.displayName ?? "",
            trip.place,
            String(clip.dayNumber),
            day.type.rawValue,
            clip.shake.map { String(format: "%.2f", $0) } ?? "",
            clip.tilt.map { String(format: "%.1f", $0) } ?? "",
            clip.check ?? "",
            clip.zoom.map { String(format: "%.1f", $0) } ?? "",
            clip.isOnPhone ? "yes" : "no",
            clip.songName ?? "",
            clip.songFile ?? "",
            clip.songStart.map { String(format: "%.3f", $0) } ?? ""
        ]
        let colour: [String] = [
            clip.colourProfile ?? "",
            clip.whiteBalance.map { String($0.kelvin) } ?? "",
            clip.whiteBalance.map { String($0.tint) } ?? "",
            clip.iso.map { String($0) } ?? "",
            clip.shutterText ?? "",
            clip.orientationLabel ?? ""
        ]

        let role = clip.roleID.flatMap { id in clip.shotType?.role(withID: id) }
        let creative: [String] = [
            role?.id ?? "",
            role?.title ?? "",
            role?.purpose ?? "",
            coverage.scene.map { String($0) } ?? "",
            coverage.sceneName ?? "",
            coverage.scene == nil ? "" : "geotag",
            clip.plannedLength.map { String(format: "%.1f", $0) } ?? "",
            clip.usable.map { $0 ? "yes" : "no" } ?? "",
            coverage.status?.rawValue ?? ""
        ]
        return first + added + colour + creative
    }



    static let ratingsFileName = "ratings.csv"


    static let allScoreIDs: [String] = {
        var ids: [String] = []
        for category in [OutingCategory.spot, .experience, .stay] {
            for kind in OutingKinds.kinds(in: category) {
                for item in Scores.factors(category: category, kind: kind.id) where !ids.contains(item.id) {
                    ids.append(item.id)
                }
            }
        }
        return ids
    }()



    static var ratingsColumns: [String] {
        ["id", "category", "kind", "name", "detail", "date", "town", "state", "country", "continent", "score",
         "your_score", "estimate", "one_line", "folder"] + allScoreIDs
    }




    private static func writeRatings(_ scored: [Trip], known: Set<UUID>, at root: URL) {
        let url = root.appendingPathComponent(ratingsFileName)
        var rows: [[String: String]] = []
        let existing = (try? String(contentsOf: url, encoding: .utf8)).map(parseCSV) ?? []
        if let header = existing.first {
            for line in existing.dropFirst() {
                var row: [String: String] = [:]
                for (index, name) in header.enumerated() where index < line.count {
                    row[name] = line[index]
                }

                guard let id = row["id"].flatMap(UUID.init(uuidString:)), !known.contains(id) else { continue }
                rows.append(row)
            }
        }
        rows += scored.compactMap(ratingsRow)
        guard !rows.isEmpty || !existing.isEmpty else { return }
        rows.sort { lhs, rhs in
            let left: String = (lhs["date"] ?? "") + " " + (lhs["name"] ?? "")
            let right: String = (rhs["date"] ?? "") + " " + (rhs["name"] ?? "")
            return left < right
        }
        let columns = ratingsColumns
        var lines = [columns.joined(separator: ",")]
        for row in rows {
            lines.append(columns.map { csvField(row[$0] ?? "") }.joined(separator: ","))
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }


    private static func ratingsRow(_ trip: Trip) -> [String: String]? {
        let facts = trip.scoreFacts
        let estimate = trip.scoreEstimate
        let verdict = facts.verdict.trimmingCharacters(in: .whitespacesAndNewlines)
        guard facts.rating != nil || !facts.scores.isEmpty || !verdict.isEmpty else { return nil }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = trip.timeZone(onDay: 1)
        day.dateFormat = "yyyy-MM-dd"
        var row: [String: String] = [:]
        row["id"] = trip.id.uuidString
        row["category"] = trip.category?.rawValue ?? ""
        row["kind"] = trip.kind ?? ""
        row["name"] = trip.place
        row["detail"] = trip.detail ?? ""
        row["date"] = day.string(from: trip.createdAt)
        row["town"] = trip.town(onDay: 1) ?? ""
        row["state"] = trip.state
        row["country"] = trip.country
        row["continent"] = trip.continent
        row["score"] = trip.rankScore.map { Scores.text($0) } ?? ""
        row["your_score"] = facts.rating.map { TripFacts.score($0) } ?? ""
        row["estimate"] = estimate.map { Scores.text($0) } ?? ""
        row["one_line"] = verdict
        row["folder"] = pathInsideLibrary(trip.folderPath)
        for (id, value) in facts.scores {
            row[id] = String(value)
        }
        return row
    }


    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        let scalars = Array(text.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if quoted {
                if scalar == "\"" {
                    if index + 1 < scalars.count && scalars[index + 1] == "\"" {
                        field.unicodeScalars.append(scalar)
                        index += 1
                    } else {
                        quoted = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
            } else {
                switch scalar {
                case "\"":
                    quoted = true
                case ",":
                    row.append(field)
                    field = ""
                case "\n":
                    row.append(field)
                    rows.append(row)
                    row = []
                    field = ""
                case "\r":
                    break
                default:
                    field.unicodeScalars.append(scalar)
                }
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    static func csvField(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}
