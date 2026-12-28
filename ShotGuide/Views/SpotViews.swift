import SwiftUI




struct SpaceBar: View {
    let minutes: Int

    var fraction: Double? = nil

    private var low: Bool { minutes < 15 }

    private var text: String { "\(minutes) min of 4K left" }

    private var filled: Double {
        min(1, max(0.04, fraction ?? Double(minutes) / 180))
    }

    var body: some View {
        HStack(spacing: 4) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.3))
                Capsule()
                    .fill(low ? Color.red : Color.green)
                    .frame(width: 40 * filled)
            }
            .frame(width: 40, height: 5)
            Text(text)
                .foregroundStyle(low ? Color.red : Color.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("About \(text)")
    }
}



struct SpotSheet: View {
    let tripID: UUID

    let number: Int?

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var main = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Its name, like Lower Falls", text: $name)
                        .textInputAutocapitalization(.words)
                    Toggle("This is a main spot", isOn: $main)
                        .tint(.orange)
                } footer: {
                    Text(main
                         ? "A main spot gets the full list, like a second waterfall you planned the day around."
                         : "Found on the way: a few shots of it, and its own Travel, so a reel just about it has its "
                            + "build-up.")
                }
            }
            .navigationTitle(number == nil ? "Add another spot" : "Change the spot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(number == nil ? "Add" : "Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let number, let added = store.trip(id: tripID)?.spots, added.indices.contains(number - 1) else { return }
        name = added[number - 1].name
        main = added[number - 1].main
    }

    private func save() {
        if let number {
            store.updateSpot(number, name: name, main: main, tripID: tripID)
        } else {
            store.addSpot(name: name, main: main, tripID: tripID)
        }
        dismiss()
    }
}


struct JourneySheet: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = JourneyMode.plane
    @State private var from = ""
    @State private var to = ""
    @State private var conditions = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                JourneyFields(mode: $mode, from: $from, to: $to)
            }
            .navigationTitle("The journey")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.setJourney(mode: mode, from: from, to: to, conditions: conditions, tripID: tripID)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded, let trip = store.trip(id: tripID) else { return }
                loaded = true
                mode = trip.journeyKind
                from = trip.journeyFrom ?? ""
                to = trip.journeyTo ?? ""
                conditions = trip.journeyConditions ?? ""
            }
        }
    }
}


struct JourneyFields: View {
    @Binding var mode: JourneyMode
    @Binding var from: String
    @Binding var to: String

    var body: some View {
        Section {
            Picker("How", selection: $mode) {
                ForEach(JourneyMode.allCases) { choice in
                    Label(choice.title, systemImage: choice.symbol).tag(choice)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("How")
        } footer: {
            Text("Each has its own departure, in between and arrival shots.")
        }
        Section {
            TextField("Like Sydney", text: $from)
                .textInputAutocapitalization(.words)
        } header: {
            Text("From")
        }
        Section {
            TextField("Like San Francisco", text: $to)
                .textInputAutocapitalization(.words)
        } header: {
            Text("To")
        } footer: {
            Text("It's named from these, like Sydney to San Francisco. Every clip is tagged with how you went, like "
                + "Plane, so a takeoff is easy to find later.")
        }
    }
}
