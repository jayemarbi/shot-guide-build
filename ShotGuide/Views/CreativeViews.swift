import SwiftUI



struct CreativeStrip: View {
    let shots: [CreativeShot]
    let filmed: Set<String>
    @Binding var open: Bool
    var onPick: (CreativeShot) -> Void
    var onOwn: () -> Void

    @ObservedObject private var library = CreativeLibrary.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text(shots.count == 1 ? "1 creative" : "\(shots.count) creative")
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.bold))
                    Spacer(minLength: 0)
                    if !open, !filmed.isDisjoint(with: shots.map(\.id)) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.green)
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.orange)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(shots) { shot in
                            Button {
                                onPick(shot)
                            } label: {
                                tile(shot)
                            }
                            .buttonStyle(.plain)
                        }
                        Button(action: onOwn) {
                            VStack(alignment: .leading, spacing: 5) {
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                                    .frame(width: 76, height: 108)
                                    .overlay(Image(systemName: "plus").font(.title2).foregroundStyle(.secondary))
                                Text("My own idea")
                                    .font(.caption2)
                                    .frame(width: 76, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.leading, 34)
        .padding(.vertical, 2)
    }

    private func tile(_ shot: CreativeShot) -> some View {
        let done = filmed.contains(shot.id)
        return VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topTrailing) {
                still(shot)
                    .frame(width: 76, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(done ? Color.green : Color.clear, lineWidth: 3))
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.white, Color.green)
                        .padding(4)
                }
            }
            Text(shot.title)
                .font(.caption2)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: 76, alignment: .leading)
        }
    }

    @ViewBuilder
    private func still(_ shot: CreativeShot) -> some View {
        if let image = library.still(for: shot) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle().fill(Color.secondary.opacity(0.2))
        }
    }
}



struct CreativeCardContent: View {
    let shot: CreativeShot
    let rowTitle: String

    @ObservedObject private var library = CreativeLibrary.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 14) {
                Group {
                    if let image = library.still(for: shot) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Rectangle().fill(Color.secondary.opacity(0.2))
                    }
                }
                .frame(width: 150, height: 266)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityLabel("The shot to aim for")
                VStack(alignment: .leading, spacing: 8) {
                    Text("AIM FOR THIS")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(shot.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(shot.sourceLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Counts for \(rowTitle)")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.18), in: Capsule())
                        .foregroundStyle(Color.green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("What it is").font(.headline)
                Text(shot.what)
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("How to get it").font(.headline)
                ForEach(Array(shot.how.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.black)
                            .frame(width: 24, height: 24)
                            .background(Color.orange, in: Circle())
                        Text(step)
                            .foregroundStyle(Color.primary.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let edit = shot.edit {
                Label {
                    Text("In the edit: " + edit)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "film.stack")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }
}
