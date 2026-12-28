import PhotosUI
import SwiftUI
import UIKit







enum SpotTile: String, Identifiable, CaseIterable {
    case travel
    case bRoll
    case sounds
    case creative
    case after
    case info

    var id: String { rawValue }

    var title: String {
        switch self {
        case .travel: return "Travel"
        case .bRoll: return "B-roll"
        case .sounds: return "Sounds"
        case .creative: return "Creative"
        case .after: return "After"
        case .info: return "Info & costs"
        }
    }

    var symbol: String {
        switch self {
        case .travel: return "car.fill"
        case .bRoll: return "film.stack"
        case .sounds: return "waveform"
        case .creative: return "sparkles"
        case .after: return "house.fill"
        case .info: return "receipt"
        }
    }
}


struct PlaceEdit: Identifiable {
    let id = UUID()

    let number: Int?
    let adding: Bool
}


struct Nudge {
    let lead: String
    let bold: String
    let tail: String
    let symbol: String
    let row: ShotRow
}




struct GroupLabel: View {
    let title: String
    let hint: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(hint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
        .listRowSeparator(.hidden, edges: .top)
    }
}


struct SlowMoTag: View {
    var body: some View {
        Text("slow-mo")
            .font(.caption2.weight(.medium))
            .foregroundStyle(Color.orange)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))
    }
}



struct LineRowButton: View {
    let trip: Trip
    let row: ShotRow
    var canSwipe = true
    let onTap: (ShotRow) -> Void

    @EnvironmentObject var store: TripStore

    var body: some View {
        let takes = trip.listTakes(of: row)
        let away = trip.listIsAway(row)
        Button {
            onTap(row)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(row.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Color.primary)
                            .multilineTextAlignment(.leading)
                        if row.fps == 60 {
                            SlowMoTag()
                        }
                    }
                    if let how = row.customLine {
                        Text(how)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 8)
                if let last = takes.max(by: { $0.recordedAt < $1.recordedAt }) {
                    ClipThumbnail(url: store.clipURL(last, in: trip), clip: last)
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.green)
                } else {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.55), lineWidth: 1.8)
                        .frame(width: 24, height: 24)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if canSwipe && away {
                Button {
                    store.setNotToday(row.key, away: false, day: 1, tripID: trip.id)
                } label: {
                    Label("Back on", systemImage: "arrow.uturn.backward")
                }
                .tint(.orange)
            } else if canSwipe && takes.isEmpty {
                Button {
                    store.setNotToday(row.key, away: true, day: 1, tripID: trip.id)
                } label: {
                    Label("Not today", systemImage: "eye.slash")
                }
                .tint(.red)
            }
        }
    }
}


struct NudgeRow: View {
    let nudge: Nudge
    let onTap: (ShotRow) -> Void

    var body: some View {
        Button {
            onTap(nudge.row)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: nudge.symbol)
                    .foregroundStyle(Color.orange)
                (Text(nudge.lead) + Text(nudge.bold).bold() + Text(nudge.tail))
                    .font(.subheadline)
                    .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.55))
                    .multilineTextAlignment(.leading)

                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(red: 0.165, green: 0.13, blue: 0.08), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden, edges: .top)
    }
}



struct CardRows: View {
    let trip: Trip
    let card: ListCard
    var showsLabel = true
    var nudge: Nudge? = nil
    @Binding var openMore: Set<String>
    let onTap: (ShotRow) -> Void

    @EnvironmentObject var store: TripStore

    var body: some View {
        let showing = card.rows.filter { !trip.listIsAway($0) }
        let away = card.rows.filter { trip.listIsAway($0) }
        let front = showing.filter { $0.tier != .extra || !trip.listTakes(of: $0).isEmpty }
        let hidden = showing.filter { $0.tier == .extra && trip.listTakes(of: $0).isEmpty }
        let expanded = openMore.contains(card.id)
        Group {
            if showsLabel {
                GroupLabel(title: card.title, hint: card.hint)
            }
            ForEach(front) { row in
                LineRowButton(trip: trip, row: row, onTap: onTap)
            }
            if expanded {
                ForEach(hidden) { row in
                    LineRowButton(trip: trip, row: row, onTap: onTap)
                }
            }
            if let nudge, expanded || hidden.isEmpty {
                NudgeRow(nudge: nudge, onTap: onTap)
            }
            if !hidden.isEmpty || !away.isEmpty {
                moreRow(hidden: hidden.count, away: away, expanded: expanded)
            }
        }
    }

