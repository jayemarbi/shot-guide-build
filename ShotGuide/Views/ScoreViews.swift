import SwiftUI




struct ScoreView: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var scores: [String: Int] = [:]
    @State private var rating: Double? = nil
    @State private var verdict = ""
    @State private var loaded = false


    private static let ratings: [Double] = Array(stride(from: 10.0, through: 1.0, by: -0.5))

    private var trip: Trip? { store.trip(id: tripID) }
    private var factors: [ScoreFactor] { trip?.scoreFactors ?? [] }
    private var counting: [ScoreFactor] { factors.filter { $0.counts } }
    private var describing: [ScoreFactor] { factors.filter { !$0.counts } }
    private var estimate: Double? { Scores.estimate(scores, factors: factors) }

    var body: some View {
        NavigationStack {
            Form {
                overallSection
                Section {
                    ForEach(counting) { item in
                        ScoreRow(factor: item, score: binding(item.id), heart: item.id == counting.first?.id)
                    }
                } header: {
                    Text("How good it was")
                } footer: {
                    Text("These make up the estimate, with \(counting.first?.title ?? "the first") counting double. "
                         + "Tap a number again to skip one that doesn't apply.")
                }
                if !describing.isEmpty {
                    Section {
                        ForEach(describing) { item in
                            ScoreRow(factor: item, score: binding(item.id))
                        }
                    } header: {
                        Text("What it's like")
                    } footer: {
                        Text("These don't count towards the estimate. They're for lists like easy wins and hidden gems, "
                             + "and for picking what to post.")
                    }
                }
                Section {
                    TextField("Like: the best 25 minutes of the whole trip", text: $verdict, axis: .vertical)
                        .lineLimit(1...3)
                } header: {
                    Text("In one line")
                } footer: {
                    Text("Your verdict, for posts and your TALK at home.")
                }
            }
            .navigationTitle(trip?.place ?? "Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.updateScore(tripID: tripID, scores: scores, rating: rating, verdict: verdict)
                        dismiss()
                    }
                }
            }
            .onAppear(perform: load)
        }
    }

    private var overallSection: some View {
        Section {
            Picker("Your score", selection: $rating) {
                Text("Not given").tag(Double?.none)
                ForEach(Self.ratings, id: \.self) { value in
                    Text(TripFacts.score(value) + "/10").tag(Double?.some(value))
                }
            }
            HStack {
                Text("Estimate from the scores")
                Spacer()
                Text(estimate.map { Scores.text($0) + "/10" } ?? "Score some below")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if rating == nil, let estimate {
                let nearest = min(max((estimate * 2).rounded() / 2, 1), 10)
                Button("Use \(TripFacts.score(nearest))/10 as your score") {
                    rating = nearest
                }
            }
        } header: {
            Text("Overall")
        } footer: {
            Text("Your own score is what lists go by. The estimate fills in where you haven't given one.")
        }
    }

    private func binding(_ id: String) -> Binding<Int?> {
        Binding(get: { scores[id] }, set: { scores[id] = $0 })
    }

    private func load() {
        guard !loaded, let trip else { return }
        loaded = true
        let facts = trip.scoreFacts
        scores = facts.scores
        rating = facts.rating
        verdict = facts.verdict
    }
}



struct ScoreRow: View {
    let factor: ScoreFactor
    @Binding var score: Int?

    var heart = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(factor.title)
                    .font(.headline)
                if heart {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(Color.orange)
                        .accessibilityLabel("Counts double")
                }
                Spacer()
                Text(score.map { String($0) } ?? "–")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(score == nil ? Color.secondary : Color.orange)
            }
            Text(factor.line)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                ForEach(1...10, id: \.self) { value in
                    Button {
                        score = score == value ? nil : value
                    } label: {
                        Text(String(value))
                            .font(.subheadline.monospacedDigit().weight(score == value ? .bold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(fill(value), in: RoundedRectangle(cornerRadius: 7))
                            .foregroundStyle(score == value ? Color.black : Color.primary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("\(factor.title), \(value)")
                }
            }
            HStack(alignment: .firstTextBaseline) {
                Text("1 · " + factor.low)
                Spacer(minLength: 8)
                Text(factor.high + " · 10")
                    .multilineTextAlignment(.trailing)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }


    private func fill(_ value: Int) -> Color {
        guard let score else { return Color(.tertiarySystemFill) }
        if value == score {
            return .orange
        }
        return value < score ? Color.orange.opacity(0.25) : Color(.tertiarySystemFill)
    }
}
