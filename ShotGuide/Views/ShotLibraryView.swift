import SwiftUI




struct CardChoice: Identifiable {
    let id = UUID()
    var ref: String? = nil
    var item: ShootItem? = nil
    var tripID: UUID? = nil
    var use = CardUse.film
}


enum CardUse: Equatable {
    case film
    case add

    case swap(String)
}


struct ShootCardFlow: ViewModifier {
    @Binding var card: CardChoice?
    @Binding var filming: FilmRequest?
    var onSwapped: () -> Void = {}

    @EnvironmentObject var store: TripStore
    @State private var pending: FilmRequest? = nil
    @State private var swapped = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $card, onDismiss: afterCard) { choice in
                LibraryShotCard(choice: choice,
                                onFilm: { pending = $0 },
                                onSwapped: { swapped = true })
            }
            .fullScreenCover(item: $filming) { request in
                FilmRequestScreen(request: request)
            }
    }

    private func afterCard() {
        if swapped {
            swapped = false
            onSwapped()
        }
        guard let request = pending else { return }
        pending = nil
        store.moveToPlace(of: request.item, tripID: request.tripID)
        filming = request
    }
}


struct ShotLibraryView: View {
    var adding: UUID? = nil
    var swapItem: String? = nil
    var done: (() -> Void)? = nil

