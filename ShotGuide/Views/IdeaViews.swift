import SwiftUI



struct IdeasView: View {
    @EnvironmentObject var store: TripStore
    @State private var adding = false
    @State private var newIdea: UUID? = nil
    @State private var toDelete: Trip? = nil

    var body: some View {
        let ideas = store.ideas.sorted { $0.createdAt > $1.createdAt }
        let toFilm = ideas.filter { !store.isFilmed($0) }
        let filmed = ideas.filter { store.isFilmed($0) }
        List {
            Section {
                if toFilm.isEmpty {
                    Text("Nothing planned yet. Tap + to add one, like the eye test skit from R46.")
                        .foregroundStyle(.secondary)
                }
                ForEach(toFilm) { idea in
                    ideaLink(idea)
                }
            } header: {
                Text("To film")
            }
            if !filmed.isEmpty {
                Section {
                    ForEach(filmed) { idea in
                        ideaLink(idea)
                    }
                } header: {
                    Text("Filmed")
                }
            }
            Section {
            } footer: {
                Text("An idea filmed at a spot keeps its clips with that spot. One filmed on its own goes in Ideas, under "
                    + "where you made it. Ideas never count towards a spot's list.")
            }
        }
        .navigationTitle("Ideas")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    adding = true
                } label: {
                    Label("New idea", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $adding) {
            NewOutingView(category: .idea) { idea in
                adding = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { newIdea = idea.id }
            }
        }
        .navigationDestination(item: $newIdea) { id in
            IdeaView(ideaID: id)
        }
        .alert(
            "Delete this idea?",
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
            presenting: toDelete
        ) { idea in
            Button("Delete it", role: .destructive) {
                store.deleteTrip(idea.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { idea in
            Text("\(idea.place) and anything filmed on its own for it will be removed from this phone. Takes filmed at a "
                + "spot stay with the spot.")
        }
    }

    private func ideaLink(_ idea: Trip) -> some View {
        NavigationLink(value: idea.id) {
            OutingRow(trip: idea)
        }
        .swipeActions {
            Button {
                toDelete = idea
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
        }
    }
}




struct IdeaView: View {
    let ideaID: UUID

    @EnvironmentObject var store: TripStore

    @State private var filmAt: UUID?
    @State private var text = ""
    @State private var loaded = false
    @State private var card: ShotRow? = nil
    @State private var editing: IdeaBeat? = nil

    init(ideaID: UUID, filmAt: UUID? = nil) {
        self.ideaID = ideaID
        _filmAt = State(initialValue: filmAt)
    }

    var body: some View {
        Group {
            if let idea = store.trip(id: ideaID) {
                list(idea)
            } else {
                Text("This idea couldn't be found.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(store.trip(id: ideaID)?.place ?? "Idea")

        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text("Idea" + (store.trip(id: ideaID)?.outingKind.map { " | " + $0.title } ?? ""))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if let minutes = store.minutesOfVideoLeft {
                        SpaceBar(minutes: minutes, fraction: store.spaceFraction)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                    }
                }
            }
        }

        .overlay(alignment: .bottomTrailing) {
            if let target = store.trip(id: filmAt ?? ideaID) {
                GrabButton {
                    card = GrabButton.row(for: target)
                }
            }
        }
        .shotFlow(tripID: filmAt ?? ideaID, day: 1, card: $card)
        .sheet(item: $editing) { beat in
            BeatSheet(ideaID: ideaID, beat: beat)
        }
        .onDisappear {
            if loaded {
                store.setIdeaText(text, ideaID: ideaID)
            }
        }
    }


    private var places: [Trip] {
        var recent = store.trips.filter { $0.isOuting && $0.category != .idea }
            .sorted { $0.lastActivity > $1.lastActivity }
        recent = Array(recent.prefix(12))
        if let filmAt, !recent.contains(where: { $0.id == filmAt }), let chosen = store.trip(id: filmAt) {
            recent.insert(chosen, at: 0)
        }
        return recent
    }


    private var earlier: [Trip] {
        store.ideas.filter { $0.id != ideaID }.sorted { $0.createdAt > $1.createdAt }
    }

    private func list(_ idea: Trip) -> some View {
        let beats = idea.beats ?? []
        let kind = idea.outingKind
        return List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: kind?.symbol ?? "lightbulb.fill")
                        .frame(width: 28)
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind?.title ?? "Idea")
                            .font(.headline)
                        Text(kind?.line ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(store.beatsFilmed(idea)) of \(beats.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                TextField("What's the idea?", text: $text, axis: .vertical)
                    .lineLimit(3...10)
                    .onSubmit { store.setIdeaText(text, ideaID: ideaID) }
                Picker("Part of an earlier idea", selection: Binding(
                    get: { idea.partOfIdea },
                    set: { store.setIdeaPartOf($0, ideaID: ideaID) })) {
                    Text("No").tag(UUID?.none)
                    ForEach(earlier) { other in
                        Text(other.place).tag(UUID?.some(other.id))
                    }
                }
            } header: {
                Text("The idea")
            }
            Section {
                ForEach(Array(beats.enumerated()), id: \.element.id) { index, beat in
                    beatRow(beat, number: index + 1, idea: idea)
                }
                Menu {
                    Section("Film it like") {
                        ForEach(OutingKinds.beatChoices.indices, id: \.self) { index in
                            let choice = OutingKinds.beatChoices[index]
                            Button(choice.title) {
                                addShot(choice, count: beats.count)
                            }
                        }
                    }
                } label: {
                    Label("Add another", systemImage: "plus.circle.fill")
                }
            } header: {
                Text("Shots · \(beats.count)")
            } footer: {
                Text("Tap a shot to film it. Swipe one to change how it's filmed or add a note, or to delete it.")
            }
            Section {
                Picker("Film it at", selection: $filmAt) {
                    Text("On its own").tag(UUID?.none)
                    ForEach(places) { place in
                        Text(place.place).tag(UUID?.some(place.id))
                    }
                }
            } header: {
                Text("Where you're filming it")
            } footer: {
                Text(filmAtFooter)
            }
        }
        .onAppear {
            if !loaded {
                loaded = true
                text = idea.ideaText ?? ""
            }
        }
    }

    private func addShot(_ choice: ShotRow, count: Int) {
        let beat = IdeaBeat(title: "Shot \(count + 1)", line: "", shot: choice.shot.rawValue, role: choice.role,
                            variant: choice.variant)
        store.saveBeat(beat, ideaID: ideaID)
    }

    private var filmAtFooter: String {
        guard let filmAt, let place = store.trip(id: filmAt) else {
            return "On its own, its clips go in the idea's own folder."
        }
        return "Its clips go with \(place.place), and never count towards its list."
    }

    private func beatRow(_ beat: IdeaBeat, number: Int, idea: Trip) -> some View {
        let takes = store.ideaTakes(ideaID: ideaID, beatID: beat.id).count
        var row = beat.row(idea: ideaID)

        if beat.line.isEmpty, let about = idea.ideaText, !about.isEmpty {
            row.customLine = about
        }
        let title = beat.title.isEmpty || beat.title == "Shot" ? "Shot \(number)" : beat.title
        let line = beat.line.isEmpty ? "Filmed like \(beat.filmedLike)" : "\(beat.line) · filmed like \(beat.filmedLike)"
        return Button {
            card = row
        } label: {
            ShotRowLabel(title: title, line: line,
                         status: takes > 0 ? RowStatus.filmed(takes) : RowStatus.progress(done: 0, target: 1),
                         mount: row.mount.title)
        }
        .swipeActions(edge: .trailing) {
            if takes == 0 {
                Button(role: .destructive) {
                    store.deleteBeat(beat.id, ideaID: ideaID)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            Button {
                editing = beat
            } label: {
                Label("Change", systemImage: "pencil")
            }
            .tint(.orange)
        }
    }
}


struct BeatSheet: View {
    let ideaID: UUID
    let beat: IdeaBeat?

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var line = ""
    @State private var choice = 0
    @State private var loaded = false

    private var choices: [ShotRow] { OutingKinds.beatChoices }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("A note, if it needs one", text: $line, axis: .vertical)
                        .lineLimit(1...4)
                } header: {
                    Text("The shot")
                }
                Section {
                    Picker("Filmed like", selection: $choice) {
                        ForEach(choices.indices, id: \.self) { index in
                            Text(choices[index].title).tag(index)
                        }
                    }
                    .pickerStyle(.navigationLink)
                } footer: {
                    Text("The camera opens set up for that shot, with your note (or the idea) at the top.")
                }
            }
            .navigationTitle(beat == nil ? "New shot" : "Change the shot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let beat else { return }
        line = beat.line
        choice = choices.firstIndex { $0.shot == beat.shotType && $0.role == beat.role && $0.variant == beat.variant } ?? 0
    }

    private func save() {
        let picked = choices.indices.contains(choice) ? choices[choice] : choices[0]
        var saved = beat ?? IdeaBeat(title: "Shot", line: "", shot: picked.shot.rawValue)
        saved.line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.shot = picked.shot.rawValue
        saved.role = picked.role
        saved.variant = picked.variant
        store.saveBeat(saved, ideaID: ideaID)
        dismiss()
    }
}


struct IdeaPickerSheet: View {
    var onPick: (UUID) -> Void

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let ideas = store.ideas.filter { !store.isFilmed($0) }
                Section {
                    if ideas.isEmpty {
                        Text("No ideas to film yet. Add one from Ideas on the home page.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(ideas) { idea in
                        Button {
                            onPick(idea.id)
                        } label: {
                            OutingRow(trip: idea)
                        }
                        .foregroundStyle(Color.primary)
                    }
                } footer: {
                    Text("Its clips go with this one, tagged with the idea, and never count towards its list.")
                }
            }
            .navigationTitle("Film an idea here")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
