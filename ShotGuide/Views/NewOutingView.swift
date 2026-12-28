import CoreLocation
import SwiftUI





struct NewOutingView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @Environment(\.dismiss) private var dismiss

    let category: OutingCategory
    var onCreated: (Trip) -> Void

    @State private var name = ""
    @State private var kind: String
    @State private var ideaText = ""
    @State private var partOf: UUID? = nil
    @State private var mode = JourneyMode.plane
    @State private var from = ""
    @State private var to = ""
    @State private var continent = ""
    @State private var countryCode = ""
    @State private var state = ""
    @State private var town = ""
    @State private var lookedUp = false
    @State private var lookupFailed = false
    @State private var errorText: String? = nil

    @State private var pin: PinnedPlace? = nil
    @State private var pinning = false
    @State private var gear: Set<String> = GearToggles.saved

    @State private var autoName = ""

    init(category: OutingCategory, onCreated: @escaping (Trip) -> Void) {
        self.category = category
        self.onCreated = onCreated
        _kind = State(initialValue: OutingKinds.kinds(in: category).first?.id ?? "")
    }


    private var usesLocation: Bool { category != .trip }


    private var usesGear: Bool { category == .spot || category == .experience || category == .stay }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    if category == .trip {
                        journeyForm
                    } else {
                        outingForm
                    }
                    if let errorText {
                        Text(errorText)
                            .foregroundStyle(.red)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("New \(category.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start", action: create)
                        .disabled(!canCreate)
                }
            }
            .navigationDestination(isPresented: $pinning) {
                PinPicker(start: pin?.coordinate ?? location.location?.coordinate) { place in
                    usePin(place)
                }
            }
            .onChange(of: from) { _, _ in nameJourney() }
            .onChange(of: to) { _, _ in nameJourney() }
            .onChange(of: continent) { _, newValue in
                if !countryCode.isEmpty && GeoData.continent(for: countryCode) != newValue {
                    countryCode = ""
                    state = ""
                }
            }
            .onChange(of: countryCode) { oldValue, _ in
                if !oldValue.isEmpty {
                    state = ""
                }
            }
            .onAppear {
                guard usesLocation else { return }
                location.start()
                if location.isDenied {
                    lookupFailed = true
                }
                if let current = location.location {
                    lookUp(current)
                }
            }
            .onReceive(location.$location) { newLocation in
                if usesLocation, let newLocation, !lookedUp {
                    lookUp(newLocation)
                }
            }
        }
    }



    @ViewBuilder
    private var outingForm: some View {
        FormLabel("What kind?")
        TileGrid(choices: KindTiles.choices(for: category), selected: $kind)
        FormLabel("Name")
        nameField
        if category == .idea {
            FormLabel("The idea")
            TextField("What's the idea?", text: $ideaText, axis: .vertical)
                .lineLimit(3...8)
                .formBox()
            if !earlierIdeas.isEmpty {
                HStack {
                    Text("Part of an earlier idea")
                    Spacer()
                    Picker("Part of an earlier idea", selection: $partOf) {
                        Text("No").tag(UUID?.none)
                        ForEach(earlierIdeas) { idea in
                            Text(idea.place).tag(UUID?.some(idea.id))
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(.orange)
                }
                .padding(.vertical, -6)
                .formBox()
            }
        }
        FormLabel("Where")
        WhereLine(text: whereText, pinned: pin != nil) {
            pinning = true
        }
        if lookupFailed && countryCode.isEmpty {
            handPicked
        }
        if usesGear {
            FormLabel("Bringing")
            GearToggles(gear: $gear)
        }
    }

    @ViewBuilder
    private var journeyForm: some View {
        FormLabel("How?")
        TileGrid(choices: KindTiles.journeys, selected: Binding(
            get: { mode.rawValue },
            set: { mode = JourneyMode(rawValue: $0) ?? .plane }))
        FormLabel("From")
        TextField("Like Sydney", text: $from)
            .textInputAutocapitalization(.words)
            .formBox()
        FormLabel("To")
        TextField("Like San Francisco", text: $to)
            .textInputAutocapitalization(.words)
            .formBox()
    }

    private var nameField: some View {
        HStack {
            TextField(category.namePrompt, text: $name)
                .textInputAutocapitalization(.words)
            if !name.isEmpty {
                Button {
                    name = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .formBox()
    }


    private var handPicked: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Continent")
                Spacer()
                Picker("Continent", selection: $continent) {
                    Text("Choose").tag("")
                    ForEach(GeoData.continents, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .labelsHidden()
            }
            Divider()
            HStack {
                Text("Country")
                Spacer()
                Picker("Country", selection: $countryCode) {
                    Text("Choose").tag("")
                    ForEach(GeoData.countries(in: continent), id: \.self) { code in
                        Text(GeoData.countryName(code)).tag(code)
                    }
                }
                .labelsHidden()
                .disabled(continent.isEmpty)
            }
            Divider()
            HStack {
                Text("State")
                Spacer()
                if let subdivisions = GeoData.subdivisions[countryCode] {
                    Picker("State", selection: $state) {
                        Text("Choose").tag("")
                        ForEach(subdivisions, id: \.self) { subdivision in
                            Text(subdivision.name).tag(subdivision.name)
                        }
                    }
                    .labelsHidden()
                } else {
                    TextField("State", text: $state)
                        .multilineTextAlignment(.trailing)
                }
            }
            Divider()
            TextField("Closest town", text: $town)
                .textInputAutocapitalization(.words)
                .padding(.vertical, 10)
        }
        .tint(.orange)
        .formBox()
    }




    private var earlierIdeas: [Trip] {
        store.ideas.sorted { $0.createdAt > $1.createdAt }
    }


    private func nameJourney() {
        guard category == .trip else { return }
        let a = from.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = to.trimmingCharacters(in: .whitespacesAndNewlines)
        name = [a, b].filter { !$0.isEmpty }.joined(separator: " to ")
    }


    private var whereText: String {
        if let pin, !pin.line.isEmpty {
            return [pin.town, pin.stateName].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        if pin != nil {
            return "Pin dropped"
        }
        let place = [town, state].filter { !$0.isEmpty }.joined(separator: ", ")
        if !place.isEmpty {
            return place
        }
        if lookupFailed {
            return location.isDenied ? "Location is off" : "No signal for place names"
        }
        return "Finding where you are…"
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCreate: Bool {
        !trimmedName.isEmpty && (category == .trip || !countryCode.isEmpty)
    }


    private func suggest(_ suggestion: String) {
        guard category == .spot, !suggestion.isEmpty, name.isEmpty || name == autoName else { return }
        name = suggestion
        autoName = suggestion
    }



    private func lookUp(_ found: CLLocation) {
        lookedUp = true
        CLGeocoder().reverseGeocodeLocation(found) { placemarks, _ in
            DispatchQueue.main.async {

                guard pin == nil else { return }
                guard let mark = placemarks?.first, let code = mark.isoCountryCode else {
                    lookupFailed = true
                    return
                }
                apply(PinnedPlace.from(mark, at: found.coordinate), countryCode: code)
                suggest(mark.areasOfInterest?.first ?? "")
            }
        }
    }

    private func apply(_ place: PinnedPlace, countryCode code: String) {
        guard !code.isEmpty else { return }
        continent = GeoData.continent(for: code)
        countryCode = code

        let area = place.stateName
        DispatchQueue.main.async { state = area }
        town = place.town
    }


    private func usePin(_ place: PinnedPlace) {
        pin = place
        apply(place, countryCode: place.countryCode)
        suggest(place.name)
    }

    private func create() {
        let coordinate = pin?.coordinate ?? (usesLocation ? location.location?.coordinate : nil)
        if usesGear {
            GearToggles.save(gear)
        }
        do {
            let made = try store.createOuting(
                category: category,
                kind: category == .trip ? nil : kind,
                name: trimmedName,
                state: usesLocation ? state.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                countryCode: usesLocation ? countryCode : "",
                continent: usesLocation ? continent : "",
                town: usesLocation ? town : "",
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude,
                driving: mode == .car,
                ideaText: ideaText,
                inspiredBy: nil,
                region: nil,
                journeyMode: category == .trip ? mode : nil,
                journeyFrom: from,
                journeyTo: to,
                journeyConditions: nil,
                partOfIdea: category == .idea ? partOf : nil,
                gear: usesGear ? Array(gear).sorted() : nil,
                pinned: pin != nil)
            onCreated(made)
        } catch {
            errorText = "Couldn't make its folder: \(error.localizedDescription)"
        }
    }
}
