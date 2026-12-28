import SwiftUI



struct TripFactsView: View {
    let tripID: UUID
    let day: Int

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss
    @State private var facts = TripFacts()
    @State private var loaded = false
    @State private var sunLine: String? = nil
    @State private var timeline: [String] = []

    private var place: String {
        (store.trip(id: tripID)?.day(day).place ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }


    private var category: OutingCategory? {
        store.trip(id: tripID)?.category
    }


    private var isScored: Bool {
        store.trip(id: tripID)?.isScored ?? false
    }


    private static let ratings: [Double] = Array(stride(from: 10.0, through: 1.0, by: -0.5))

    var body: some View {
        NavigationStack {
            Form {
                switch category {
                case .experience:
                    experienceSection
                case .stay:
                    staySection
                case .trip:
                    tripSection
                case .spot, .idea, .none:
                    walkSections
                }

                CostsSection(tripID: tripID, day: day)

                Section {
                    TextField("Weather and temperature, e.g. 24°C and clear", text: $facts.weather, axis: .vertical)
                    TextField("How busy, e.g. quiet before 8 am", text: $facts.crowds, axis: .vertical)
                } header: {
                    Text("On the day")
                }

                Section {
                    if !isScored {
                        Picker("Your rating", selection: $facts.rating) {
                            Text("Not rated").tag(Double?.none)
                            ForEach(Self.ratings, id: \.self) { value in
                                Text(TripFacts.score(value) + "/10").tag(Double?.some(value))
                            }
                        }
                    }
                    TextField("Best bit", text: $facts.bestBit, axis: .vertical)
                    TextField("Downsides", text: $facts.downsides, axis: .vertical)
                } header: {
                    Text(isScored ? "Best and worst" : "Your rating")
                } footer: {
                    Text(isScored
                         ? "For honest reviews and your TALK at home. Your score is in the Score section, under At home."
                         : "For rated lists and honest reviews, and the verdict in your TALK at home.")
                }

                Section {
                    TextField("Looks like, e.g. Switzerland", text: $facts.looksLike)
                    TextField("A hook or caption that came to you", text: $facts.lines, axis: .vertical)
                        .lineLimit(2...6)
                } header: {
                    Text("Ideas")
                } footer: {
                    Text("Looks like is for lookalike lists, where a place could pass for somewhere famous.")
                }

                LinksSection(tripID: tripID, day: day)

                Section {
                    TextField("Anything worth knowing", text: $facts.tips, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Tips")
                }

                filledInSection
            }
            .navigationTitle(place.isEmpty ? (category?.factsTitle ?? "Place facts") : place)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.updateFacts(facts, tripID: tripID, day: day)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                let trip = store.trip(id: tripID)
                facts = trip?.dayFacts(day) ?? TripFacts()
                sunLine = trip?.sunLine(day: day)
                timeline = trip?.timeline(day: day) ?? []
            }
        }
    }



    @ViewBuilder
    private var walkSections: some View {
        Section {
            TextField("Distance, e.g. 8 km return", text: $facts.distance)
            TextField("Time, e.g. 3 hours", text: $facts.time)
            TextField("Elevation gain, e.g. 600 m", text: $facts.elevation)
            Picker("Difficulty", selection: $facts.difficulty) {
                Text("Not set").tag("")
                Text("Easy").tag("Easy")
                Text("Moderate").tag("Moderate")
                Text("Hard").tag("Hard")
            }
        } header: {
            Text("The walk")
        }

        Section {
            TextField("Entry cost, e.g. free, or $15 park pass", text: $facts.cost)
            TextField("Parking", text: $facts.parking, axis: .vertical)
            TextField("Getting there", text: $facts.gettingThere, axis: .vertical)
            TextField("Best time to go", text: $facts.bestTime, axis: .vertical)
            TextField("Bookings and permits, e.g. book a timed entry online", text: $facts.bookings, axis: .vertical)
            TextField("Facilities, e.g. toilets, water, no phone signal", text: $facts.facilities, axis: .vertical)
        } header: {
            Text("Visiting")
        } footer: {
            Text("Entry cost is what it costs anyone to visit. What you spent goes below.")
        }
    }

    private var experienceSection: some View {
        Section {
            TextField("Price, e.g. $159 each", text: $facts.cost)
            TextField("How long, e.g. 25 min on the water, 1 hour all up", text: $facts.time, axis: .vertical)
            TextField("Booking, e.g. book online the day before", text: $facts.bookings, axis: .vertical)
            TextField("Who can do it, e.g. 3 and over, under 120 kg", text: $facts.limits, axis: .vertical)
            TextField("What to wear and bring", text: $facts.bring, axis: .vertical)
            TextField("What's included, e.g. the photo package", text: $facts.included, axis: .vertical)
            TextField("Meeting point", text: $facts.gettingThere, axis: .vertical)
            TextField("Best time to go", text: $facts.bestTime, axis: .vertical)
        } header: {
            Text("The experience")
        } footer: {
            Text("Price is what anyone pays. What you spent goes below.")
        }
    }

    private var staySection: some View {
        Section {
            TextField("Price a night, e.g. $420", text: $facts.cost)
            TextField("Booking, e.g. books out months ahead", text: $facts.bookings, axis: .vertical)
            TextField("What's included, e.g. breakfast, the hot tub", text: $facts.included, axis: .vertical)
            TextField("Check-in and check-out", text: $facts.checkIn, axis: .vertical)
            TextField("Getting there", text: $facts.gettingThere, axis: .vertical)
            TextField("Facilities, e.g. kitchen, no phone signal", text: $facts.facilities, axis: .vertical)
        } header: {
            Text("The stay")
        } footer: {
            Text("Price a night is what anyone pays. What you spent goes below.")
        }
    }

    private var tripSection: some View {
        Section {
            TextField("How long, e.g. 10 days", text: $facts.time)
            TextField("The route, e.g. Christchurch to Queenstown", text: $facts.gettingThere, axis: .vertical)
            TextField("Bookings, e.g. the car and the ferry", text: $facts.bookings, axis: .vertical)
            TextField("Best time to go", text: $facts.bestTime, axis: .vertical)
        } header: {
            Text("The trip")
        } footer: {
            Text("Each spot, experience and stay keeps its own facts. These are for the trip as a whole.")
        }
    }

    private var filledInSection: some View {
        Section {
            if let sunLine {
                Label(sunLine, systemImage: "sun.horizon.fill")
            }
            if timeline.isEmpty {
                Text("Where you filmed, and when you got there, shows up here once you've filmed.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(timeline.enumerated()), id: \.offset) { entry in
                    Text(entry.element)
                }
            }
        } header: {
            Text("Filled in for you")
        } footer: {
            Text("Fill in whatever you know about \(place.isEmpty ? "this place" : place). It all goes into facts.txt in its "
                 + "folder with the sun's times and the timeline, for on-screen text, guides, price lists, rated lists "
                 + "and the scripts for TALK and VOICEOVER.")
        }
    }
}
