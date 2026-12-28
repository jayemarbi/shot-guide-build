import SwiftUI




struct PictureCard<Picture: View>: View {
    private let ratio: CGFloat
    private let corner: CGFloat
    private let eyebrow: String?
    private let title: String
    private let line: String?
    private let picture: Picture

    init(ratio: CGFloat, corner: CGFloat = ShootStyle.corner, eyebrow: String? = nil, title: String,
         line: String? = nil, @ViewBuilder picture: () -> Picture) {
        self.ratio = ratio
        self.corner = corner
        self.eyebrow = eyebrow
        self.title = title
        self.line = line
        self.picture = picture()
    }

    var body: some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                picture.allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                words
            }
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .contentShape(RoundedRectangle(cornerRadius: corner))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let eyebrow {
                Text(eyebrow)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ShootStyle.soft)
            }
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(Color.white)
            if let line {
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.85))
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
    }
}


struct TripPicture: View {
    let trip: Trip
    var preferNext = false

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var packs: PackStore

    var body: some View {
        let ref: String? = preferNext ? trip.nextItem?.ref : nil
        let next: CatalogueShot? = ref.flatMap { packs.catalogue.resolve($0)?.shot }
        if let next {
            ShotPicture(shot: next)
        } else if let clip = trip.clips.last(where: { $0.isOnPhone && !$0.isAudio }) {
            ClipThumbnail(url: store.clipURL(clip, in: trip), clip: clip)
        } else {
            Color(white: 0.15)
                .overlay {
                    Image(systemName: trip.outingSymbol)
                        .font(.title2)
                        .foregroundStyle(Color.orange)
                }
        }
    }
}

struct MyShootsView: View {
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var router: ShootRouter
    @State private var starting: OutingCategory? = nil
    @State private var toDelete: Trip? = nil

    private var open: [Trip] {
        store.trips.filter { $0.completedAt == nil }
            .sorted { $0.lastActivity > $1.lastActivity }
    }

    private var finished: [Trip] {
        store.trips.filter { $0.completedAt != nil }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if store.trips.isEmpty {
                    Text("Nothing filmed yet")
                        .foregroundStyle(.secondary)
                }
                section("Still going", open)
                section("Finished", finished)
                older
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .navigationTitle("My shoots")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $starting) { category in
            NewOutingView(category: category) { made in
                starting = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    router.show(made.id)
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

    @ViewBuilder
    private func section(_ title: String, _ trips: [Trip]) -> some View {
        if !trips.isEmpty {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
            ForEach(trips) { trip in
                NavigationLink(value: trip.id) {
                    row(trip)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    actions(trip)
                }
            }
        }
    }

    private func row(_ trip: Trip) -> some View {
        HStack(spacing: 14) {
            TripPicture(trip: trip)
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 3) {
                Text(trip.place)
                    .font(.headline)
                Text(trip.isShoot ? trip.shootLine : trip.outingLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func actions(_ trip: Trip) -> some View {
        if trip.completedAt == nil {
            Button {
                store.setCompleted(true, tripID: trip.id)
            } label: {
                Label("Finish", systemImage: "checkmark.circle")
            }
        } else {
            Button {
                store.setCompleted(false, tripID: trip.id)
            } label: {
                Label("Reopen", systemImage: "arrow.uturn.backward")
            }
        }
        Button(role: .destructive) {
            toDelete = trip
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }


    private var older: some View {
        Menu {
            ForEach([OutingCategory.trip, .spot, .experience, .stay, .idea]) { category in
                Button {
                    starting = category
                } label: {
                    Label(category.title, systemImage: category.symbol)
                }
            }
            Button {
                router.open(.scenes)
            } label: {
                Label("Scenes", systemImage: "film")
            }
        } label: {
            Text("Start the older way")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
        }
        .padding(.top, 16)
    }
}
