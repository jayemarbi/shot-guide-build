import SwiftUI
import UniformTypeIdentifiers




private struct BriefFile: Identifiable {
    let id = UUID()
    let brief: FilmingBrief.Import
}

struct PlannedView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var places: WhereFinder
    @EnvironmentObject var router: ShootRouter

    @State private var picking = false
    @State private var preview: BriefFile? = nil
    @State private var started: UUID? = nil
    @State private var problem: String? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Button {
                    picking = true
                } label: {
                    CardRow(symbol: "square.and.arrow.down", title: "Import a brief", line: "From Files or AirDrop")
                }
                Button(action: makeList) {
                    CardRow(symbol: "list.bullet", title: "Make my own list", line: "Pick shots from the library")
                }
                NavigationLink {
                    PackView()
                } label: {
                    CardRow(symbol: "shippingbox", title: "Shot Guide Pack",
                            line: packs.packVersion ?? "Not on this phone yet")
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle("Planned shoot")
        .navigationBarTitleDisplayMode(.large)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            read(result)
        }
        .sheet(item: $preview, onDismiss: openStarted) { file in
            NavigationStack {
                BriefPreview(brief: file.brief) { id in
                    started = id
                    preview = nil
                }
            }
        }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func read(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let guides: ShootGuides? = packs.guides.contexts.isEmpty ? nil : packs.guides
            let brief = try FilmingBrief.read(data: data, catalogue: packs.catalogue, guides: guides)
            preview = BriefFile(brief: brief)
        } catch {
            problem = error.localizedDescription
        }
    }

    private func openStarted() {
        guard let id = started else { return }
        started = nil
        router.replace(with: id)
    }

    private func makeList() {
        do {
            let coordinate = location.location?.coordinate
            let trip = try store.startShoot(name: ShootNames.time(Date()) + " list", plan: ShootPlan(source: "list"),
                                            near: places.names(near: location.location),
                                            latitude: coordinate?.latitude, longitude: coordinate?.longitude)
            router.replace(with: trip.id, then: .adding(trip.id))
        } catch {
            problem = error.localizedDescription
        }
    }
}


struct BriefPreview: View {
    let brief: FilmingBrief.Import
    let onStarted: (UUID) -> Void

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var places: WhereFinder
    @Environment(\.dismiss) private var dismiss


    @State private var left: Set<String> = []
    @State private var asking = false
    @State private var problem: String? = nil