    @EnvironmentObject var packs: PackStore
    @State private var text = ""
    @State private var filter = LibraryFilter()
    @State private var card: CardChoice? = nil
    @State private var filming: FilmRequest? = nil

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var body: some View {
        let results = packs.catalogue.search(text, filter: filter)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                searchField
                chips
                if packs.catalogue.shots.isEmpty {
                    Text("The shot library isn't on this phone yet. Add the Shot Guide Pack in Planned shoot.")
                        .foregroundStyle(.secondary)
                } else if results.isEmpty {
                    Text("Nothing matches")
                        .foregroundStyle(.secondary)
                }
                grid(results)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle(adding == nil ? "Shot library" : "Add a shot")
        .navigationBarTitleDisplayMode(.large)
        .modifier(ShootCardFlow(card: $card, filming: $filming, onSwapped: { done?() }))
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search shots", text: $text)
                .autocorrectionDisabled()
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChoiceChip(title: "All", on: filter == LibraryFilter()) { filter = LibraryFilter() }
                ChoiceChip(title: "Just me", on: filter.aloneOnly) { filter.aloneOnly.toggle() }
                ChoiceChip(title: "No tripod", on: filter.noTripod) { filter.noTripod.toggle() }
                ChoiceChip(title: "Low light", on: filter.lowLight) { filter.lowLight.toggle() }
                ForEach(packs.guides.contexts.filter { $0.id != "custom" }) { guide in
                    ChoiceChip(title: guide.name, on: filter.context == guide.catalogueContext) {
                        filter.context = filter.context == guide.catalogueContext ? nil : guide.catalogueContext
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func grid(_ results: [ResolvedShot]) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(results) { found in
                Button {
                    show(found)
                } label: {
                    PictureCard(ratio: 0.85, title: found.name) {
                        ShotPicture(shot: found.shot)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func show(_ found: ResolvedShot) {
        var use = CardUse.film
        if let swapItem {
            use = .swap(swapItem)
        } else if adding != nil {
            use = .add
        }
        card = CardChoice(ref: found.ref, tripID: adding, use: use)
    }
}


struct LibraryShotCard: View {
    let choice: CardChoice
    let onFilm: (FilmRequest) -> Void
    let onSwapped: () -> Void

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var places: WhereFinder
    @Environment(\.dismiss) private var dismiss
    @State private var showMore = false
    @State private var closing = false
    @State private var problem: String? = nil

    private var found: ResolvedShot? {
        (choice.item?.ref ?? choice.ref).flatMap { packs.catalogue.resolve($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let found {
                    media(found)
                }
                words
                    .padding(20)
            }
        }
        .safeAreaInset(edge: .bottom) {
            mainButton
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(Color.black)
        }
        .overlay(alignment: .topLeading) {
            closeButton
        }
        .background(Color.black)
        .sheet(isPresented: $showMore) {
            if let found {
                LibraryShotDetail(found: found)
            }
        }
        .alert("Couldn't open the camera", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.headline)
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.6), in: Circle())
        }
        .buttonStyle(.plain)
        .padding(14)
        .accessibilityLabel("Close")
    }

    @ViewBuilder
    private func media(_ found: ResolvedShot) -> some View {
        let urls = packs.clipURLs(for: found.shot)
        if urls.isEmpty {
            Color.clear
                .aspectRatio(0.9, contentMode: .fit)
                .overlay { ShotPicture(shot: found.shot) }
                .clipped()
        } else {
            ReferenceClips(urls: urls, held: showMore, stopped: closing)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(choice.item?.shownName(in: packs.catalogue) ?? found?.name ?? "Your shot")
                .font(.title.bold())
            Text(found?.oneLine ?? choice.item?.covers ?? "")
                .foregroundStyle(.secondary)
            briefWords
            if let found {
                steps(found)
                extras(found)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var briefWords: some View {
        if let instructions = choice.item?.instructions, !instructions.isEmpty {
            Text(instructions)
        }
        if let note = choice.item?.note, !note.isEmpty {
            Text(note)
                .foregroundStyle(ShootStyle.soft)
        }
    }

    private func steps(_ found: ResolvedShot) -> some View {
        ForEach(Array(found.steps.prefix(3).enumerated()), id: \.offset) { step in
            HStack(alignment: .top, spacing: 14) {
                Text("\(step.offset + 1)")
                    .font(.headline)
                    .frame(minWidth: 34, minHeight: 34)
                    .background(ShootStyle.raised, in: Circle())
                Text(step.element)
                    .padding(.top, 6)
            }
        }
    }

    @ViewBuilder
    private func extras(_ found: ResolvedShot) -> some View {
        if !found.safety.isEmpty {
            Label(found.safety, systemImage: "exclamationmark.triangle")
                .foregroundStyle(ShootStyle.soft)
        }
        FlowLayout(spacing: 14) {
            Label(setupWords(found), systemImage: ShootWords.setupSymbol(choice.item?.setup ?? found.shot.setup))
            if let length = ShootWords.length(choice.item ?? ShootItem(), found) {
                Label(length, systemImage: "clock")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .labelStyle(TightLabel())
        if let needs = found.needsExtra, !needs.isEmpty {
            Text("Needs extra: " + needs)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        Button {
            showMore = true
        } label: {
            Label("More", systemImage: "chevron.right")
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func setupWords(_ found: ResolvedShot) -> String {
        if let item = choice.item { return ShootWords.setup(item) }
        return ShootWords.setup(found.shot.setup)
    }


    private var isIn: Bool {
        guard let id = choice.tripID, let ref = choice.ref, let plan = store.trip(id: id)?.shoot else { return false }
        return plan.items.contains { $0.ref == ref || $0.id == ref }
    }

    @ViewBuilder
    private var mainButton: some View {
        switch choice.use {
        case .film:
            MainButton(title: "Film it", action: film)
        case .add:
            MainButton(title: isIn ? "Added" : "Add to the shoot", quiet: isIn, action: add)
        case .swap(let itemID):
            MainButton(title: isIn ? "Already in this shoot" : "Use this shot", quiet: isIn) {
                swap(itemID)
            }
        }
    }

    private func film() {
        let ref = choice.item?.ref ?? choice.ref
        do {
            let tripID: UUID
            if let given = choice.tripID {
                tripID = given
            } else if let open = store.activeShoot() {
                tripID = open.id
            } else {
                tripID = try store.quickCaptureShoot(open: nil, near: places.names(near: location.location)).id
            }
            closing = true
            onFilm(FilmRequest(tripID: tripID, item: choice.item, ref: ref))
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func add() {
        guard !isIn, let id = choice.tripID, let ref = choice.ref else { return }
        let filmed = store.trip(id: id)?.filmedItems ?? []
        let catalogue = packs.catalogue
        store.updateShoot(id) { $0.add(ref, catalogue: catalogue, filmed: filmed) }
    }

    private func swap(_ itemID: String) {
        guard !isIn, let id = choice.tripID, let ref = choice.ref else { return }
        let catalogue = packs.catalogue
        store.updateShoot(id) { $0.swap(itemID, to: ref, catalogue: catalogue) }
        onSwapped()
        dismiss()
    }
}


private struct ReferenceClips: View {
    let urls: [URL]

    let held: Bool

    let stopped: Bool

    @Environment(\.scenePhase) private var scenePhase
    @State private var index = 0
    @State private var paused = false
    @State private var half = false

    private var shown: Int {
        min(max(index, 0), urls.count - 1)
    }

    var body: some View {
        VStack(spacing: 8) {
            player
            controls
        }
    }

    private var player: some View {
        Color.black
            .aspectRatio(0.9, contentMode: .fit)
            .overlay {
                if !stopped {
                    ReferencePlayer(url: urls[shown], playing: !paused && !held && scenePhase == .active,
                                    halfSpeed: half)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { paused.toggle() }
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
                if abs(drag.translation.width) > abs(drag.translation.height) {
                    move(drag.translation.width < 0 ? 1 : -1)
                }
            })
    }

    private var controls: some View {
        HStack(spacing: 12) {
            icon(paused ? "play.fill" : "pause.fill", paused ? "Play" : "Pause") { paused.toggle() }
            ChoiceChip(title: "Half speed", on: half) { half.toggle() }
            Spacer(minLength: 0)
            if urls.count > 1 {
                icon("chevron.left", "Previous clip") { move(-1) }
                Text("\(shown + 1) of \(urls.count)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                icon("chevron.right", "Next clip") { move(1) }
            }
        }
        .padding(.horizontal, 16)
    }

    private func move(_ step: Int) {
        guard urls.count > 1 else { return }
        index = (shown + step + urls.count) % urls.count
        paused = false
    }

    private func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}


struct LibraryShotDetail: View {
    let found: ResolvedShot

    @Environment(\.dismiss) private var dismiss

    private struct Part: Identifiable {
        let id: String
        let text: String
    }

    private var parts: [Part] {
        let shot = found.shot
        let ways = shot.variations + shot.namedVariations.map { $0.name + ": " + $0.oneLine }
        let all = [
            Part(id: "Where to put the phone", text: join([shot.position, shot.height])),
            Part(id: "Filming alone", text: shot.solo),
            Part(id: "Common mistakes", text: join(shot.mistakes)),
            Part(id: "Other ways", text: join(ways)),
            Part(id: "Camera", text: camera),
            Part(id: "Safety", text: found.safety),
            Part(id: "Evidence", text: found.variation?.evidenceLabel ?? shot.evidenceLabel)
        ]
        return all.filter { !$0.text.isEmpty }
    }

    private func join(_ lines: [String]) -> String {
        lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private var camera: String {
        let film = found.shot.film
        let lens: String
        switch film.lens {
        case "ultraWide": lens = "0.5x"
        case "tele": lens = "Telephoto"
        case "front": lens = "Front camera"
        default: lens = "1x"
        }
        let way = found.shot.landscapeOption ? "upright or sideways" : "upright"
        return "\(lens), \(film.fps) fps, \(way). Set for you."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(parts) { part in
                        Text(part.id)
                            .font(.headline)
                        Text(part.text)
                            .foregroundStyle(.secondary)
                        Divider()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .navigationTitle(found.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
    }
}