    private func moreRow(hidden: Int, away: [ShotRow], expanded: Bool) -> some View {
        HStack(spacing: 8) {
            if hidden > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if expanded {
                            openMore.remove(card.id)
                        } else {
                            openMore.insert(card.id)
                        }
                    }
                } label: {
                    Text(expanded ? "Fewer" : "+ \(hidden) more")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            Spacer(minLength: 8)
            if !away.isEmpty && (expanded || hidden == 0) {
                Button {
                    for row in away {
                        store.setNotToday(row.key, away: false, day: 1, tripID: trip.id)
                    }
                } label: {
                    Text("\(away.count) put away today · Bring back")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            } else if let nudge, !expanded, hidden > 0 {
                Button {
                    onTap(nudge.row)
                } label: {
                    Label(nudge.bold, systemImage: nudge.symbol)
                        .font(.subheadline)
                        .foregroundStyle(Color.orange)
                        .lineLimit(1)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }
}


struct MasterHeader: View {
    let symbol: String
    let title: String
    let line: String
    let done: Bool
    var small = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 26)
                .foregroundStyle(Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(small ? .headline : .title3.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.green)
            }
        }
        .padding(.vertical, 4)
    }
}





struct MasterSection: View {
    let trip: Trip
    let place: Int?
    let walkIn: Bool
    @Binding var openCards: Set<String>
    @Binding var openMore: Set<String>
    let onTap: (ShotRow) -> Void

    @EnvironmentObject var store: TripStore

    private var key: String { (walkIn ? "walk" : "place") + MasterList.suffix(place) }

    var body: some View {
        let quick = trip.isQuickStop(place)
        let cards = walkIn ? trip.walkInCards(place) : trip.placeCards(place)
        let core = cards.flatMap { $0.rows }.filter { $0.tier == .core }
        let left = core.filter { !trip.listIsAway($0) && trip.listTakes(of: $0).isEmpty }
        let done = !core.isEmpty && left.isEmpty
        let minutes = trip.minutesLeft(core)
        let name = trip.spotName(place)
        let state = done ? "done" : "about \(max(minutes, 1)) min"
        Section {
            DisclosureGroup(isExpanded: Binding(get: { openCards.contains(key) },
                                                set: { isOpen in
                                                    if isOpen {
                                                        openCards.insert(key)
                                                    } else {
                                                        openCards.remove(key)
                                                    }
                                                })) {
                if walkIn {
                    ForEach(cards) { card in
                        CardRows(trip: trip, card: card, nudge: walkNudge(card), openMore: $openMore, onTap: onTap)
                    }
                } else if quick {
                    quickRows(cards)
                } else {
                    ForEach(cards) { card in
                        CardRows(trip: trip, card: card, nudge: card.id.hasPrefix("tripod") ? creativeNudge() : nil,
                                 openMore: $openMore, onTap: onTap)
                    }
                }
            } label: {
                if walkIn {
                    MasterHeader(symbol: "figure.hiking", title: "The walk in", line: "To \(name) · \(state)", done: done,
                                 small: true)
                } else {
                    MasterHeader(symbol: quick ? "binoculars.fill" : (trip.outingKind?.symbol ?? "mountain.2.fill"),
                                 title: name, line: (quick ? "Quick stop · " : "Main spot · ") + state, done: done)
                }
            }
            .tint(.orange)
        }
    }


    private func walkNudge(_ card: ListCard) -> Nudge? {
        guard let row = card.rows.first(where: { $0.shotLine == "W5" }), trip.listTakes(of: row).isEmpty,
              !trip.listIsAway(row) else { return nil }
        return Nudge(lead: "Steep one? ", bold: row.title, tail: " 3 s on the front camera, only if it's real.",
                     symbol: "bubble.left.fill", row: row)
    }


