import SwiftUI




private struct PlanGroup: Identifiable {
    let id: String
    let title: String
    let items: [ShootItem]
}

struct ShootView: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var packs: PackStore
    @EnvironmentObject var router: ShootRouter

    @State private var card: CardChoice? = nil
    @State private var filming: FilmRequest? = nil
    @State private var swapping: ShootItem? = nil
    @State private var ideasOpen = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var deleting = false

    var body: some View {
        content
            .modifier(ShootCardFlow(card: $card, filming: $filming))
            .sheet(item: $swapping) { item in
                SwapSheet(tripID: tripID, item: item)
            }
    }

    @ViewBuilder
    private var content: some View {
        if let trip = store.trip(id: tripID), let plan = trip.shoot {
            page(trip, plan)
        } else {
            Color.black
        }
    }

    private func page(_ trip: Trip, _ plan: ShootPlan) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                top(trip, plan)
                rest(trip, plan)
                ideas(plan)
                Button {
                    router.open(.adding(tripID))
                } label: {
                    CardRow(symbol: "plus", title: "Add a shot")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .overlay(alignment: .bottomTrailing) {
            RecordCorner {
                filming = FilmRequest(tripID: tripID, quick: true)
            }
            .padding(20)
        }
        .navigationTitle(trip.place)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                menu(trip)
            }
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save", action: rename)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete this?", isPresented: $deleting) {
            Button("Delete it and \(trip.clips.count) clips", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(trip.place) and its clips will be removed from this phone. Copy them to your SSD first.")
        }
    }

    private func menu(_ trip: Trip) -> some View {
        Menu {
            Button("Clips and copying") { router.open(.clips(tripID, copyNow: false)) }
            Button("Rename") {
                newName = trip.place
                renaming = true
            }
            Button("Finish for now", action: finish)
            Button("Delete shoot", role: .destructive) { deleting = true }
        } label: {
            Image(systemName: "ellipsis")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("More")
    }



    @ViewBuilder
    private func top(_ trip: Trip, _ plan: ShootPlan) -> some View {
        let next = trip.nextItem
        if let next {
            NextCard(item: next, plan: plan,
                     open: { open(next) },
                     film: { film(next) },
                     swap: { swapping = next },
                     skip: { store.updateShoot(tripID) { $0.skip(next.id) } })
        }
        if showStory(trip, plan) {
            storyCard(trip)
        } else if plan.items.isEmpty {
            Text("No shots yet. Add the ones you want.")
                .foregroundStyle(.secondary)
        }
    }


    private func showStory(_ trip: Trip, _ plan: ShootPlan) -> Bool {
        if plan.items.isEmpty { return false }
        if trip.nextItem == nil { return true }
        let hasEssentials = plan.items.contains { $0.level == "essential" }
        return hasEssentials && plan.isCovered(filmed: trip.filmedItems)
    }

    private func storyCard(_ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(trip.essentialsFilmed ? "You have the story" : "That's a wrap")
                .font(.title2.bold())
            MainButton(title: "Finish", quiet: true) {
                router.open(.done(tripID))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
    }



    private func rest(_ trip: Trip, _ plan: ShootPlan) -> some View {
        let filmed = trip.filmedItems
        return ForEach(groups(plan, without: trip.nextItem?.id)) { group in
            VStack(alignment: .leading, spacing: 8) {
                Text(group.title)
                    .font(.title3.bold())
                    .padding(.top, 8)
                ForEach(group.items) { item in
                    PlanRow(item: item, filmed: filmed.contains(item.id), skipped: plan.skipped.contains(item.id),
                            open: { open(item) },
                            restore: { store.updateShoot(tripID) { $0.unskip(item.id) } })
                }
            }
        }
    }

    private func groups(_ plan: ShootPlan, without nextID: String?) -> [PlanGroup] {
        let items = plan.items.filter { $0.id != nextID }
        var out: [PlanGroup] = []
        if plan.source == "planned" {
            for place in plan.places {
                let here = items.filter { $0.location == place.id }
                out.append(PlanGroup(id: "place " + place.id, title: place.name, items: here))
            }
            let known = Set(plan.places.map { $0.id })
            let others = items.filter { !known.contains($0.location ?? "") }
            out.append(PlanGroup(id: "anywhere", title: plan.places.isEmpty ? "Shots" : "Anywhere", items: others))
        } else {
            for stage in ShootPlan.stages {
                let here = items.filter { item in
                    let own = ShootPlan.stages.contains(item.when) ? item.when : "main"
                    return own == stage
                }
                out.append(PlanGroup(id: stage, title: title(of: stage, plan: plan), items: here))
            }
        }
        return out.filter { !$0.items.isEmpty }
    }

    private func title(of stage: String, plan: ShootPlan) -> String {
        switch stage {
        case "start": return "Getting ready"
        case "way": return "On the way"
        case "peak": return "The best bit"
        case "end": return "At the end"
        default:
            let guide = packs.guides.contexts.first { $0.id == plan.context }
            return guide?.subs.first { $0.id == plan.sub }?.name ?? "The main part"
        }
    }



    @ViewBuilder
    private func ideas(_ plan: ShootPlan) -> some View {
        if !plan.ideas.isEmpty {
            Button {
                ideasOpen.toggle()
            } label: {
                HStack {
                    Text("More ideas · \(plan.ideas.count)")
                        .font(.headline)
                    Spacer()
                    Image(systemName: ideasOpen ? "chevron.up" : "chevron.down")
                        .foregroundStyle(.secondary)
                }
                .padding(18)
                .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if ideasOpen {
                ForEach(plan.ideas) { idea in
                    IdeaRow(item: idea,
                            open: { card = CardChoice(ref: idea.ref, item: nil, tripID: tripID) },
                            add: { add(idea) })
                }
            }
        }
    }



    private func open(_ item: ShootItem) {
        card = CardChoice(ref: item.ref, item: item, tripID: tripID)
    }

    private func film(_ item: ShootItem) {
        store.moveToPlace(of: item, tripID: tripID)
        filming = FilmRequest(tripID: tripID, item: item, ref: item.ref)
    }

    private func add(_ idea: ShootItem) {
        guard let ref = idea.ref else { return }
        let filmed = store.trip(id: tripID)?.filmedItems ?? []
        let catalogue = packs.catalogue
        store.updateShoot(tripID) { $0.add(ref, catalogue: catalogue, level: idea.level, filmed: filmed) }
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        store.update(tripID) { $0.place = name }
    }

    private func finish() {
        router.home()
        store.setCompleted(true, tripID: tripID)
    }

    private func delete() {
        router.home()
        store.deleteTrip(tripID)
    }
}

extension TripStore {

    func moveToPlace(of item: ShootItem?, tripID: UUID) {
        guard let location = item?.location else { return }
        updateShoot(tripID) { $0.currentPlace = location }
    }
}

extension ShootItem {

    func shownName(in catalogue: ShotCatalogue) -> String {
        if let title, !title.isEmpty { return title }
        if let ref, let found = catalogue.resolve(ref) { return found.name }
        return covers.isEmpty ? id : covers
    }
}


private struct NextCard: View {
    let item: ShootItem
    let plan: ShootPlan
    let open: () -> Void
    let film: () -> Void
    let swap: () -> Void
    let skip: () -> Void

    @EnvironmentObject var packs: PackStore

    private var found: ResolvedShot? {
        item.ref.flatMap { packs.catalogue.resolve($0) }
    }

    private var eyebrow: String {
        if let place = plan.places.first(where: { $0.id == item.location }) {
            return "Next, at " + place.name
        }
        return "Next"
    }

    private var said: String? {
        guard let id = item.script, let script = plan.scripts.first(where: { $0.id == id }),
              script.kind != "voiceover" else { return nil }
        return script.text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) {
                PictureCard(ratio: 1.3, corner: 0, eyebrow: eyebrow, title: item.shownName(in: packs.catalogue)) {
                    ShotPicture(shot: found?.shot)
                }
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 12) {
                words
                details
                buttons
            }
            .padding(18)
        }
        .background(ShootStyle.card)
        .clipShape(RoundedRectangle(cornerRadius: ShootStyle.corner))
    }

    @ViewBuilder
    private var words: some View {
        Text(found?.oneLine ?? item.covers)
        if let said {
            Text("\u{201C}\(said)\u{201D}")
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ShootStyle.raised, in: RoundedRectangle(cornerRadius: 12))
        }
        if let instructions = item.instructions, !instructions.isEmpty {
            Text(instructions)
                .font(.subheadline)
        }
        if let note = item.note, !note.isEmpty {
            Text(note)
                .font(.subheadline)
                .foregroundStyle(ShootStyle.soft)
        }
    }

    private var details: some View {
        FlowLayout(spacing: 14) {
            Label(ShootWords.setup(item), systemImage: ShootWords.setupSymbol(item.setup))
            if let length = ShootWords.length(item, found) {
                Label(length, systemImage: "clock")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .labelStyle(TightLabel())
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            MainButton(title: "Film it", action: film)
            round("arrow.left.arrow.right", "Swap this shot", swap)
            round("forward.end", "Skip this shot", skip)
        }
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 56, height: 56)
                .background(ShootStyle.raised, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}


private struct PlanRow: View {
    let item: ShootItem
    let filmed: Bool
    let skipped: Bool
    let open: () -> Void
    let restore: () -> Void

    @EnvironmentObject var packs: PackStore

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 14) {
                    ShotPicture(shot: item.ref.flatMap { packs.catalogue.resolve($0)?.shot })
                        .frame(width: 56, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    words
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            status
        }
    }

    private var words: some View {
        let level = Text(ShootWords.level(item.level))
            .foregroundColor(item.level == "essential" ? .orange : .secondary)
        let covers = Text(item.covers.isEmpty ? "" : " · " + item.covers)
            .foregroundColor(.secondary)
        return VStack(alignment: .leading, spacing: 3) {
            Text(item.shownName(in: packs.catalogue))
                .font(.headline)
                .multilineTextAlignment(.leading)
            (level + covers)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
        }
    }

    @ViewBuilder
    private var status: some View {
        if filmed {
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(Color.orange)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Filmed")
        } else if skipped {
            Button(action: restore) {
                Text("Skipped")
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Brings it back")
        } else {
            Image(systemName: "circle")
                .font(.title)
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("Not filmed yet")
        }
    }
}


private struct IdeaRow: View {
    let item: ShootItem
    let open: () -> Void
    let add: () -> Void

    @EnvironmentObject var packs: PackStore

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 14) {
                    ShotPicture(shot: item.ref.flatMap { packs.catalogue.resolve($0)?.shot })
                        .frame(width: 56, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Text(item.shownName(in: packs.catalogue))
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ChoiceChip(title: "Add", on: false, action: add)
        }
    }
}


