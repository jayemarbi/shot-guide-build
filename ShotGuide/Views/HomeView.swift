import SwiftUI





struct HomeView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @State private var path = NavigationPath()
    @State private var starting: OutingCategory? = nil
    @State private var toDelete: Trip? = nil


    enum Route: Hashable {
        case scenes
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {

                if let expiry = InstallInfo.expiry, expiry.timeIntervalSinceNow <= 14 * 86400 {
                    Section {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            InstallLine(expiry: expiry, now: context.date)
                        }
                    }
                }
                newSection
                carryOnSection
                completedSection
            }
            .navigationTitle("Shot Guide")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HomeStatus()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.scenes) {
                        Text("Scenes")
                            .fontWeight(.semibold)
                    }
                }
            }
            .onAppear { location.start() }
            .navigationDestination(for: UUID.self) { id in
                OutingPage(tripID: id)
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .scenes:
                    ScenesView()
                }
            }
            .sheet(item: $starting) { category in
                NewOutingView(category: category) { made in
                    starting = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        path.append(made.id)
                    }
                }
            }
            .alert(
                "Delete this?",
                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                presenting: toDelete
            ) { trip in
                Button("Delete it and \(trip.clips.count) clips", role: .destructive) {
                    store.deleteTrip(trip.id)
                }
                Button("Cancel", role: .cancel) {}
            } message: { trip in
                Text("\(trip.place) and its clips will be removed from this phone. Copy them to your SSD first.")
            }
        }

        .alert(
            store.recoveredCount == 1 ? "1 take recovered" : "\(store.recoveredCount) takes recovered",
            isPresented: Binding(get: { store.recoveredCount > 0 }, set: { if !$0 { store.recoveredCount = 0 } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The app closed while recording. What was filmed is back in its outing as Grab footage, marked recovered.")
        }
    }



    private var newSection: some View {
        Section {
            ForEach([OutingCategory.trip, .spot, .experience, .stay, .idea]) { category in
                newRow(category)
            }
        } header: {
            Text("New")
        }
    }


    @ViewBuilder
    private var carryOnSection: some View {
        let open = store.trips.filter { $0.completedAt == nil }
            .sorted { $0.lastActivity > $1.lastActivity }
        if !open.isEmpty {
            Section {
                ForEach(open) { trip in
                    NavigationLink(value: trip.id) {
                        OutingRow(trip: trip)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            store.setCompleted(true, tripID: trip.id)
                        } label: {
                            Label("Completed", systemImage: "checkmark.circle.fill")
                        }
                        .tint(.green)
                    }
                    .swipeActions {
                        deleteButton(trip)
                    }
                }
            } header: {
                Text("Carry on")
            } footer: {
                Text("Swipe right when you've got everything, or tap Mark completed at the bottom of its page.")
            }
        }
    }


    @ViewBuilder
    private var completedSection: some View {
        let done = store.trips.filter { $0.completedAt != nil }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        if !done.isEmpty {
            Section {
                ForEach(done) { trip in
                    NavigationLink(value: trip.id) {
                        OutingRow(trip: trip)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            store.setCompleted(false, tripID: trip.id)
                        } label: {
                            Label("Reopen", systemImage: "arrow.uturn.backward")
                        }
                        .tint(.orange)
                    }
                    .swipeActions {
                        deleteButton(trip)
                    }
                }
            } header: {
                Text("Completed")
            } footer: {
                Text("Tap one to tag its clips and copy it to the SSD. Swipe right to reopen it.")
            }
        }
    }

    private func deleteButton(_ trip: Trip) -> some View {
        Button {
            toDelete = trip
        } label: {
            Label("Delete", systemImage: "trash")
        }
        .tint(.red)
    }

    private func newRow(_ category: OutingCategory) -> some View {
        Button {
            starting = category
        } label: {
            HStack(spacing: 14) {
                Image(systemName: category.symbol)
                    .font(.title3)
                    .frame(width: 40, height: 40)
                    .background(Color.orange.opacity(0.17), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.title)
                        .font(.headline)
                    Text(category.line)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
    }
}



struct HomeStatus: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack(spacing: 10) {
                if let minutes = store.minutesOfVideoLeft {
                    SpaceBar(minutes: minutes, fraction: store.spaceFraction)
                }
                if let coordinate = location.location?.coordinate,
                   let golden = GoldenHour.text(at: context.date, latitude: coordinate.latitude,
                                                longitude: coordinate.longitude) {
                    Label(golden, systemImage: "sun.horizon.fill")
                        .foregroundStyle(Color.orange)
                }
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .labelStyle(TightLabel())
        }
    }
}


struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}


enum GoldenHour {

    static func text(at date: Date, latitude: Double, longitude: Double) -> String? {
        let sun = SunCalc.elevation(at: date, latitude: latitude, longitude: longitude)
        if sun.degrees >= 0 && sun.degrees < 6 {
            return "Golden now"
        }
        guard let next = SunCalc.nextCrossing(of: 6, rising: sun.degrees < 0, after: date, latitude: latitude,
                                              longitude: longitude) else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: next)
    }


    static func storageText(_ bytes: Int64) -> String {
        let gb = Double(max(bytes, 0)) / 1_000_000_000
        if gb >= 10 {
            return "\(Int(gb)) GB free"
        }
        if gb >= 1 {
            return String(format: "%.1f GB free", gb)
        }
        return "\(Int(gb * 1000)) MB free"
    }
}