    private func creativeNudge() -> Nudge? {
        guard trip.creativeChoice != .off else { return nil }
        let ideas = MasterList.ideas(couple: trip.isCouple)
        guard !ideas.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: trip.createdAt) ?? 0
        let index = (day + (place ?? 0)) % ideas.count
        let idea = ideas[index]
        let row = idea.row(stop: place)
        guard trip.listTakes(of: row).isEmpty else { return nil }
        return Nudge(lead: "", bold: idea.title, tail: " " + idea.how + ".", symbol: "sparkles", row: row)
    }



    @ViewBuilder
    private func quickRows(_ cards: [ListCard]) -> some View {
        let rows = cards.flatMap { $0.rows }.filter { !trip.listIsAway($0) }
        let front = rows.filter { $0.tier == .core || !trip.listTakes(of: $0).isEmpty }
        let chipLines = Set(MasterList.quickChips.map(\.line))
        let titles = Dictionary(uniqueKeysWithValues: MasterList.quickChips.map { ($0.line, $0.title) })
        let chips = MasterList.quickChips.compactMap { choice in
            rows.first { $0.shotLine == choice.line && trip.listTakes(of: $0).isEmpty }
        }
        let rest = rows.filter { row in
            row.tier == .extra && trip.listTakes(of: row).isEmpty && !chipLines.contains(row.shotLine ?? "")
        }
        let allKey = key + "-all"
        GroupLabel(title: "First look, then the tripod", hint: "")
        ForEach(front) { row in
            LineRowButton(trip: trip, row: row, onTap: onTap)
        }
        if !chips.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("More, if it's worth it")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                FlowLayout(spacing: 7) {
                    ForEach(chips) { row in
                        Button {
                            onTap(row)
                        } label: {
                            Text(titles[row.shotLine ?? ""] ?? row.title)
                                .font(.subheadline)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.1), in: Capsule())
                                .foregroundStyle(Color.primary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        if openMore.contains(allKey) {
            ForEach(rest) { row in
                LineRowButton(trip: trip, row: row, onTap: onTap)
            }
        }
        HStack {
            if !rest.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if openMore.contains(allKey) {
                            openMore.remove(allKey)
                        } else {
                            openMore.insert(allKey)
                        }
                    }
                } label: {
                    Text(openMore.contains(allKey) ? "Fewer" : "+ \(rest.count) more")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
            Spacer(minLength: 8)
            Button {
                makeMain()
            } label: {
                Text("Make it a main spot")
                    .font(.subheadline)
                    .foregroundStyle(Color.orange)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private func makeMain() {
        let number = place
        store.update(trip.id) { trip in
            if let number {
                if var added = trip.spots, added.indices.contains(number - 1) {
                    added[number - 1].main = true
                    trip.spots = added
                }
            } else {
                trip.quickStop = nil
            }
        }
    }
}




struct SpotTopSection: View {
    let trip: Trip
    let onTile: (SpotTile) -> Void
    let onComplete: () -> Void

    @ObservedObject private var creative = CreativeLibrary.shared

    var body: some View {
        Section {
            HStack(alignment: .center, spacing: 10) {
                Text(trip.place)
                    .font(.largeTitle.weight(.heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                Button(action: onComplete) {
                    Text("Mark completed")
                        .font(.subheadline)
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 6, trailing: 4))
            .listRowSeparator(.hidden)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(SpotTile.allCases) { tile in
                    Button {
                        onTile(tile)
                    } label: {
                        tileLabel(tile)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowSeparator(.hidden)
        }
    }

    private func tileLabel(_ tile: SpotTile) -> some View {
        let first = trip.travelLegs.first
        let symbol = tile == .travel ? (first?.travelMode.symbol ?? tile.symbol) : tile.symbol
        return VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.orange)
                .frame(height: 28)
            Text(tile.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(line(for: tile))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 80)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .topTrailing) {
            if done(tile) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.green)
                    .padding(7)
            }
        }
    }

    private func line(for tile: SpotTile) -> String {
        switch tile {
        case .travel:
            return trip.travelLegs.first?.travelMode.byLine ?? "getting there"
        case .bRoll, .sounds:
            return "any time"
        case .creative:
            guard trip.creativeChoice != .off else { return "off" }
            let reels = creative.shots.filter { $0.suits(kind: trip.kind) }.count
            return reels > 0 ? "\(reels) from your reels" : "ideas"
        case .after:
            return "at home"
        case .info:
            let costs = trip.dayFacts(1)?.costs ?? []
            return costs.isEmpty ? "photos, costs" : Money.format(Trip.total(costs), currency: trip.currency)
        }
    }

    private func done(_ tile: SpotTile) -> Bool {
        guard tile == .travel else { return false }
        let rows = trip.travelLegs.flatMap { MasterList.travel($0) }.filter { $0.tier == .core }
        return !rows.isEmpty && rows.allSatisfy { !trip.listTakes(of: $0).isEmpty || trip.listIsAway($0) }
    }
}



struct GrabButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 16, height: 16)
                Text("Grab")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.6), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 18)
        .padding(.bottom, 22)
    }


    static func row(for trip: Trip) -> ShotRow {
        var row = ShotRow(shot: .bRoll, customLine: "Anything worth keeping: it's sorted at home")
        row.name = "Grab"
        row.shotLine = "GRAB"
        row.stop = trip.currentPlace
        row.section = "grab"
        row.extra = true
        return row
    }
}



