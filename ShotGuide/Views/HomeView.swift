import SwiftUI


final class ShootRouter: ObservableObject {
    @Published var path = NavigationPath()

    func open(_ route: HomeView.Route) {
        path.append(route)
    }

    func show(_ tripID: UUID) {
        path.append(tripID)
    }


    func replace(with tripID: UUID, then route: HomeView.Route? = nil) {
        var next = NavigationPath()
        next.append(tripID)
        if let route {
            next.append(route)
        }
        path = next
    }

    func home() {
        path = NavigationPath()
    }
}



struct HomeView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var places: WhereFinder
    @StateObject private var router = ShootRouter()
    @State private var filming: FilmRequest? = nil
    @State private var problem: String? = nil
    @State private var confirmed = false


    enum Route: Hashable {
        case scenes
        case guided
        case setup(GuideContext)
        case planned
        case library
        case adding(UUID)
        case shoots
        case done(UUID)
        case clips(UUID, copyNow: Bool)
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            page
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: UUID.self) { id in
                    OutingPage(tripID: id)
                }
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                }
        }
        .environmentObject(router)
        .fullScreenCover(item: $filming) { request in
            FilmRequestScreen(request: request)
        }
        .alert("Couldn't open the camera", isPresented: problemShowing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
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

    private var problemShowing: Binding<Bool> {
        Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if let trip = store.openShoots.first {
                    continueCard(trip)
                }
                cards
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            QuickCaptureButton(action: quickCapture)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.black)
        }
        .onAppear(perform: appeared)
#if targetEnvironment(simulator)

        .task { await packs.installTestPack() }
#endif
        .onChange(of: location.location) { _, latest in
            places.update(latest)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Shot Guide")
                .font(.largeTitle.bold())
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(statusLine(at: context.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let expiry = InstallInfo.expiry, expiry.timeIntervalSinceNow <= 14 * 86400 {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    InstallLine(expiry: expiry, now: context.date)
                }
            }
        }
        .padding(.bottom, 4)
    }

    private func statusLine(at date: Date) -> String {
        var parts: [String] = []
        if let coordinate = location.location?.coordinate,
           let golden = GoldenHour.text(at: date, latitude: coordinate.latitude, longitude: coordinate.longitude) {
            parts.append(golden == "Golden now" ? golden : "Golden hour " + golden)
        }
        if let minutes = store.minutesOfVideoLeft {
            parts.append(minutes >= 120 ? "\(minutes / 60) h of 4K left" : "\(minutes) min of 4K left")
        }
        return parts.joined(separator: " · ")
    }

    private func continueCard(_ trip: Trip) -> some View {
        NavigationLink(value: trip.id) {
            PictureCard(ratio: 1.6, eyebrow: "Continue", title: trip.place, line: continueLine(trip)) {
                TripPicture(trip: trip, preferNext: true)
            }
        }
        .buttonStyle(.plain)
    }

    private func continueLine(_ trip: Trip) -> String {
        if let item = trip.nextItem {
            return "Next: " + item.shownName(in: packs.catalogue)
        }
        return trip.clips.count == 1 ? "1 clip" : "\(trip.clips.count) clips"
    }

    private var cards: some View {
        VStack(spacing: 12) {
            NavigationLink(value: Route.guided) {
                CardRow(symbol: "safari", title: "Guided shoot", line: "Say what you're doing, get a plan")
            }
            NavigationLink(value: Route.planned) {
                CardRow(symbol: "list.bullet", title: "Planned shoot", line: "Film a brief from your PC, or your own list")
            }
            HStack(spacing: 12) {
                NavigationLink(value: Route.library) {
                    HomeTile(symbol: "square.grid.2x2", title: "Shot library")
                }
                NavigationLink(value: Route.shoots) {
                    HomeTile(symbol: "folder", title: "My shoots")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .scenes:
            ScenesView()
        case .guided:
            GuidedStartView()
        case .setup(let guide):
            GuidedSetupView(guide: guide)
        case .planned:
            PlannedView()
        case .library:
            ShotLibraryView()
        case .adding(let id):
            ShotLibraryView(adding: id)
        case .shoots:
            MyShootsView()
        case .done(let id):
            ShootDoneView(tripID: id)
        case .clips(let id, let copyNow):
            TripView(tripID: id, copyNow: copyNow)
        }
    }

    private func appeared() {
        location.start()
        places.update(location.location)

        if !confirmed && !packs.catalogue.shots.isEmpty {
            packs.confirmOpened()
        }
        confirmed = true
    }


    private func quickCapture() {
        do {
            let trip = try store.quickCaptureShoot(open: store.activeShoot()?.id,
                                                   near: places.names(near: location.location))
            filming = FilmRequest(tripID: trip.id, quick: true)
        } catch {
            problem = error.localizedDescription
        }
    }
}


private struct HomeTile: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
        .contentShape(Rectangle())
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
        if let trip = store.trip(id: tripID), trip.shoot != nil, trip.completedAt == nil {
            ShootView(tripID: tripID)
        } else if store.trip(id: tripID)?.category == .idea {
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
