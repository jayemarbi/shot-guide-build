import SwiftUI



struct CreativeShotsView: View {
    @ObservedObject private var library = CreativeLibrary.shared
    @State private var use: String? = nil


    private var uses: [String] {
        var seen: [String] = []
        for shot in library.shots {
            for item in shot.uses ?? [] where !seen.contains(item) {
                seen.append(item)
            }
        }
        return seen
    }

    private var shown: [CreativeShot] {
        guard let use else { return library.shots }
        return library.shots.filter { ($0.uses ?? []).contains(use) }
    }

    var body: some View {
        List {
            if library.shots.isEmpty {
                Text("No creative shots in this build yet.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("All", selected: use == nil) { use = nil }
                            ForEach(uses, id: \.self) { item in
                                chip(item, selected: use == item) { use = item }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(shown) { shot in
                        NavigationLink {
                            CreativeShotDetail(shot: shot)
                        } label: {
                            row(shot)
                        }
                    }
                } footer: {
                    Text("From the reels you send. New ones come with the next build, and show beside the matching "
                        + "shots on a spot's page.")
                }
            }
        }
        .navigationTitle("Creative shots")
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.orange : Color(.secondarySystemGroupedBackground), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func row(_ shot: CreativeShot) -> some View {
        HStack(spacing: 12) {
            CreativeStill(shot: shot)
                .frame(width: 54, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(shot.title)
                    .font(.headline)
                Text(shot.what)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let uses = shot.uses, !uses.isEmpty {
                    Text(uses.joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }
}


struct CreativeStill: View {
    let shot: CreativeShot

    var body: some View {
        if let image = CreativeLibrary.shared.still(for: shot) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(Color.secondary.opacity(0.2))
                .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
        }
    }
}



struct CreativeShotDetail: View {
    let shot: CreativeShot

    var body: some View {
        List {
            Section {
                CreativeStill(shot: shot)
                    .aspectRatio(9 / 16, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            Section("What it captures") {
                Text(shot.what)
            }
            Section("How to film it") {
                ForEach(Array(shot.how.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.orange)
                            .frame(width: 18)
                        Text(step)
                    }
                }
            }
            if let uses = shot.uses, !uses.isEmpty {
                Section("Used in") {
                    Text(uses.joined(separator: " · "))
                        .foregroundStyle(Color.orange)
                        .fontWeight(.semibold)
                }
            }
            if let edit = shot.edit, !edit.isEmpty {
                Section("What the edit makes of it") {
                    Text(edit)
                }
            }
            Section {
                LabeledContent("Shows beside", value: rowTitle)
                LabeledContent("Suits", value: suits)
            } footer: {
                Text(shot.sourceLine)
            }
        }
        .navigationTitle(shot.title)
        .navigationBarTitleDisplayMode(.inline)
    }


    private var rowTitle: String {
        let pieces = shot.row.split(separator: ".", maxSplits: 1).map(String.init)
        guard let type = pieces.first.flatMap({ ShotType(rawValue: $0) }) else { return shot.row }
        return ShotRow(shot: type, role: pieces.count > 1 ? pieces[1] : nil).title
    }


    private var suits: String {
        guard let kinds = shot.kinds, !kinds.isEmpty else { return "Anywhere" }
        let all = OutingKinds.spots + OutingKinds.experiences + OutingKinds.stays
        let names = kinds.compactMap { id in all.first { $0.id == id }?.title }
        return names.isEmpty ? "Anywhere" : names.joined(separator: ", ")
    }
}
