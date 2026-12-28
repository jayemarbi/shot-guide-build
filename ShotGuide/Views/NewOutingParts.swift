import CoreLocation
import MapKit
import SwiftUI





struct FormLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 14)
    }
}


struct FormBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    func formBox() -> some View {
        modifier(FormBox())
    }
}


struct TileChoice: Identifiable, Hashable {
    let id: String
    let title: String
    let line: String
    let symbol: String
}


struct TileGrid: View {
    let choices: [TileChoice]
    @Binding var selected: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(choices) { choice in
                let on = choice.id == selected
                Button {
                    selected = choice.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: choice.symbol)
                            .font(.title3)
                            .frame(width: 28)
                            .foregroundStyle(on ? Color.orange : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(choice.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(choice.line)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 66, maxHeight: .infinity, alignment: .leading)
                    .background(on ? Color.orange.opacity(0.18) : Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? Color.orange : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }
}


enum KindTiles {
    static func choices(for category: OutingCategory) -> [TileChoice] {
        OutingKinds.kinds(in: category).map { kind in
            let words = text[category.rawValue + "/" + kind.id]
            return TileChoice(id: kind.id, title: words?.0 ?? kind.title, line: words?.1 ?? kind.line,
                              symbol: kind.symbol)
        }
    }

    static let journeys: [TileChoice] = [
        TileChoice(id: JourneyMode.plane.rawValue, title: "Plane", line: "Airports, takeoff and the view below",
                   symbol: JourneyMode.plane.symbol),
        TileChoice(id: JourneyMode.train.rawValue, title: "Train", line: "Stations and the view rolling past",
                   symbol: JourneyMode.train.symbol),
        TileChoice(id: JourneyMode.boat.rawValue, title: "Boat", line: "Ferries, cruises and open water",
                   symbol: JourneyMode.boat.symbol),
        TileChoice(id: JourneyMode.car.rawValue, title: "Car", line: "Road trips and long drives",
                   symbol: JourneyMode.car.symbol)
    ]

    private static let text: [String: (String, String)] = [
        "spot/hike": ("Hike", "Trails, forest walks, summits and ridges"),
        "spot/falls": ("Waterfall", "Falls, rainforest walks and swimming holes"),
        "spot/beach": ("Beach", "Beaches, headlands and coastal walks"),
        "spot/lake": ("Lake", "Alpine lakes, rivers and still water"),
        "spot/lookout": ("Lookout", "A view you drive or walk up to"),
        "spot/town": ("Town", "Streets, markets, cafés and landmarks"),
        "spot/snow": ("Snow", "Snowy walks, fields and peaks"),
        "spot/drive": ("Drive", "A scenic drive with stops on the way"),
        "spot/other": ("Other", "Canyons, deserts, gardens, anything else"),
        "experience/thrill": ("Thrill", "Jet boats, bungy, skydives and ziplines"),
        "experience/scenic": ("Scenic", "Helicopters, gondolas, scenic trains and ferries"),
        "experience/active": ("Active", "Kayaking, snorkelling, surfing and horse rides"),
        "experience/animals": ("Animals", "Whale watching, sanctuaries and safaris"),
        "experience/food": ("Food", "Food tours, markets, bakeries and wineries"),
        "experience/culture": ("Culture", "Festivals, shows, museums and night markets"),
        "experience/relax": ("Relax", "Hot springs, spas, pools and beach clubs"),
        "stay/unique": ("Unique", "Glass domes, treehouses and overwater villas"),
        "stay/cabin": ("Cabin", "Mountain huts and cabins in the woods"),
        "stay/camping": ("Camping", "Tents, swags and overnight hikes"),
        "stay/van": ("Van", "Campervans and motorhomes, wherever you park"),
        "stay/hotel": ("Hotel", "When the pool, view or room is worth showing"),
        "idea/skit": ("Skit", "A joke line and a bit of acting"),
        "idea/recreation": ("Recreation", "A famous film moment acted out"),
        "idea/talk": ("Talk", "A script read to camera at home"),
        "idea/other": ("Other", "Any other piece you plan")
    ]
}



struct GearToggles: View {
    @Binding var gear: Set<String>

    static let all: [(key: String, title: String, symbol: String)] = [
        ("tripod", "Tripod", "camera.on.rectangle"),
        ("gimbal", "Gimbal", "gyroscope"),
        ("mounted", "Mount", "figure.walk")
    ]

    private static let savedKey = "newOutingGear"

    static var saved: Set<String> {
        if let list = UserDefaults.standard.array(forKey: savedKey) as? [String] {
            return Set(list)
        }
        return Set(all.map(\.key))
    }

    static func save(_ gear: Set<String>) {
        UserDefaults.standard.set(Array(gear).sorted(), forKey: savedKey)
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Self.all, id: \.key) { item in
                let on = gear.contains(item.key)
                Button {
                    if on { gear.remove(item.key) } else { gear.insert(item.key) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? Color.orange : Color.secondary)
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(on ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(on ? Color.orange.opacity(0.18) : Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? Color.orange : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }
}


struct PinnedPlace: Equatable {
    var coordinate: CLLocationCoordinate2D

    var name: String
    var town: String
    var stateName: String
    var countryCode: String
    var countryName: String


    var line: String {
        [town, stateName, countryName].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func == (a: PinnedPlace, b: PinnedPlace) -> Bool {
        a.coordinate.latitude == b.coordinate.latitude && a.coordinate.longitude == b.coordinate.longitude
            && a.name == b.name && a.line == b.line
    }

    static func from(_ mark: CLPlacemark, at coordinate: CLLocationCoordinate2D) -> PinnedPlace {
        let code = mark.isoCountryCode ?? ""
        return PinnedPlace(
            coordinate: coordinate,
            name: mark.areasOfInterest?.first ?? "",
            town: mark.locality ?? mark.subAdministrativeArea ?? "",
            stateName: code.isEmpty ? (mark.administrativeArea ?? "")
                : GeoData.stateName(from: mark.administrativeArea ?? "", countryCode: code),
            countryCode: code,
            countryName: code.isEmpty ? (mark.country ?? "") : GeoData.countryName(code))
    }
}



struct PinPicker: View {
    let start: CLLocationCoordinate2D?
    var onUse: (PinnedPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var position: MapCameraPosition
    @State private var center: CLLocationCoordinate2D?
    @State private var place: PinnedPlace? = nil
    @State private var looking = false
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var geocoder = CLGeocoder()

    init(start: CLLocationCoordinate2D?, onUse: @escaping (PinnedPlace) -> Void) {
        self.start = start
        self.onUse = onUse
        let middle = start ?? CLLocationCoordinate2D(latitude: -25, longitude: 134)
        _position = State(initialValue: .region(MKCoordinateRegion(center: middle, latitudinalMeters: 1500,
                                                                    longitudinalMeters: 1500)))
        _center = State(initialValue: start)
    }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
        }
        .mapStyle(.standard(elevation: .realistic))
        .onMapCameraChange(frequency: .onEnd) { context in
            center = context.region.center
            lookUp(context.region.center)
        }
        .overlay {
            Image(systemName: "mappin")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.orange)
                .shadow(radius: 3)
                .offset(y: -22)
                .allowsHitTesting(false)
        }
        .safeAreaInset(edge: .top) { searchBox }
        .safeAreaInset(edge: .bottom) { card }
        .navigationTitle("Drop a pin")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let start { lookUp(start) }
        }
    }

    private var searchBox: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search a place", text: $query)
                    .submitLabel(.search)
                    .onSubmit(search)
                if !query.isEmpty {
                    Button {
                        query = ""
                        results = []
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                }
            }
            .formBox()
            if !results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(results.prefix(5), id: \.self) { item in
                        Button {
                            go(to: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "Place").foregroundStyle(.primary)
                                Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(cardTitle)
                .font(.headline)
            if let place, !place.line.isEmpty {
                Text(place.line)
                    .foregroundStyle(.secondary)
            }
            if let golden = goldenLine {
                Label(golden, systemImage: "sun.horizon.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
            }
            Button {
                if let place {
                    onUse(place)
                    dismiss()
                }
            } label: {
                Text("Use this pin")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(place == nil || looking)
            .padding(.top, 10)
            Text("Drag the map to the start, like the trail entrance. It stays put while you film.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .padding(16)
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var cardTitle: String {
        if looking && place == nil { return "Finding the place…" }
        guard let place else { return "Drag the map to place the pin" }
        return place.name.isEmpty ? (place.town.isEmpty ? "Dropped pin" : place.town) : place.name
    }


    private var goldenLine: String? {
        guard let spot = center ?? start,
              let time = GoldenHour.text(at: Date(), latitude: spot.latitude, longitude: spot.longitude) else {
            return nil
        }
        return time == "Golden now" ? "Golden hour now here" : "Golden hour \(time) here"
    }

    private func lookUp(_ coordinate: CLLocationCoordinate2D) {
        geocoder.cancelGeocode()
        looking = true
        let spot = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        geocoder.reverseGeocodeLocation(spot) { marks, _ in
            DispatchQueue.main.async {
                looking = false
                if let mark = marks?.first {
                    place = PinnedPlace.from(mark, at: coordinate)
                } else {

                    place = PinnedPlace(coordinate: coordinate, name: "", town: "", stateName: "", countryCode: "",
                                        countryName: "")
                }
            }
        }
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let middle = center ?? start {
            request.region = MKCoordinateRegion(center: middle, latitudinalMeters: 200_000, longitudinalMeters: 200_000)
        }
        MKLocalSearch(request: request).start { response, _ in
            DispatchQueue.main.async {
                results = response?.mapItems ?? []
            }
        }
    }

    private func go(to item: MKMapItem) {
        let coordinate = item.placemark.coordinate
        results = []
        query = item.name ?? query
        position = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800))
        center = coordinate
        lookUp(coordinate)
    }
}


struct WhereLine: View {
    let text: String
    let pinned: Bool
    var onPin: () -> Void

    var body: some View {
        Button(action: onPin) {
            HStack(spacing: 8) {
                Image(systemName: pinned ? "mappin.circle.fill" : "location")
                    .foregroundStyle(pinned ? Color.orange : Color.secondary)
                Text(text)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(pinned ? "Move" : "Drop a pin")
                    .foregroundStyle(.orange)
            }
            .formBox()
        }
        .buttonStyle(.plain)
    }
}