struct PlaceSheet: View {
    let tripID: UUID
    let edit: PlaceEdit

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var quick = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Its name, like Lower falls", text: $name)
                        .textInputAutocapitalization(.words)
                    Picker("It's a", selection: $quick) {
                        Text("Main spot").tag(false)
                        Text("Quick stop").tag(true)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(quick
                         ? "A quick stop: the first look and the main tripod's two shots, with the rest a tap away."
                         : "A main spot: the full list, about 15 to 20 minutes. It gets its own walk in.")
                }
            }
            .navigationTitle(edit.adding ? "Add a spot" : "Change the spot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(edit.adding ? "Add" : "Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded, let trip = store.trip(id: tripID) else { return }
        loaded = true
        guard !edit.adding else { return }
        name = trip.spotName(edit.number)
        quick = trip.isQuickStop(edit.number)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if edit.adding {
            store.addSpot(name: trimmed, main: !quick, tripID: tripID)
        } else if let number = edit.number {
            store.updateSpot(number, name: trimmed, main: !quick, tripID: tripID)
        } else {
            store.update(tripID) { trip in
                trip.detail = trimmed.isEmpty ? trip.detail : trimmed
                trip.quickStop = quick ? true : nil
            }
        }
        dismiss()
    }
}




struct InfoPhoto: Identifiable {
    let line: String

    var id: String { line }
}


struct SpotTileSheet: View {
    let tripID: UUID
    let tile: SpotTile

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var creative = CreativeLibrary.shared
    @State private var card: ShotRow? = nil
    @State private var openMore: Set<String> = []
    @State private var showFacts = false
    @State private var showCosts = false
    @State private var showScore = false
    @State private var photo: InfoPhoto? = nil
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var importNote: String? = nil
    @State private var pickingIdea = false
    @State private var ideaToFilm: UUID? = nil

    private var day: Int { store.trip(id: tripID)?.lastDayNumber ?? 1 }

