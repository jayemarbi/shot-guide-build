import CoreLocation
import SwiftUI




struct GuidedStartView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var places: WhereFinder
    @EnvironmentObject var router: ShootRouter
    @State private var problem: String? = nil

    private var guides: [GuideContext] {
        packs.guides.contexts.filter { $0.id != "custom" }
    }

    private var custom: GuideContext? {
        packs.guides.contexts.first { $0.id == "custom" }
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if guides.isEmpty {
                    Text("Nothing to plan from yet. Add the Shot Guide Pack in Planned shoot.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                tiles
                if let custom {
                    otherButton(custom)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle("What are you filming?")
        .navigationBarTitleDisplayMode(.large)
        .alert("Couldn't start the shoot", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(guides) { guide in
                NavigationLink(value: HomeView.Route.setup(guide)) {
                    PictureCard(ratio: 1.3, title: guide.name) {
                        ShotPicture(shot: picture(for: guide))
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func picture(for guide: GuideContext) -> CatalogueShot? {
        let first = guide.slots.first { $0.level == "essential" } ?? guide.slots.first
        guard let ref = first?.shots.first else { return nil }
        return packs.catalogue.resolve(ref)?.shot
    }

    private func otherButton(_ guide: GuideContext) -> some View {
        Button {
            if guide.slots.isEmpty {
                startEmpty(guide)
            } else {
                router.open(.setup(guide))
            }
        } label: {
            CardRow(symbol: "plus", title: "Something else")
        }
        .buttonStyle(.plain)
    }


    private func startEmpty(_ guide: GuideContext) {
        let plan = ShootPlan(source: "list", context: guide.id)
        do {
            let coordinate = location.location?.coordinate
            let trip = try store.startShoot(name: ShootNames.time(Date()) + " shoot", plan: plan,
                                            near: places.names(near: location.location),
                                            latitude: coordinate?.latitude, longitude: coordinate?.longitude)
            router.replace(with: trip.id, then: .adding(trip.id))
        } catch {
            problem = error.localizedDescription
        }
    }
}


enum ShootNames {
    static func time(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 4..<12: return "Morning"
        case 12..<17: return "Afternoon"
        case 17..<22: return "Evening"
        default: return "Night"
        }
    }
}


private struct LightNow {
    var light = "day"
    var askSunset = false

    static func at(_ date: Date, location: CLLocation?) -> LightNow {
        var out = LightNow()
        guard let coordinate = location?.coordinate else {
            let hour = Calendar.current.component(.hour, from: date)
            out.light = hour >= 7 && hour < 18 ? "day" : "dark"
            return out
        }
        let sun = SunCalc.elevation(at: date, latitude: coordinate.latitude, longitude: coordinate.longitude)
        let sunset = SunCalc.nextCrossing(of: SunCalc.horizon, rising: false, after: date,
                                          latitude: coordinate.latitude, longitude: coordinate.longitude)
        let left = sunset.map { $0.timeIntervalSince(date) }
        if sun.degrees < 0 {
            out.light = "dark"
        } else if sun.degrees < 6 || (left ?? .infinity) < 3600 {
            out.light = "golden"
        }
        out.askSunset = out.light == "golden" || (out.light == "day" && (left ?? .infinity) < 4 * 3600)
        return out
    }
}


struct GuidedSetupView: View {
    let guide: GuideContext

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var places: WhereFinder
    @EnvironmentObject var router: ShootRouter

    @State private var sub: String
    @State private var mode: String
    @State private var people: Int
    @State private var tripod: Bool
    @State private var gimbal: Bool
    @State private var sunsetOpen = false
    @State private var pastSunset = false
    @State private var now = LightNow()
    @State private var problem: String? = nil
    private let remembered: Bool

    init(guide: GuideContext) {
        self.guide = guide
        let defaults = UserDefaults.standard
        let key = "guided." + guide.id
        let savedSub = defaults.string(forKey: key + ".sub") ?? ""
        let known = guide.subs.contains { $0.id == savedSub }
        _sub = State(initialValue: known ? savedSub : (guide.subs.first?.id ?? ""))
        _mode = State(initialValue: defaults.string(forKey: "guidedMode") ?? "light")
        _people = State(initialValue: max(1, defaults.integer(forKey: key + ".people")))
        _tripod = State(initialValue: defaults.object(forKey: key + ".tripod") as? Bool ?? true)
        _gimbal = State(initialValue: defaults.bool(forKey: key + ".gimbal"))
        remembered = defaults.object(forKey: key + ".people") != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !guide.subs.isEmpty {
                    kindQuestion
                }
                amountQuestion
                peopleQuestion
                gearQuestion
                if now.askSunset {
                    sunsetQuestion
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            bottom
        }
        .navigationTitle(guide.name)
        .navigationBarTitleDisplayMode(.large)
        .onAppear { now = LightNow.at(Date(), location: location.location) }
        .alert("Couldn't start the shoot", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func question<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private var kindQuestion: some View {
        question("What kind?") {
            FlowLayout(spacing: 10) {
                ForEach(guide.subs) { kind in
                    ChoiceChip(title: kind.name, on: sub == kind.id) { sub = kind.id }
                }
            }
        }
    }

    private var amountQuestion: some View {
        question("How much do you want to film?") {
            VStack(spacing: 10) {
                amount("light", "Light", "3 to 4 shots, about 5 minutes")
                amount("standard", "Standard", "5 to 8 shots, 10 to 15 minutes")
                amount("cinematic", "Cinematic", "Full creative coverage")
            }
        }
    }

    private func amount(_ value: String, _ title: String, _ line: String) -> some View {
        let on = mode == value
        return Button {
            mode = value
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(on ? Color.orange.opacity(0.22) : ShootStyle.card,
                        in: RoundedRectangle(cornerRadius: ShootStyle.corner))
            .overlay(RoundedRectangle(cornerRadius: ShootStyle.corner)
                .strokeBorder(on ? Color.orange : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var peopleQuestion: some View {
        question("Who's there?") {
            FlowLayout(spacing: 10) {
                ChoiceChip(title: "Just me", on: people == 1) { people = 1 }
                ChoiceChip(title: "Two of us", on: people == 2) { people = 2 }
                ChoiceChip(title: "A group", on: people >= 3) { people = 3 }
            }
        }
    }

    private var gearQuestion: some View {
        question("With you") {
            FlowLayout(spacing: 10) {
                ChoiceChip(title: "Tripod", on: tripod) { tripod.toggle() }
                ChoiceChip(title: "Gimbal", on: gimbal) { gimbal.toggle() }
            }
        }
    }

    private var sunsetQuestion: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                sunsetOpen.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "sunset.fill")
                    Text(pastSunset ? "Going past sunset: yes" : "Going past sunset?")
                    Spacer(minLength: 0)
                    Image(systemName: sunsetOpen ? "chevron.up" : "chevron.down")
                }
                .foregroundStyle(ShootStyle.soft)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if sunsetOpen {
                FlowLayout(spacing: 10) {
                    ChoiceChip(title: "Yes", on: pastSunset) { pastSunset = true }
                    ChoiceChip(title: "No", on: !pastSunset) { pastSunset = false }
                }
            }
        }
    }

    private var bottom: some View {
        VStack(spacing: 8) {
            if remembered {
                Text("Remembered from last time")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            MainButton(title: "Make my plan", action: makePlan)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.black)
    }

    private func remember() {
        let defaults = UserDefaults.standard
        let key = "guided." + guide.id
        defaults.set(mode, forKey: "guidedMode")
        defaults.set(sub, forKey: key + ".sub")
        defaults.set(people, forKey: key + ".people")
        defaults.set(tripod, forKey: key + ".tripod")
        defaults.set(gimbal, forKey: key + ".gimbal")
    }

    private func makePlan() {
        remember()
        var gear = Set<String>()
        if tripod { gear.insert("tripod") }
        if gimbal { gear.insert("gimbal") }
        let kind: String? = sub.isEmpty ? nil : sub
        let light = LightNow.at(Date(), location: location.location)
        let lightEnd: String? = light.askSunset && pastSunset ? "dark" : nil
        var plan = ShootPlan(source: "list", context: guide.id, sub: kind, gear: gear.sorted(), people: people)
        if !guide.slots.isEmpty {
            plan = ShootPlanner.plan(context: guide.id, sub: kind, mode: mode, gear: gear, people: people,
                                     light: light.light, lightEnd: lightEnd, recent: store.recentShots(),
                                     catalogue: packs.catalogue, guides: packs.guides)
        }
        start(plan)
    }


    private var shootName: String {
        let kind = guide.subs.first { $0.id == sub && $0.id != "other" }?.name
        let what = guide.id == "custom" ? "shoot" : (kind ?? guide.name).lowercased()
        return ShootNames.time(Date()) + " " + what
    }

    private func start(_ plan: ShootPlan) {
        do {
            let coordinate = location.location?.coordinate
            let trip = try store.startShoot(name: shootName, plan: plan, near: places.names(near: location.location),
                                            latitude: coordinate?.latitude, longitude: coordinate?.longitude)
            router.replace(with: trip.id, then: plan.items.isEmpty ? .adding(trip.id) : nil)
        } catch {
            problem = error.localizedDescription
        }
    }
}
