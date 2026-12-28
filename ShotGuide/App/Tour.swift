import CoreLocation
import SwiftUI





enum Tour {

    static let page: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-tour"), index + 1 < args.count else { return nil }
        return args[index + 1]
    }()

    static var isOn: Bool { page != nil }


    static let location = CLLocation(latitude: -33.8688, longitude: 151.2093)


    static var openCards: Set<String> {
        switch page {
        case "spot-open": return ["walk@1", "place@1"]
        case "spot-more": return ["place@1"]
        case "spot-quick": return ["walk", "place"]
        default: return []
        }
    }


    static var openMore: Set<String> {
        page == "spot-more" ? ["tripod@1", "upClose@1"] : []
    }


    static var tile: SpotTile? {
        switch page {
        case "spot-travel": return .travel
        case "spot-broll": return .bRoll
        case "spot-sounds": return .sounds
        case "spot-creative": return .creative
        case "spot-after": return .after
        case "spot-info": return .info
        default: return nil
        }
    }
}


struct TourRoot: View {
    let page: String

    @EnvironmentObject var store: TripStore

    var body: some View {
        switch page {
        case "home":
            HomeView()
        case "new-journey":
            NewOutingView(category: .trip) { _ in }
        case "new-spot":
            NewOutingView(category: .spot) { _ in }
        case "new-experience":
            NewOutingView(category: .experience) { _ in }
        case "new-stay":
            NewOutingView(category: .stay) { _ in }
        case "new-idea":
            NewOutingView(category: .idea) { _ in }
        case "pin":
            NavigationStack {
                PinPicker(start: Tour.location.coordinate) { _ in }
            }
        case "scenes":
            NavigationStack { ScenesView() }
        case "scene":
            NavigationStack {
                if let scene = SceneBook.all.first(where: { $0.group == .journey }) ?? SceneBook.all.first {
                    SceneDetail(scene: scene)
                }
            }
        default:
            if let tile = Tour.tile, let trip = trip(for: page) {
                SpotTileSheet(tripID: trip.id, tile: tile)
            } else {
                NavigationStack {
                    if let trip = trip(for: page) {
                        OutingPage(tripID: trip.id)
                    } else {
                        Text("No sample for \(page)")
                    }
                }
            }
        }
    }

    private func trip(for page: String) -> Trip? {
        switch page {
        case "journey": return store.trips.first { $0.category == .trip }
        case _ where page.hasPrefix("spot-"): return store.trips.first { $0.category == .spot && $0.completedAt == nil }
        case "spot": return store.trips.first { $0.category == .spot && $0.completedAt == nil }
        case "experience": return store.trips.first { $0.category == .experience }
        case "stay": return store.trips.first { $0.category == .stay }
        case "idea": return store.trips.first { $0.category == .idea }
        case "completed": return store.trips.first { $0.completedAt != nil }
        default: return nil
        }
    }
}

extension TripStore {


    func fillTourSamples() {
        guard Tour.isOn, trips.isEmpty else { return }
        let lat = Tour.location.coordinate.latitude
        let lon = Tour.location.coordinate.longitude
        func make(_ category: OutingCategory, _ kind: String?, _ name: String, town: String, filmed: Int,
                  nights: Int? = nil, idea: String? = nil, from: String? = nil, to: String? = nil) -> Trip? {
            guard let made = try? createOuting(
                category: category, kind: kind, name: name, nights: nights, state: "New South Wales", countryCode: "AU",
                continent: "Oceania", town: town, latitude: lat, longitude: lon, ideaText: idea,
                journeyMode: category == .trip ? .plane : nil, journeyFrom: from, journeyTo: to) else { return nil }
            for (index, row) in made.listRows.prefix(filmed).enumerated() {
                addClip(Self.tourClip(for: row, number: index + 1), to: made.id)
            }
            return trip(id: made.id)
        }
        _ = make(.stay, "cabin", "Forest hut", town: "Highlands", filmed: 0, nights: 2)
        _ = make(.idea, "skit", "Packing too much", town: "Sydney", filmed: 0,
                 idea: "Packing three bags for one night away")
        if let done = make(.spot, "lookout", "East lookout", town: "Hilltown", filmed: 6) {
            setCompleted(true, tripID: done.id)
        }
        _ = make(.experience, "thrill", "Jet boat", town: "Harbour", filmed: 2)
        if let twin = make(.spot, "falls", "Falls circuit", town: "Hilltown", filmed: 0) {
            fillTwinFalls(twin.id)
        }
        _ = make(.trip, nil, "Sydney to San Francisco", town: "", filmed: 4, from: "Sydney", to: "San Francisco")
    }



    private func fillTwinFalls(_ id: UUID) {
        update(id) { trip in
            trip.detail = "Canyon Lookout"
            trip.quickStop = true
            trip.spots = [AddedSpot(name: "the falls", main: true)]
            trip.legs = [TravelLeg(spot: nil, mode: TravelMode.car.rawValue, passenger: false)]
        }
        guard let trip = trip(id: id) else { return }
        let filmed: [(line: String, stop: Int?)] = [
            ("T1", nil), ("T2", nil), ("W1", nil), ("S1", nil), ("S3", nil), ("S4+S5", nil),
            ("W1", 1), ("W2", 1), ("S1", 1), ("S2", 1), ("S3", 1), ("F1", nil), ("F2", nil)
        ]
        var number = 1
        for item in filmed {
            guard let row = trip.listRows.first(where: { $0.shotLine == item.line && $0.stop == item.stop }) else {
                continue
            }
            addClip(Self.tourClip(for: row, number: number), to: id)
            number += 1
        }
        for line in ["R1", "R2", "R3"] {
            var clip = Self.tourClip(for: ShotRow(shot: .detail), number: number)
            clip.fileName = "TOUR_\(number).jpg"
            clip.shot = "INFO"
            clip.shotLine = line
            clip.section = "info"
            clip.extra = true
            addClip(clip, to: id)
            number += 1
        }
        updateCosts([CostItem(name: "Fuel", amount: 38, day: 1), CostItem(name: "Parking", amount: 0, day: 1),
                     CostItem(name: "Coffee", amount: 6.5, day: 1)], tripID: id, day: 1)
    }

    private static func tourClip(for row: ShotRow, number: Int) -> Clip {
        var variant: String? = nil
        if let index = row.half ?? row.variant, row.shot.variants.indices.contains(index) {
            variant = row.shot.variants[index]
        }
        var clip = Clip(
            fileName: "TOUR_\(number).mov", shot: row.shot.rawValue, take: 1, variant: variant,
            recordedAt: Date().addingTimeInterval(Double(number - 20) * 300), timeZoneID: TimeZone.current.identifier,
            durationSeconds: 8, latitude: Tour.location.coordinate.latitude,
            longitude: Tour.location.coordinate.longitude, light: "Daylight", lens: "1x", fps: 30,
            resolution: "4K", inShot: false, tags: [], favourite: false, notes: "")
        clip.role = row.role
        clip.stop = row.stop

        clip.shotLine = row.shotLine
        clip.section = row.section
        return clip
    }
}
