import SwiftUI





struct QuickReviewSheet: View {
    let tripID: UUID
    let clipID: UUID

    let title: String

    var note: String? = nil

    var onDone: () -> Void

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var favourite = false
    @State private var loaded = false
    @State private var deleted = false
    @State private var confirmDelete = false
    @State private var showFull = false

    @State private var trim: TrimModel? = nil

    @State private var trimSent = false
    @State private var trimProblem: String? = nil

    private var trip: Trip? { store.trip(id: tripID) }
    private var clip: Clip? { trip?.clips.first { $0.id == clipID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let clip, let trip {
                        if let trim {
                            TrimEditor(model: trim, problem: trimProblem, onReset: { trimProblem = nil })
                        } else {
                            picture(clip, trip: trip)
                        }
                        takeLines(clip)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Name it for what's in it")
                            .font(.headline)
                        NameField(name: $name, suggestions: trip?.nameSuggestions() ?? [])
                    }
                    HStack(spacing: 12) {
                        Button {
                            favourite.toggle()
                        } label: {
                            Label("Best take", systemImage: favourite ? "star.fill" : "star")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(favourite ? Color.yellow : Color.secondary)
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    Button {
                        save()
                        trim?.player.pause()
                        showFull = true
                    } label: {
                        Label("Tags, notes and more", systemImage: "tag")
                    }
                    .font(.subheadline)
                    Text(trim == nil
                         ? "Every take you keep counts. Tags, notes and the rest are under Clips."
                         : "Every take you keep counts. A trim is made when you tap Another take or Done.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button {
                        guard roomToTrim() else { return }
                        save()
                        applyTrim()
                        dismiss()
                    } label: {
                        Text("Another take")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        guard roomToTrim() else { return }
                        save()
                        applyTrim()
                        onDone()
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .tint(.orange)
                .padding(.horizontal)
                .padding(.vertical, 12)
                .background(.bar)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear(perform: load)
        .onDisappear {

            save()
            applyTrim()
        }
        .sheet(isPresented: $showFull, onDismiss: reload) {

            ReviewView(tripID: tripID, clipID: clipID, autoplay: true, preselectSuggestions: false, title: title,
                       showsTrim: false)
        }
        .confirmationDialog("Delete this take?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleted = true
                if let clip, let trip {
                    Thumbnails.forget(store.clipURL(clip, in: trip))
                }
                store.deleteClip(clipID, from: tripID)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The file is removed from your phone.")
        }
    }


    private func picture(_ clip: Clip, trip: Trip) -> some View {
        let wide = clip.orientation == Clip.landscape
        return Button {
            save()
            showFull = true
        } label: {
            ClipThumbnail(url: store.clipURL(clip, in: trip), clip: clip)
                .frame(width: wide ? nil : 210, height: wide ? 200 : 330)
                .frame(maxWidth: wide ? .infinity : nil)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .shadow(radius: 6)
                }
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Watch it")
    }


    @ViewBuilder
    private func takeLines(_ clip: Clip) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Take \(clip.take) · " + String(format: "%.1f s", clip.durationSeconds))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if let check = clip.check {
                let passed = clip.checkPassed ?? true
                Label(check, systemImage: passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(passed ? Color.green : Color.orange)
            }
            if clip.stoppedShort {
                Label("It stopped before its planned length. Keep it if it's good: it still counts.",
                      systemImage: "timer")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let note {
                Label(note, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func load() {
        guard !loaded, let clip else { return }
        loaded = true
        name = clip.name ?? ""
        favourite = clip.favourite
        if clip.canTrim, let trip {
            trim = TrimModel(url: store.clipURL(clip, in: trip), clip: clip)
        }
    }


    private func reload() {
        guard let clip else { return }
        name = clip.name ?? ""
        favourite = clip.favourite
        trim?.player.play()
    }


    private func roomToTrim() -> Bool {
        guard let trim, trim.isTrimmed else { return true }
        trimProblem = store.trimRoomProblem(keeping: trim.keptBytes)
        return trimProblem == nil
    }



    private func applyTrim() {
        guard !trimSent, !deleted, let trim, trim.isTrimmed, let clip else { return }
        trimSent = true
        trim.player.pause()
        let cut = trim.cut
        let what = "\(title) take \(clip.take)"
        let clipID = clipID
        let tripID = tripID
        let store = store
        Task {
            do {
                try await store.trimClip(clipID, in: tripID, cut: cut)
            } catch {
                store.trimNotice = what + " couldn't be trimmed, so it's kept whole. "
                    + (error.localizedDescription.hasSuffix(".") ? error.localizedDescription : error.localizedDescription + ".")
                    + " You can trim it from Clips."
            }
        }
    }

    private func save() {
        guard loaded, !deleted, let clip else { return }
        if clip.favourite != favourite {
            var updated = clip
            updated.favourite = favourite
            store.updateClip(updated, in: tripID)
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if (clip.displayName ?? "") != trimmed {
            if let trip {
                Thumbnails.forget(store.clipURL(clip, in: trip))
            }
            store.setName(trimmed, clipID: clipID, tripID: tripID)
        }
    }
}