    private var plan: ShootPlan { brief.plan }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let objective = plan.objective, !objective.isEmpty {
                    Text(objective)
                        .foregroundStyle(.secondary)
                }
                summary
                gear
                checked
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            MainButton(title: "Start filming", action: startTapped)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.black)
        }
        .navigationTitle(brief.name.isEmpty ? "Brief" : brief.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .alert("You already have this shoot", isPresented: $asking) {
            Button("Update the shoot", action: update)
            Button("Keep both", action: start)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Couldn't start the shoot", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    @ViewBuilder
    private var summary: some View {
        let musts = plan.items.filter { $0.level == "essential" }.count
        line("checkmark", musts == 1 ? "1 must-have" : "\(musts) must-haves",
             "\(plan.items.count - musts) more if there is time")
        if !plan.places.isEmpty {
            line("mappin.and.ellipse", plan.places.count == 1 ? "1 place" : "\(plan.places.count) places",
                 plan.places.map { $0.name }.joined(separator: ", "))
        }
        if !plan.scripts.isEmpty {
            line("bubble.left", scriptWords, "Shown when you reach that shot")
        }
        let wide = plan.items.filter { $0.orientation == "landscape" }.count
        if wide > 0 {
            line("rectangle", wide == 1 ? "1 shot is landscape" : "\(wide) shots are landscape", "The rest are upright")
        }
    }

    private var scriptWords: String {
        let home = plan.scripts.filter { $0.kind == "voiceover" }.count
        let said = plan.scripts.count - home
        var words: [String] = []
        if said > 0 { words.append(said == 1 ? "1 line to say" : "\(said) lines to say") }
        if home > 0 { words.append(home == 1 ? "1 voiceover for home" : "\(home) voiceovers for home") }
        return words.joined(separator: ", ")
    }

    private func line(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .foregroundStyle(Color.orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var gear: some View {
        if !plan.gear.isEmpty {
            Text("Untick what you leave behind")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            FlowLayout(spacing: 10) {
                ForEach(plan.gear, id: \.self) { name in
                    ChoiceChip(title: name.capitalized, on: !left.contains(name)) {
                        toggle(name)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var checked: some View {
        VStack(alignment: .leading, spacing: 8) {
            if brief.warnings.isEmpty {
                Label("Brief checked. Every shot in it is on this phone.", systemImage: "checkmark.shield")
            } else {
                ForEach(Array(brief.warnings.enumerated()), id: \.offset) { warning in
                    Label(warning.element, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(ShootStyle.soft)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
    }

    private func toggle(_ name: String) {
        if left.contains(name) {
            left.remove(name)
        } else {
            left.insert(name)
        }
    }


    private var chosen: ShootPlan {
        var out = plan
        out.gear = plan.gear.filter { !left.contains($0) }
        for index in out.items.indices {
            if left.contains("tripod") && out.items[index].setup == "tripod" {
                out.items[index].propPhone = true
            }
            if left.contains("gimbal") && out.items[index].setup == "gimbal" {
                out.items[index].setup = "handheld"
            }
        }
        return out
    }

    private var existing: Trip? {
        guard let id = plan.briefID, !id.isEmpty else { return nil }
        return store.trips.first { $0.shoot?.briefID == id }
    }

    private func startTapped() {
        if existing != nil {
            asking = true
        } else {
            start()
        }
    }

    private func start() {
        do {
            let coordinate = location.location?.coordinate
            let trip = try store.startShoot(name: brief.name.isEmpty ? "Planned shoot" : brief.name, plan: chosen,
                                            near: places.names(near: location.location),
                                            latitude: coordinate?.latitude, longitude: coordinate?.longitude)
            onStarted(trip.id)
        } catch {
            problem = error.localizedDescription
        }
    }


    private func update() {
        guard let trip = existing else { return }
        var next = chosen
        let ids = Set(next.items.map { $0.id })
        next.skipped = (trip.shoot?.skipped ?? []).filter { ids.contains($0) }
        next.currentPlace = trip.shoot?.currentPlace
        store.update(trip.id) { saved in
            saved.shoot = next
            saved.completedAt = nil
        }
        onStarted(trip.id)
    }
}


struct PackView: View {
    @EnvironmentObject var packs: PackStore
    @Environment(\.dismiss) private var dismiss

    @State private var picking = false
    @State private var checking = false
    @State private var folder: URL? = nil
    @State private var result: PackCheck? = nil
    @State private var progress: Double? = nil
    @State private var installed = false
    @State private var problem: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(current)
                    .foregroundStyle(.secondary)
                state
                if let problem {
                    Text(problem)
                        .foregroundStyle(ShootStyle.soft)
                    Text("The current catalogue is still in use.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            buttons
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.black)
        }
        .navigationTitle(result == nil || installed ? "Shot Guide Pack" : "New shots ready")
        .navigationBarTitleDisplayMode(.large)
        .navigationBarBackButtonHidden(progress != nil)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { picked in
            check(picked)
        }
    }

    private var current: String {
        if let version = packs.packVersion { return "On this phone: " + version }
        return "Not on this phone yet"
    }

    @ViewBuilder
    private var state: some View {
        if checking {
            ProgressView("Checking the pack")
        } else if let progress {
            ProgressView(value: min(max(progress, 0), 1)) {
                Text("Copying")
            }
        } else if installed {
            Label("The new shots are ready to use.", systemImage: "checkmark.circle.fill")
        } else if let result {
            found(result)
        }
    }

    private func found(_ result: PackCheck) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let version = result.version {
                Text("Catalogue \(version) is ready to copy.")
            }
            line("checkmark", "All files checked", "Clips are checked again as they're copied")
            line("square.grid.2x2", "\(result.newShots) new shots, \(result.changed) changed",
                 "Your shoots and history stay the same")
            line("checkmark.shield", "Easy to undo", "The current catalogue is kept")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
    }

    private func line(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .foregroundStyle(Color.orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if checking || progress != nil {
            EmptyView()
        } else if result != nil && !installed {
            VStack(spacing: 10) {
                MainButton(title: "Use it", action: install)
                MainButton(title: "Not now", quiet: true) { dismiss() }
            }
        } else {
            VStack(spacing: 10) {
                MainButton(title: "Choose the pack folder") { picking = true }
                if packs.hasPrevious {
                    MainButton(title: "Go back to the one before", quiet: true, action: goBack)
                }
            }
        }
    }

    private func check(_ picked: Result<URL, Error>) {
        problem = nil
        result = nil
        installed = false
        guard case .success(let url) = picked else { return }
        folder = url
        checking = true
        Task { @MainActor in
            let found = await packs.check(folder: url)
            checking = false
            if found.problems.isEmpty {
                result = found
            } else {
                problem = found.problems.prefix(5).joined(separator: "\n")
            }
        }
    }

    private func install() {
        guard let folder else { return }
        problem = nil
        progress = 0
        Task { @MainActor in
            do {
                try await packs.install(from: folder) { value in
                    progress = value
                }
                installed = true
            } catch {
                problem = error.localizedDescription
                result = nil
            }
            progress = nil
        }
    }

    private func goBack() {
        packs.goBack()
        installed = false
        result = nil
    }
}