struct OutingPage: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore

    var body: some View {
        if store.trip(id: tripID)?.category == .idea {
            IdeaView(ideaID: tripID)
        } else {
            TripView(tripID: tripID)
        }
    }
}


struct OutingRow: View {
    let trip: Trip

    var showsDay = false
    var tripStart: Date? = nil

    @EnvironmentObject var store: TripStore

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: trip.outingSymbol)
                .frame(width: 28)
                .foregroundStyle(Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.place)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            progress
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        guard showsDay, let tripStart else {
            return trip.outingLine + scoreTag
        }
        let calendar = Calendar.current
        let day = (calendar.dateComponents([.day], from: calendar.startOfDay(for: tripStart),
                                           to: calendar.startOfDay(for: trip.createdAt)).day ?? 0) + 1
        return "Day \(day) · " + trip.outingLine + scoreTag
    }


    private var scoreTag: String {
        guard trip.isScored else { return "" }
        if let rating = trip.scoreFacts.rating {
            return " · " + TripFacts.score(rating) + "/10"
        }
        if let estimate = trip.scoreEstimate {
            return " · ≈" + Scores.text(estimate) + "/10"
        }
        return ""
    }

    @ViewBuilder
    private var progress: some View {
        if trip.category == .idea {
            let beats = trip.beats?.count ?? 0
            if beats > 0 && store.isFilmed(trip) {
                Label("\(beats)/\(beats)", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.green)
            } else {
                Text("\(store.beatsFilmed(trip)) of \(beats)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        } else if trip.isComplete {
            Label(trip.progressLine.replacingOccurrences(of: " of ", with: "/"), systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.green)
        } else {
            Text(trip.progressLine)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}


struct LibraryView: View {
    let category: OutingCategory

    @EnvironmentObject var store: TripStore
    @State private var toDelete: Trip? = nil

    private var items: [Trip] {
        store.trips.filter { category == .trip ? ($0.category == .trip || $0.category == nil) : $0.category == category }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var footer: String {
        switch category {
        case .trip:
            return "Journeys: the big moves between places, filed by date. Trips from before 1.49 stay as they were."
        case .spot, .experience, .stay, .idea:
            return "Filed by where they were filmed: Library › country › state › town › \(category.plural)."
        }
    }

    var body: some View {
        List {
            Section {
                if items.isEmpty {
                    Text("None yet. Start one from the home page.")
                        .foregroundStyle(.secondary)
                }
                ForEach(items) { trip in
                    NavigationLink(value: trip.id) {
                        OutingRow(trip: trip)
                    }
                    .swipeActions {
                        Button {
                            toDelete = trip
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
            } footer: {
                Text(footer)
            }
        }
        .navigationTitle(category.plural)
        .alert(
            "Delete this?",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
            presenting: toDelete
        ) { trip in
            Button("Delete it and \(trip.clips.count) clips", role: .destructive) {
                store.deleteTrip(trip.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { trip in
            Text("\(trip.place) and its clips will be removed from this phone. Copy them to your SSD or PC first.")
        }
    }
}


struct FilingView: View {
    @EnvironmentObject var store: TripStore

    var body: some View {
        let paths = store.trips.map { TripStore.pathInsideLibrary($0.folderPath) }.sorted()
        let grouped = Dictionary(grouping: paths) { path in
            path.split(separator: "/").first.map(String.init) ?? ""
        }
        List {
            Section {
                Text("One rule for everything: where it was filmed, then what it is, like Oceania › New Zealand › Otago › "
                    + "Queenstown › Experiences. Journeys go in Journeys, by date.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(grouped.keys.sorted(), id: \.self) { top in
                Section(top) {
                    ForEach(grouped[top] ?? [], id: \.self) { path in
                        Text(path.split(separator: "/").dropFirst().joined(separator: " › "))
                            .font(.subheadline)
                    }
                }
            }
            Section {
            } footer: {
                Text("On the SSD it's the same, inside the Shot Guide folder. A second visit is its own folder, so going back "
                    + "for sunset never mixes with the first time. Trips from before 1.29 stay where they were filed.")
            }
        }
        .navigationTitle("Where it's filed")
    }
}


struct InstallLine: View {
    let expiry: Date
    let now: Date

    var body: some View {
        if expiry.timeIntervalSince(now) <= 2 * 86400 {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "hourglass")
                    .frame(width: 28)
                    .foregroundStyle(Color.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(InstallInfo.urgentTitle(expiry: expiry, now: now))
                        .font(.headline)
                        .foregroundStyle(Color.orange)
                    Text("Reinstall from the PC before your next trip. Your trips and clips stay.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Label("This install runs out " + InstallInfo.dayAndTime(expiry), systemImage: "hourglass")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