private struct SwapSheet: View {
    let tripID: UUID
    let item: ShootItem

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var packs: PackStore
    @Environment(\.dismiss) private var dismiss

    private var choices: [ResolvedShot] {
        item.alts.compactMap { packs.catalogue.resolve($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(choices) { choice in
                        Button {
                            use(choice.ref)
                        } label: {
                            row(choice)
                        }
                        .buttonStyle(.plain)
                    }
                    NavigationLink {
                        ShotLibraryView(adding: tripID, swapItem: item.id, done: { dismiss() })
                    } label: {
                        CardRow(symbol: "square.grid.2x2", title: "Choose from the library")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .navigationTitle("Swap this shot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func row(_ choice: ResolvedShot) -> some View {
        HStack(spacing: 14) {
            ShotPicture(shot: choice.shot)
                .frame(width: 56, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(choice.name)
                    .font(.headline)
                Text(choice.oneLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private func use(_ ref: String) {
        let catalogue = packs.catalogue
        let id = item.id
        store.updateShoot(tripID) { $0.swap(id, to: ref, catalogue: catalogue) }
        dismiss()
    }
}


struct ShootDoneView: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var router: ShootRouter

    private var columns: [GridItem] {
        [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
    }

    var body: some View {
        ScrollView {
            if let trip = store.trip(id: tripID) {
                summary(trip)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
        }
        .safeAreaInset(edge: .bottom) {
            buttons
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func summary(_ trip: Trip) -> some View {
        let clips = Array(trip.clips.filter { $0.isOnPhone && !$0.isAudio }.suffix(6))
        return VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "checkmark")
                .font(.largeTitle.bold())
                .foregroundStyle(Color.black)
                .frame(width: 84, height: 84)
                .background(Color.orange, in: Circle())
                .accessibilityHidden(true)
            Text(trip.essentialsFilmed ? "You have the story" : "That's a wrap")
                .font(.largeTitle.bold())
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(clips) { clip in
                    Color.clear
                        .aspectRatio(0.75, contentMode: .fit)
                        .overlay {
                            ClipThumbnail(url: store.clipURL(clip, in: trip), clip: clip)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            if !trip.filmedItems.isEmpty {
                Text(counts(trip))
                    .font(.headline)
            }
            Label("Clips stay on this phone until two matching copies are confirmed.", systemImage: "checkmark.shield")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func counts(_ trip: Trip) -> String {
        let clips = trip.clips.count == 1 ? "1 clip" : "\(trip.clips.count) clips"
        let essentials = trip.shoot?.items.filter { $0.level == "essential" } ?? []
        if essentials.isEmpty { return clips }
        let filmed = trip.filmedItems
        let done = essentials.filter { filmed.contains($0.id) }.count
        return clips + " · \(done) of \(essentials.count) essentials"
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            MainButton(title: "Copy to SSD") {
                router.open(.clips(tripID, copyNow: true))
            }
            MainButton(title: "Finish for now", quiet: true) {
                router.home()
                store.setCompleted(true, tripID: tripID)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color.black)
    }
}