    var body: some View {
        NavigationStack {
            Group {
                if let trip = store.trip(id: tripID) {
                    List {
                        content(trip)
                    }
                } else {
                    Text("This spot couldn't be found.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(tile.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(item: $ideaToFilm) { id in
                IdeaView(ideaID: id, filmAt: tripID)
            }
        }
        .shotFlow(tripID: tripID, day: day, card: $card)
        .sheet(isPresented: $showFacts) {
            TripFactsView(tripID: tripID, day: 1)
        }
        .sheet(isPresented: $showCosts) {
            CostsSheet(tripID: tripID, day: 1)
        }
        .sheet(isPresented: $showScore) {
            ScoreView(tripID: tripID)
        }
        .sheet(isPresented: $pickingIdea) {
            IdeaPickerSheet { id in
                pickingIdea = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { ideaToFilm = id }
            }
        }
        .fullScreenCover(item: $photo) { item in
            ReferenceCamera(onImage: { image in
                savePhoto(image, line: item.line)
            }, onClose: {
                photo = nil
            })
            .ignoresSafeArea()
        }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            importPicked(items)
        }
        .alert("Added from Photos", isPresented: Binding(get: { importNote != nil },
                                                         set: { if !$0 { importNote = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importNote ?? "")
        }
    }

    @ViewBuilder
    private func content(_ trip: Trip) -> some View {
        switch tile {
        case .travel: travelContent(trip)
        case .bRoll: bRollContent(trip)
        case .sounds: soundsContent(trip)
        case .creative: creativeContent(trip)
        case .after: afterContent(trip)
        case .info: infoContent(trip)
        }
    }

    private func show(_ row: ShotRow) {
        card = row
    }


    private func anotherRow(_ trip: Trip, shot: ShotType, section: String, title: String, line: String) -> some View {
        let filmed = trip.clips.filter { $0.extra == true && $0.section == section && $0.shotLine == nil }.count
        return Button {
            var row = ShotRow(shot: shot, customLine: line)
            row.stop = trip.currentPlace
            row.section = section
            row.extra = true
            card = row
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Color.orange)
                Text(title)
                    .foregroundStyle(Color.primary)
                Spacer()
                if filmed > 0 {
                    Text("\(filmed) filmed")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }



    @ViewBuilder
    private func travelContent(_ trip: Trip) -> some View {
        let legs = trip.travelLegs
        ForEach(Array(legs.enumerated()), id: \.offset) { index, leg in
            Section {
                Picker("How", selection: Binding(get: { leg.travelMode }, set: { mode in
                    setLeg(index) { $0.mode = mode.rawValue }
                })) {
                    ForEach(TravelMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                if leg.travelMode == .car {
                    Picker("Driving", selection: Binding(get: { leg.passenger }, set: { passenger in
                        setLeg(index) { $0.passenger = passenger }
                    })) {
                        Text("Driving").tag(false)
                        Text("Passenger").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                CardRows(trip: trip, card: ListCard(id: "travel" + MasterList.suffix(leg.spot), title: "", hint: "",
                                                    rows: MasterList.travel(leg)),
                         showsLabel: false, openMore: $openMore, onTap: show)
                if index > 0 && !trip.clips.contains(where: { $0.section == "travel" && $0.stop == leg.spot }) {
                    Button(role: .destructive) {
                        store.update(tripID) { trip in
                            trip.legs?.removeAll { $0.spot == leg.spot }
                        }
                    } label: {
                        Text("Take off this leg")
                    }
                }
            } header: {
                Text(index == 0 ? "Getting here" : "To " + trip.spotName(leg.spot))
            } footer: {
                if leg.driving {
                    Text("Nothing to film while the car's moving.")
                }
            }
        }
        let newPlaces = trip.placeNumbers.compactMap { $0 }.filter { place in !legs.contains { $0.spot == place } }
        Section {
            if newPlaces.isEmpty {
                Text("A new leg is for a spot you add, when getting there adds something.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(newPlaces, id: \.self) { place in
                Button {
                    let mode = legs.last?.mode ?? TravelMode.car.rawValue
                    store.update(tripID) { trip in
                        trip.legs = trip.travelLegs + [TravelLeg(spot: place, mode: mode, passenger: false)]
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("New leg to \(trip.spotName(place))", systemImage: "plus.circle.fill")
                            .foregroundStyle(Color.orange)
                        Text("A new way of travelling, or a road worth filming")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Another leg")
        }
    }


    private func setLeg(_ index: Int, _ change: (inout TravelLeg) -> Void) {
        store.update(tripID) { trip in
            var legs = trip.travelLegs
            guard legs.indices.contains(index) else { return }
            change(&legs[index])
            trip.legs = legs
        }
    }



    @ViewBuilder
    private func bRollContent(_ trip: Trip) -> some View {
        Section {
            CardRows(trip: trip, card: ListCard(id: "around", title: "", hint: "", rows: MasterList.bRoll(stop: nil)),
                     showsLabel: false, openMore: $openMore, onTap: show)
        } header: {
            Text("Around you")
        } footer: {
            Text("Any time in the day.")
        }
        Section {
            CardRows(trip: trip, card: ListCard(id: "food", title: "", hint: "",
                                                rows: MasterList.food(stop: nil, core: false)),
                     showsLabel: false, openMore: $openMore, onTap: show)
        } header: {
            Text("Food stop")
        }
        Section {
            anotherRow(trip, shot: .bRoll, section: "bRoll", title: "Add another",
                       line: "Anything that fills out a reel")
        }
    }



    @ViewBuilder
    private func soundsContent(_ trip: Trip) -> some View {
        ForEach(trip.placeNumbers, id: \.self) { place in
            if let sound = trip.placeCards(place).first(where: { $0.id.hasPrefix("sound") }) {
                Section {
                    CardRows(trip: trip, card: sound, showsLabel: false, openMore: $openMore, onTap: show)
                } header: {
                    Text(trip.spotName(place))
                }
            }
        }
        Section {
            anotherRow(trip, shot: .sounds, section: "sounds", title: "Another sound",
                       line: "Close to the sound, the phone held still")
        } footer: {
            Text("Phone down, no talking. Live sound is on in every other shot too.")
        }
    }



    @ViewBuilder
    private func creativeContent(_ trip: Trip) -> some View {
        let reels = creative.shots.filter { $0.suits(kind: trip.kind) }
        Section {
            ForEach(MasterList.ideas(couple: trip.isCouple)) { idea in
                LineRowButton(trip: trip, row: idea.row(stop: trip.currentPlace), canSwipe: false, onTap: show)
            }
        } header: {
            Text("Ideas")
        } footer: {
            Text("Only where it's safe and allowed, and never anything you wouldn't do anyway. They never count.")
        }
        if !reels.isEmpty {
            Section {
                ForEach(reels) { shot in
                    Button {
                        card = reelRow(shot, trip: trip)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(shot.title)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Color.primary)
                                Text(shot.sourceLine)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if trip.clips.contains(where: { $0.creative == shot.id }) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.green)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("From your reels")
            }
        }
        Section {
            ForEach(OutingKinds.creative(for: .spot)) { row in
                trickRow(row, trip: trip)
            }
        } header: {
            Text("The camera's tricks")
        }
        Section {
            Button {
                pickingIdea = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Film one of your ideas here")
                            .foregroundStyle(Color.primary)
                        Text("A skit, a scene or a piece you planned")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Your ideas")
        }
    }



    private func reelRow(_ shot: CreativeShot, trip: Trip) -> ShotRow {
        let place = trip.currentPlace
        if var row = trip.listRows.first(where: { $0.stop == place && shot.fits($0) }) {
            row.creative = shot.id
            return row
        }
        let parts = shot.row.split(separator: ".").map(String.init)
        var row = ShotRow(shot: ShotType(rawValue: parts.first ?? "") ?? .wide, role: parts.count > 1 ? parts[1] : nil)
        row.creative = shot.id
        row.stop = place
        row.section = "creative"
        return row
    }

    @ViewBuilder
    private func trickRow(_ base: ShotRow, trip: Trip) -> some View {
        let filmed = trip.clips.contains { $0.shot == base.shot.rawValue && $0.section == "creative" }
        let label = HStack(spacing: 12) {
            Text(base.title)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.primary)
            Spacer(minLength: 8)
            if filmed {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.green)
            }
        }
        .contentShape(Rectangle())
        if base.shot == .matchCut {
            Menu {
                Section("Which move?") {
                    ForEach(MatchMove.allCases) { move in
                        Button(move.title) {
                            var row = ShotRow(shot: .matchCut, variant: move.rawValue)
                            row.stop = trip.currentPlace
                            row.section = "creative"
                            card = row
                        }
                    }
                }
            } label: {
                label
            }
        } else {
            Button {
                var row = base
                row.stop = trip.currentPlace
                row.section = "creative"
                card = row
            } label: {
                label
            }
            .buttonStyle(.plain)
        }
    }



    @ViewBuilder
    private func afterContent(_ trip: Trip) -> some View {
        Section {
            homeRow(ShotRow(shot: .talk, variant: 0), trip: trip,
                        line: trip.script(for: .talk) == nil ? "Add your script, then read it to camera"
                            : "Your script, read to camera, written from the facts")
            homeRow(ShotRow(shot: .voiceover), trip: trip,
                        line: trip.script(for: .voiceover) == nil ? "Add your script, then read it over the footage"
                            : "The same script, read over the footage")
            Button {
                showFacts = true
            } label: {
                plainRow("Spot facts", trip.dayFacts(1)?.summary.isEmpty == false ? (trip.dayFacts(1)?.summary ?? "")
                         : "Distance, time, parking, cost", done: trip.dayFacts(1) != nil)
            }
            if trip.isScored {
                Button {
                    showScore = true
                } label: {
                    plainRow("Score", trip.scoreFacts.rating.map { "Your score " + TripFacts.score($0) + "/10" }
                             ?? "For top-5 lists and posts", done: trip.scoreFacts.rating != nil)
                }
            }
            PhotosPicker(selection: $pickedItems, matching: .any(of: [.videos, .images]),
                         preferredItemEncoding: .current) {
                plainRow("Add from Photos", "Clips, photos and screenshots from elsewhere", done: false)
            }
        } header: {
            Text("At home")
        } footer: {
            Text("Nothing here has you talking on the spot: TALK and VOICEOVER read from a script written from the "
                + "facts. None of it counts.")
        }
    }

    private func homeRow(_ row: ShotRow, trip: Trip, line: String) -> some View {
        let filmed = trip.clips.contains { $0.shot == row.shot.rawValue }
        return Button {
            card = row
        } label: {
            plainRow(row.title, line, done: filmed)
        }
    }

    private func plainRow(_ title: String, _ line: String, done: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.primary)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.green)
            }
        }
        .contentShape(Rectangle())
    }

    private func importPicked(_ items: [PhotosPickerItem]) {
        pickedItems = []
        Task { @MainActor in
            let ids = await MediaImporter.importItems(items, tripID: tripID, day: day, store: store) { _ in }
            importNote = ids.isEmpty ? "None of them could be read. Try again, or add them one at a time."
                : (ids.count == 1 ? "1 added." : "\(ids.count) added.")
        }
    }



    @ViewBuilder
    private func infoContent(_ trip: Trip) -> some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(MasterList.referencePhotos) { choice in
                    Button {
                        photo = InfoPhoto(line: choice.line)
                    } label: {
                        photoTile(choice, trip: trip)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        } header: {
            Text("Photos for the facts")
        } footer: {
            Text("One tap, one photo. Kept for the facts, and sometimes used in guides.")
        }
        let costs = trip.dayFacts(1)?.costs ?? []
        Section {
            ForEach(costs) { cost in
                HStack {
                    Text(cost.name)
                    Spacer()
                    Text(cost.amount == 0 ? "Free" : Money.format(cost.amount, currency: trip.currency))
                        .foregroundStyle(.secondary)
                }
            }
            if !costs.isEmpty {
                HStack {
                    Text("So far")
                        .fontWeight(.semibold)
                    Spacer()
                    Text(trip.totalLine(costs))
                        .fontWeight(.semibold)
                }
            }
            Button {
                showCosts = true
            } label: {
                Label("Add a cost", systemImage: "plus.circle.fill")
                    .foregroundStyle(Color.orange)
            }
        } header: {
            Text("Costs")
        }
    }

    private func photoTile(_ choice: LineChoice, trip: Trip) -> some View {
        let taken = trip.referencePhoto(choice.line)
        return ZStack {
            if let taken {
                ClipThumbnail(url: store.clipURL(taken, in: trip), clip: taken)
                    .overlay(Color.black.opacity(0.35))
            } else {
                Color(.secondarySystemGroupedBackground)
            }
            VStack(spacing: 5) {
                if taken == nil {
                    Image(systemName: choice.symbol)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                Text(choice.title)
                    .font(.caption)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 96)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if taken != nil {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.green)
                    .padding(6)
            }
        }
    }

    private func savePhoto(_ image: UIImage, line: String) {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        let coordinate = location.location?.coordinate
        store.addReferencePhoto(data, line: line, tripID: tripID, latitude: coordinate?.latitude,
                                longitude: coordinate?.longitude)
    }
}


struct ReferenceCamera: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onClose: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var parent: ReferenceCamera

        init(_ parent: ReferenceCamera) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.onClose()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onClose()
        }
    }
}
