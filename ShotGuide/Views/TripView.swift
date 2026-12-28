import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers







struct TripView: View {
    let tripID: UUID

    var copyNow = false

    @EnvironmentObject var store: TripStore
    @EnvironmentObject var location: LocationService

    @ObservedObject private var creative = CreativeLibrary.shared
    @State private var creativeClosed: Set<String> = []

    @State private var pickingForCreative = false
    @State private var creativeMessage: String? = nil
    @State private var freedMessage: String? = nil
    @State private var separateAsk: SeparateAsk? = nil
    @State private var copyAsked = false
    @State private var exporting = false
    @State private var exportedFile: SharedFile? = nil
    @State private var sharing: SharedFile? = nil
    @State private var exportError: String? = nil
    @State private var pickingFolder = false
    @State private var copyProgress: String? = nil
    @State private var copiedMessage: String? = nil
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var importMessage: String? = nil

    @State private var added: AddedClips? = nil
    @State private var showFacts = false
    @State private var showCosts = false

    @State private var selectedDay: Int? = nil
    @State private var showStartDay = false
    @State private var showTypePicker = false
    @State private var showAllShots = false

    @State private var editingTown = false
    @State private var townDraft = ""

    @State private var card: ShotRow? = nil
    @AppStorage("clipsByName") private var clipsByName = false

    @State private var lastCopy: TripStore.CopySummary? = nil

    @State private var thermal = ProcessInfo.processInfo.thermalState
    @State private var battery: Float = -1
    @State private var charging = false

    @State private var showKindPicker = false

    @State private var showScore = false

    @State private var theirItems: [PhotosPickerItem] = []
    @State private var pickingIdea = false

    @State private var ideaToFilm: UUID? = nil
    @State private var confirmingEnd = false
    @AppStorage("moreShotsOpen") private var moreShotsOpen = false

    @State private var closedSections: Set<String> = []
    @State private var addingSpot = false
    @State private var spotToEdit: SpotEdit? = nil
    @State private var editingJourney = false


    @State private var openCards: Set<String> = Tour.openCards
    @State private var openMore: Set<String> = Tour.openMore
    @State private var tile: SpotTile? = nil
    @State private var grabbing: ShotRow? = nil
    @State private var placeEdit: PlaceEdit? = nil


    struct SpotEdit: Identifiable {
        let id: Int
    }


    struct AddedClips: Identifiable {
        let id = UUID()
        let clipIDs: [UUID]
        let note: String?
    }

    var body: some View {
        alerts(sheets(spotSheets(phoneEvents(page))))
    }


    private func spotSheets<Page: View>(_ view: Page) -> some View {
        view
            .sheet(isPresented: $addingSpot) {
                SpotSheet(tripID: tripID, number: nil)
            }
            .sheet(item: $spotToEdit) { edit in
                SpotSheet(tripID: tripID, number: edit.id)
            }
            .sheet(isPresented: $editingJourney) {
                JourneySheet(tripID: tripID)
            }
            .sheet(item: $tile) { tile in
                SpotTileSheet(tripID: tripID, tile: tile)
            }
            .sheet(item: $placeEdit) { edit in
                PlaceSheet(tripID: tripID, edit: edit)
            }
            .fullScreenCover(item: $grabbing) { row in
                ShotScreen(tripID: tripID, day: currentDay, row: row)
            }
    }


    private func phoneEvents<Page: View>(_ view: Page) -> some View {
        view
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                DispatchQueue.main.async { thermal = ProcessInfo.processInfo.thermalState }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                readBattery()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
                readBattery()
            }
    }



    @ViewBuilder
    private var page: some View {
        if let trip = store.trip(id: tripID) {
            content(for: trip)
        } else {
            Text("This trip couldn't be found.")
                .foregroundStyle(.secondary)
        }
    }


    private func dayNumber(_ trip: Trip) -> Int {
        min(selectedDay ?? trip.lastDayNumber, trip.lastDayNumber)
    }

    private var currentDay: Int {
        store.trip(id: tripID).map { dayNumber($0) } ?? 1
    }

    private func content(for trip: Trip) -> some View {
        let day = dayNumber(trip)
        return List {
            if trip.completedAt != nil {

                completedSection(trip)
            } else if trip.isShoot {

                shootSection(trip)
            } else if trip.isMasterSpot {
                spotPage(trip)
            } else if trip.isOuting {
                outingSections(trip)
            } else {
                daysSection(trip)
                headerSection(trip, day: day)
                daySection(trip, day: day)
                anyTimeSection(trip, day: day)
                homeSection(trip, day: day)
            }
            clipsSection(trip, day: day)
            if !trip.isMasterSpot || trip.completedAt != nil {
                completeButton(trip)
            }
        }
        .overlay(alignment: .bottomTrailing) {

            if trip.completedAt == nil && !trip.isShoot {
                GrabButton {
                    grabbing = GrabButton.row(for: trip)
                }
            }
        }
        .onAppear {

            location.start()
            scheduleLightAlerts()
            if copyNow && !copyAsked && !trip.clips.isEmpty {
                copyAsked = true
                pickingForCreative = false
                pickingFolder = true
            }
            UIDevice.current.isBatteryMonitoringEnabled = true
            readBattery()
            thermal = ProcessInfo.processInfo.thermalState
        }
        .navigationTitle(trip.place)
        .navigationBarTitleDisplayMode(trip.isMasterSpot && trip.completedAt == nil ? .inline : .automatic)
        .toolbar {


            ToolbarItem(placement: .principal) {
                pageTitle(trip)
            }
            ToolbarItem(placement: .primaryAction) {
                exportButton(trip)
            }
            ToolbarItem(placement: .primaryAction) {
                if trip.completedAt != nil || trip.category == .trip || trip.isShoot {
                    EmptyView()
                } else if trip.isOuting {
                    outingMenu(trip)
                } else {
                    moreMenu(trip, day: day)
                }
            }
        }
        .navigationDestination(item: $ideaToFilm) { id in
            IdeaView(ideaID: id, filmAt: tripID)
        }
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder):
                copy(trip, to: folder)
            case .failure(let error):
                exportError = error.localizedDescription
            }
        }
        .shotFlow(tripID: tripID, day: day, card: $card)
    }

    @ViewBuilder
    private func exportButton(_ trip: Trip) -> some View {
        if exporting {
            ProgressView()
        } else {
            Menu {
                Button {
                    pickingForCreative = false
                    pickingFolder = true
                } label: {
                    Label("Copy to SSD or folder", systemImage: "externaldrive")
                }
                Button {
                    export(trip)
                } label: {
                    Label("Make a .zip file", systemImage: "doc.zipper")
                }
            } label: {
                Label("Export trip", systemImage: "square.and.arrow.up")
            }
            .disabled(trip.clips.isEmpty)
        }
    }


    private func moreMenu(_ trip: Trip, day: Int) -> some View {
        Menu {
            Button {
                showTypePicker = true
            } label: {
                Label("Trip type: \(trip.day(day).type.title)", systemImage: trip.day(day).type.symbol)
            }
            Button {
                showAllShots = true
            } label: {
                Label("All shots", systemImage: "book.fill")
            }
            Button {
                townDraft = trip.town(onDay: day) ?? ""
                editingTown = true
            } label: {
                Label(trip.town(onDay: day).map { "City or town: \($0)" } ?? "Add the city or town",
                      systemImage: "building.2.fill")
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }


    private func daysSection(_ trip: Trip) -> some View {
        let current = dayNumber(trip)
        return Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(trip.allDays) { day in
                        dayChip(day, label: day.label(in: trip.timeZone(onDay: day.number)),
                                selected: day.number == current)
                    }
                    addDayChip(next: trip.lastDayNumber + 1)
                }
            }
            .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    private func dayChip(_ day: TripDay, label: String, selected: Bool) -> some View {
        Button {
            selectedDay = day.number
        } label: {
            Text(selected ? label : "Day \(day.number)")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(selected ? Color.orange : Color.white.opacity(0.1), in: Capsule())
                .foregroundStyle(selected ? Color.black : Color.white)
        }
        .buttonStyle(.plain)
    }

    private func addDayChip(next: Int) -> some View {
        Button {
            showStartDay = true
        } label: {
            Label("Day \(next)", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Color.orange.opacity(0.17), in: Capsule())
                .foregroundStyle(Color.orange)
        }
        .buttonStyle(.plain)
    }




    private func headerSection(_ trip: Trip, day: Int) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                if !whereText(trip, day: day).isEmpty {
                    Text(whereText(trip, day: day))
                        .font(.subheadline.weight(.semibold))
                }
                coverageLine(trip, day: day)
                lightRow(trip)
                if store.spaceLeftText != nil {
                    spaceLine()
                }
                if let warning = phoneWarning {
                    Label(warning.text, systemImage: warning.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(warning.critical ? Color.red : Color.orange)
                        .padding(.top, 2)
                }
                if let copyProgress {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(copyProgress)
                    }
                    .padding(.top, 2)
                }
            }
            .font(.subheadline)
            .padding(.vertical, 4)
        }
    }


    private func whereText(_ trip: Trip, day: Int) -> String {
        let place = trip.day(day).place
        let line = trip.whereLine(day: day)
        guard place != trip.place, !place.isEmpty else { return line }
        return [place, line].filter { !$0.isEmpty }.joined(separator: " · ")
    }


    private func coverageLine(_ trip: Trip, day: Int) -> some View {
        let coverage = trip.dayCoverage(day)
        var parts: [String] = []
        if coverage.target(.light) > 0 && coverage.complete(.light) && !coverage.complete(.everyday) {
            parts.append("Light day ✓")
        }
        for level in [CoverageLevel.everyday, .full] {
            let done = coverage.done(level)
            let target = coverage.target(level)
            parts.append("\(level.title) \(done) of \(target)" + (target > 0 && done >= target ? " ✓" : ""))
        }
        return Text(parts.joined(separator: " · "))
            .foregroundStyle(.secondary)
    }


    private func lightRow(_ trip: Trip) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let line: String = lightLine(for: trip, at: context.date)
                ?? "Sunrise and sunset times show up once your location is found."
            Label(line, systemImage: "sun.horizon.fill")
                .foregroundStyle(Color.orange)
        }
    }


    private var phoneWarning: (text: String, symbol: String, critical: Bool)? {
        switch thermal {
        case .critical:
            return ("The phone is too hot to film well. Let it cool in the shade for a few minutes.",
                    "thermometer.sun.fill", true)
        case .serious:
            return ("The phone is getting hot, and recording may stop. Shade it between takes.", "thermometer.sun.fill", false)
        default:
            break
        }
        guard battery >= 0, !charging else { return nil }
        let percent = Int((battery * 100).rounded())
        if battery < 0.1 {
            return ("Battery at \(percent)%. The cold drains it faster, so keep the phone in a warm pocket between shots.",
                    "battery.25", true)
        }
        if battery < 0.25 {
            return ("Battery at \(percent)%. Plug in a power bank before a TIMELAPSE, HYPERLAPSE or ONE TAKE.",
                    "battery.25", false)
        }
        return nil
    }

    private func readBattery() {
        let device = UIDevice.current
        battery = device.batteryLevel
        charging = device.batteryState == .charging || device.batteryState == .full
    }



    private func daySection(_ trip: Trip, day: Int) -> some View {
        Section {
            ForEach(TripPhase.dayParts) { part in
                partLink(part, trip: trip, day: day)
            }
        } header: {
            Text("Your day")
        } footer: {
            Text("Each part lists its shots in the order you'd film them, grouped by what the phone goes on.")
        }
    }

    private func anyTimeSection(_ trip: Trip, day: Int) -> some View {
        Section {
            partLink(.bRoll, trip: trip, day: day)
        } header: {
            Text("Any time")
        }
    }

    private func partLink(_ part: TripPhase, trip: Trip, day: Int) -> some View {
        let progress = trip.progress(of: part, day: day)
        return NavigationLink {
            PartView(tripID: tripID, day: day, part: part)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: part.symbol)
                    .frame(width: 28)
                    .foregroundStyle(Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(part.title)
                        .font(.headline)
                    Text(part.buttonLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                progressText(progress)
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func progressText(_ progress: (done: Int, target: Int)) -> some View {
        if progress.target > 0 && progress.done >= progress.target {
            Label("\(progress.done) of \(progress.target)", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.green)
        } else if progress.target > 0 {
            Text("\(progress.done) of \(progress.target)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }




    private func homeSection(_ trip: Trip, day: Int) -> some View {
        Section {
            ForEach(TripPhase.atHome.rows) { row in
                Button {
                    card = row
                } label: {
                    ShotRowLabel(title: row.title, line: homeLine(row, trip: trip), status: homeStatus(row, trip: trip))
                }
            }
            factsRow(trip, day: day)
            costsRow(trip, day: day)
            PhotosPicker(selection: $pickedItems, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add from Photos")
                            .font(.headline)
                        Text("Clips and photos from your other cameras")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "photo.on.rectangle.angled")
                        .foregroundStyle(Color.orange)
                }
                .foregroundStyle(Color.primary)
            }
            .disabled(exporting)
        } header: {
            Text("At home")
        } footer: {
            Text("For after the trip. TALK and VOICEOVER read from a script written from your place facts.")
        }
    }


    private func homeLine(_ row: ShotRow, trip: Trip) -> String {
        guard row.shot == .talk || row.shot == .voiceover else { return row.line }
        guard trip.script(for: row.shot) != nil else {
            return row.shot == .talk ? "Add your script, then read it to camera" : "Add your script, then read it over the footage"
        }
        return row.line
    }


    private func homeStatus(_ row: ShotRow, trip: Trip) -> RowStatus? {
        let filmed = trip.allDays.reduce(0) { $0 + trip.takes(of: row, day: $1.number).count }
        if filmed > 0 {
            return .filmed(filmed)
        }
        return row.shot == .home ? RowStatus.progress(done: 0, target: 1) : nil
    }

    private static let factsHint = "Distance, time, costs, your rating and tips, for scripts, guides and on-screen text"


    private func factsRow(_ trip: Trip, day: Int) -> some View {
        let facts = trip.dayFacts(day)
        let summary = facts?.summary ?? ""
        return Button {
            showFacts = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Place facts")
                        .font(.headline)
                    Text(summary.isEmpty ? Self.factsHint : summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if facts != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                }
            }
        }
        .foregroundStyle(Color.primary)
    }


    private func costsRow(_ trip: Trip, day: Int) -> some View {
        let costs = trip.dayFacts(day)?.costs ?? []
        let line = costs.isEmpty ? "Add what you pay for as you go, for price lists and cost guides"
            : "Spent " + trip.totalLine(costs)
        return Button {
            showCosts = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Costs")
                        .font(.headline)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Color.orange)
            }
        }
        .foregroundStyle(Color.primary)
    }




    @ViewBuilder
    private func clipsSection(_ trip: Trip, day: Int) -> some View {
        let dayClips = trip.clips(onDay: day)
        if !dayClips.isEmpty {
            let groups = clipsByName ? ClipGroup.byName(dayClips) : ClipGroup.byShot(dayClips)
            Section {
                Picker("Group clips", selection: $clipsByName) {
                    Text("By shot").tag(false)
                    Text("By name").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                ForEach(groups) { group in
                    NavigationLink {
                        ClipGroupView(tripID: tripID, day: day, group: group)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.title)
                                    .font(.headline)
                                    .foregroundStyle(group.title == "No name yet" ? Color.secondary : Color.primary)
                                if let detail = group.detail {
                                    Text(detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Text("\(group.count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Clips · \(dayClips.count)")
            } footer: {
                Text(clipsByName
                     ? "The names you gave your clips. Ones without a name are under No name yet, and their geotags still say where they were filmed."
                     : "Tap a shot to see just its clips. Export copies everything to your SSD, filed by where it was filmed, with cutouts and captions for editing. Keep the app open while it works.")
            }
        }
    }



    private func sheets<Page: View>(_ view: Page) -> some View {
        view
            .sheet(isPresented: $showFacts) {
                TripFactsView(tripID: tripID, day: currentDay)
            }
            .sheet(isPresented: $showCosts) {
                CostsSheet(tripID: tripID, day: currentDay)
            }
            .sheet(isPresented: $showStartDay) {
                StartDaySheet(tripID: tripID) { number in
                    selectedDay = number
                }
            }
            .sheet(isPresented: $showTypePicker) {
                TypePickerSheet(tripID: tripID, day: currentDay)
            }
            .sheet(isPresented: $showAllShots) {
                AllShotsView(type: store.trip(id: tripID)?.day(currentDay).type ?? .general)
            }
            .sheet(item: $added) { batch in
                AddedClipsSheet(tripID: tripID, clipIDs: batch.clipIDs, note: batch.note)
            }
            .sheet(item: $sharing) { file in
                ShareSheet(items: [file.url])
            }
            .onChange(of: pickedItems) { _, items in
                guard !items.isEmpty else { return }
                importItems(items)
            }
            .onChange(of: theirItems) { _, items in
                guard !items.isEmpty else { return }
                importItems(items, theirs: true)
            }
            .sheet(isPresented: $showKindPicker) {
                KindPickerSheet(tripID: tripID)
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
    }


    private func showing(_ text: Binding<String?>) -> Binding<Bool> {
        Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } })
    }

    private func alerts<Page: View>(_ view: Page) -> some View {
        view
            .alert("Trip copied", isPresented: showing($copiedMessage)) {
                if let lastCopy, !lastCopy.verified.isEmpty {
                    Button("Free up space") { freeUpSpace(lastCopy) }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text(copiedMessage ?? "")
            }
            .alert("Free up space", isPresented: showing($freedMessage)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(freedMessage ?? "")
            }
            .alert("Two separate drives?", isPresented: Binding(get: { separateAsk != nil },
                                                                 set: { if !$0 { separateAsk = nil } })) {
                Button("Yes, two separate drives") { answerSeparate(true) }
                Button("No, the same drive") { answerSeparate(false) }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("These clips are also on “\(separateAsk?.otherName ?? "")”. Is that a different physical drive "
                     + "from “\(separateAsk?.driveName ?? "")”? Two parts of one drive don't count as two copies. "
                     + "Where you can, keep the two drives in different bags.")
            }
            .alert("Creative shots", isPresented: showing($creativeMessage)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(creativeMessage ?? "")
            }
            .alert("Added from Photos", isPresented: showing($importMessage)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
            .alert("Export didn't work", isPresented: showing($exportError)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportError ?? "")
            }
            .confirmationDialog("End this trip?", isPresented: $confirmingEnd, titleVisibility: .visible) {
                Button("End trip", role: .destructive) {
                    store.endTrip(tripID)
                }
                Button("Not yet", role: .cancel) {}
            } message: {
                Text("What you start from now on won't be tagged with it. Nothing moves, and you can start it again.")
            }
            .alert("City or town", isPresented: $editingTown) {
                TextField("Like Lakeside", text: $townDraft)
                Button("Save") {
                    store.setTown(townDraft, day: currentDay, tripID: tripID)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Where the trip is, under the state. It goes in the catalogue with every clip.")
            }
            .alert(
                "Trip exported",
                isPresented: Binding(get: { exportedFile != nil }, set: { if !$0 { exportedFile = nil } }),
                presenting: exportedFile
            ) { file in
                Button("Share…") {
                    exportedFile = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sharing = file }
                }
                Button("OK", role: .cancel) {}
            } message: { file in
                Text(Self.exportedText(file))
            }
    }

    private static func exportedText(_ file: SharedFile) -> String {
        "\(file.url.lastPathComponent) is in the Shot Guide folder. Plug into your PC, open iTunes, click the phone button, "
            + "then File Sharing › Shot Guide, and save it. (In the Apple Devices app it's Files › Shot Guide.) "
            + "Delete it from the phone afterwards to free up space."
    }


    private func lightLine(for trip: Trip, at date: Date) -> String? {
        let coordinate = trip.pinned == true ? nil : location.location?.coordinate
        guard let latitude = coordinate?.latitude ?? trip.latitude,
              let longitude = coordinate?.longitude ?? trip.longitude else { return nil }
        return SunCalc.lightLine(at: date, latitude: latitude, longitude: longitude)
    }


    private func spaceLine() -> some View {
        let space: String = store.spaceLeftText ?? ""
        let low: Bool = (store.minutesOfVideoLeft ?? 0) < 15
        let text: String = low ? space + ". Running low: copy a trip to your SSD to free some up." : space
        let colour: Color = low ? Color.red : Color.secondary
        return Text(text).foregroundStyle(colour)
    }


    private func scheduleLightAlerts() {
        guard let trip = store.trip(id: tripID) else { return }
        let now = Date()
        let lastDay = trip.day(trip.lastDayNumber)
        let filmingNow = now.timeIntervalSince(lastDay.startedAt) < 30 * 3600
            || trip.clips.contains { now.timeIntervalSince($0.recordedAt) < 12 * 3600 }
        guard filmingNow else { return }
        let coordinate = trip.pinned == true ? nil : location.location?.coordinate
        guard let latitude = coordinate?.latitude ?? lastDay.latitude ?? trip.latitude,
              let longitude = coordinate?.longitude ?? lastDay.longitude ?? trip.longitude else { return }
        LightAlerts.schedule(place: lastDay.place, latitude: latitude, longitude: longitude)
    }



    private func freeUpSpace(_ copy: TripStore.CopySummary) {
        lastCopy = nil
        startExport()
        copyProgress = "Checking the drive's copies…"
        Task { @MainActor in
            let result = await store.freeUpSpace(tripID: tripID, copy: copy) { copyProgress = $0 }
            endExport()
            if let ask = result.askSeparate {
                separateAsk = SeparateAsk(drive: ask.0, driveName: ask.1, other: ask.2, otherName: ask.3, copy: copy,
                                          result: result)
            } else {
                freedMessage = Self.freedText(result)
            }
        }
    }



    struct SeparateAsk {
        let drive: String
        let driveName: String
        let other: String
        let otherName: String
        let copy: TripStore.CopySummary
        let result: TripStore.FreeUpResult
    }

    private func answerSeparate(_ separate: Bool) {
        guard let ask = separateAsk else { return }
        separateAsk = nil
        FileCheck.setSeparate(ask.drive, ask.other, separate)
        if separate {
            freeUpSpace(ask.copy)
        } else {
            freedMessage = Self.freedText(ask.result)
        }
    }

    static func freedText(_ result: TripStore.FreeUpResult) -> String {
        func clips(_ count: Int) -> String {
            count == 1 ? "1 clip" : "\(count) clips"
        }
        var lines: [String] = []
        if result.removed > 0 {
            lines.append("\(clips(result.removed)) came off this phone. Each was checked byte for byte on the drive, "
                         + "and has a second copy in your PC backup or on another drive.")
        }
        if result.waiting > 0 {
            let verb = result.waiting == 1 ? "stays" : "stay"
            let backup = result.backupMade == nil
                ? "Your PC backup hasn't seen this drive yet."
                : result.backupStale
                    ? "The PC backup's list on this drive is over \(FileCheck.backupListDays) days old, so it no longer counts."
                    : "Your PC backup doesn't have them yet."
            lines.append("\(clips(result.waiting)) \(verb) on this phone for now. They're safe on the drive, but the phone "
                         + "has the only other copy. \(backup) Plug the SSD into the PC (the backup runs after the "
                         + "footage is added), then copy again and Free up space. Away from the PC, copying to a second "
                         + "drive works too.")
        }
        if result.mismatched > 0 {
            let verb = result.mismatched == 1 ? "doesn't" : "don't"
            lines.append("\(clips(result.mismatched)) on the drive \(verb) match the phone's byte for byte, so they stay "
                         + "on the phone. Copy again.")
        }
        return lines.isEmpty ? "Nothing to take off the phone." : lines.joined(separator: "\n\n")
    }



    private func importItems(_ items: [PhotosPickerItem], theirs: Bool = false) {
        pickedItems = []
        theirItems = []
        exporting = true
        copyProgress = "Adding from Photos…"
        UIApplication.shared.isIdleTimerDisabled = true
        Task { @MainActor in
            let ids = await MediaImporter.importItems(items, tripID: tripID, day: currentDay, store: store) { copyProgress = $0 }
            if theirs && !ids.isEmpty {
                store.markTheirs(ids, tripID: tripID)
            }
            endExport()
            var note: String? = ids.count == items.count ? nil : "\(ids.count) of \(items.count) added. The rest couldn't be read."
            if theirs && !ids.isEmpty {
                note = [note, "Marked as theirs: it's kept with yours, and never counts."].compactMap { $0 }.joined(separator: " ")
            }
            if ids.isEmpty {
                importMessage = "None of them could be read. Try again, or add them one at a time."
            } else {
                added = AddedClips(clipIDs: ids, note: note)
            }
        }
    }


    private func startExport() {
        exporting = true
        copyProgress = "Getting ready…"
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func endExport() {
        exporting = false
        copyProgress = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func export(_ trip: Trip) {
        startExport()
        Task { @MainActor in
            await ClipPrep.prepare(tripID: tripID, store: store) { copyProgress = $0 }
            copyProgress = "Packing the .zip file…"
            store.exportTrip(store.trip(id: tripID) ?? trip) { result in
                endExport()
                switch result {
                case .success(let url):
                    exportedFile = SharedFile(url: url)
                case .failure(let error):
                    exportError = error.localizedDescription
                }
            }
        }
    }

    private func copy(_ trip: Trip, to folder: URL) {
        startExport()
        Task { @MainActor in


            let first: TripStore.CopySummary
            do {
                first = try await copyOnce(trip, to: folder)
            } catch {
                endExport()
                exportError = error.localizedDescription
                    + "\n\nNothing was removed from this phone. Check the SSD is plugged in and has space, then copy again. "
                    + "Clips that made it across are checked and won't be copied twice."
                return
            }
            copyProgress = "Footage safe on the drive. Making cutouts and captions…"
            let prep = await ClipPrep.prepare(tripID: tripID, store: store) { copyProgress = $0 }
            let second = try? await copyOnce(trip, to: folder)

            let pieces = await store.makePieces(for: store.trip(id: tripID) ?? trip, to: folder) {
                copyProgress = $0
            }
            endExport()
            let summary = TripStore.CopySummary(path: first.path, copied: first.copied, alreadyThere: first.alreadyThere,
                                                verified: second?.verified ?? first.verified, creative: nil,
                                                drive: first.drive, inside: first.inside)
            lastCopy = summary
            let extrasNote = second == nil
                ? "\n\nThe footage is safe on the drive, but its cutouts and captions didn't copy. Copy again to add them."
                : ""
            copiedMessage = Self.copiedText(summary) + Self.piecesText(pieces) + extrasNote
                + (prep.note.map { "\n\n" + $0 } ?? "")
        }
    }


    private func copyOnce(_ trip: Trip, to folder: URL) async throws -> TripStore.CopySummary {
        try await withCheckedThrowingContinuation { continuation in
            store.copyTrip(store.trip(id: tripID) ?? trip, to: folder, progress: { done, total in
                copyProgress = "Copying \(done) of \(total) files to \(folder.lastPathComponent)…"
            }, completion: { result in
                continuation.resume(with: result)
            })
        }
    }

    private static func copiedText(_ summary: TripStore.CopySummary) -> String {
        func clips(_ count: Int) -> String {
            count == 1 ? "1 clip" : "\(count) clips"
        }
        let first: String
        if summary.copied == 0 {
            first = "Nothing new to copy: the clips were already safe on the drive, so only the catalogue was updated."
        } else if summary.alreadyThere == 0 {
            first = "\(clips(summary.copied)) copied and checked."
        } else {
            let verb = summary.alreadyThere == 1 ? "was" : "were"
            first = "\(clips(summary.copied)) copied and checked. \(clips(summary.alreadyThere)) already safe on the drive \(verb) skipped."
        }
        return first + " They're in \(summary.path).\n\nFree up space checks each clip byte for byte and takes it off this "
            + "phone once your PC backup (or a second drive) has it too. The trip keeps its shot list, names and counts."
            + creativeText(summary.creative)
    }


    private static func creativeText(_ update: CreativeLibrary.Update?) -> String {
        guard let update else { return "" }
        let all = update.total == 1 ? "1 in all" : "\(update.total) in all"
        if update.new == 0 {
            return "\n\nCreative shots: nothing new from the studio (\(all))."
        }
        return "\n\nCreative shots: \(update.new) new from the studio, \(all)."
    }


    static func piecesText(_ pieces: ClipPieces.Summary) -> String {
        var lines: [String] = []
        if !pieces.made.isEmpty {
            let names = ListFormatter.localizedString(byJoining: pieces.made)
            let verb = pieces.made.count == 1 ? "is" : "are"
            let they = pieces.made.count == 1 ? "it's" : "they're"
            lines.append("\(names) \(verb) over 400 MB, so \(they) also in the trip's \(ClipPieces.folderName) folder, "
                + "cut into pieces under 400 MB for editing from your PC.")
        }
        if !pieces.failed.isEmpty {
            let names = ListFormatter.localizedString(byJoining: pieces.failed)
            lines.append("\(names) couldn't be saved in pieces. Copy again to try again.")
        }
        return lines.isEmpty ? "" : "\n\n" + lines.joined(separator: " ")
    }
}

extension TripPhase {
    var symbol: String {
        switch self {
        case .onTheWay: return "car.fill"
        case .arriving: return "figure.walk"
        case .firstLook: return "eye.fill"
        case .atTheSpot: return "mountain.2.fill"
        case .leaving: return "figure.walk.departure"
        case .bRoll: return "film.stack"
        case .atHome: return "house.fill"
        }
    }
}



extension TripView {




    @ViewBuilder
    fileprivate func outingSections(_ trip: Trip) -> some View {


        outingAlerts(trip)
        if trip.category == .trip {
            if trip.usesMasterList {
                journeyMasterSection(.beforeYouLeave, trip: trip)
            }
            sectionBlock(.departure, spot: nil, title: ListSection.departure.title(for: .trip), trip: trip)
            sectionBlock(.between, spot: nil, title: ListSection.between.title(for: .trip), trip: trip)
            sectionBlock(.arrival, spot: nil, title: ListSection.arrival.title(for: .trip), trip: trip)
            if trip.usesMasterList {
                journeyMasterSection(.headingHome, trip: trip)
            }
            sectionBlock(.bRoll, spot: nil, title: ListSection.bRoll.title(for: .trip), trip: trip)
            journeyPhotosSection(trip)
            notesSection(trip)
        } else {
            let category = trip.category ?? .spot
            sectionBlock(.travel, spot: nil, title: ListSection.travel.title(for: category), trip: trip)
            sectionBlock(.spot, spot: nil, title: ListSection.spot.title(for: category), trip: trip)
            ForEach(Array((trip.spots ?? []).enumerated()), id: \.offset) { index, added in
                sectionBlock(.travel, spot: index + 1, title: "Travel to \(added.name)", trip: trip)
                sectionBlock(.spot, spot: index + 1, title: added.name, trip: trip)
            }
            if category == .spot {
                addSpotSection(trip)
            }
            sectionBlock(.bRoll, spot: nil, title: ListSection.bRoll.title(for: category), trip: trip)
            sectionBlock(.sounds, spot: nil, title: ListSection.sounds.title(for: category), trip: trip)
            creativeSection(trip)
            ideasHereSection(trip)
            notesSection(trip)
            outingHomeSection(trip)
        }
        scoreSection(trip)
    }





    @ViewBuilder
    fileprivate func spotPage(_ trip: Trip) -> some View {
        outingAlerts(trip)
        SpotTopSection(trip: trip, onTile: { tile = $0 }, onComplete: {
            store.setCompleted(true, tripID: tripID)
        })
        ForEach(trip.placeNumbers, id: \.self) { place in
            MasterSection(trip: trip, place: place, walkIn: true, openCards: $openCards, openMore: $openMore) { row in
                card = row
            }
            MasterSection(trip: trip, place: place, walkIn: false, openCards: $openCards, openMore: $openMore) { row in
                card = row
            }
        }
        addPlaceSection(trip)
    }


    private func addPlaceSection(_ trip: Trip) -> some View {
        let added = trip.spots ?? []
        let canTakeOff = !added.isEmpty && !trip.clips.contains { $0.stop == added.count }
        return Section {
            Button {
                placeEdit = PlaceEdit(number: nil, adding: true)
            } label: {
                Label("Add a spot", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .foregroundStyle(Color.orange)
            }
            .listRowBackground(Color.clear)
            if canTakeOff, let last = added.last {
                Button(role: .destructive) {
                    store.removeLastSpot(tripID: tripID)
                } label: {
                    Text("Take off \(last.name)")
                        .font(.subheadline)
                }
                .listRowBackground(Color.clear)
            }
        } footer: {
            Color.clear.frame(height: 64)
        }
    }



    private func journeyMasterSection(_ section: ListSection, trip: Trip) -> some View {
        let rows = section == .beforeYouLeave ? MasterList.beforeYouLeave(couple: trip.isCouple)
            : MasterList.headingHome(mode: trip.homeMode, passenger: trip.passenger == true)
        let list = ListCard(id: section.rawValue, title: "", hint: "", rows: rows)
        let core = rows.filter { $0.tier == .core }
        let done = !core.isEmpty && core.allSatisfy { !trip.listTakes(of: $0).isEmpty || trip.listIsAway($0) }
        let key = section.rawValue
        let open = Binding(get: { !closedSections.contains(key) },
                           set: { isOpen in
                               if isOpen {
                                   closedSections.remove(key)
                               } else {
                                   closedSections.insert(key)
                               }
                           })
        return Section {
            DisclosureGroup(isExpanded: open) {
                if section == .beforeYouLeave {
                    Picker("Who's here", selection: Binding(get: { trip.isCouple }, set: { couple in
                        store.update(tripID) { $0.couple = couple ? true : nil }
                    })) {
                        Text("Just me").tag(false)
                        Text("Two of us").tag(true)
                    }
                    .pickerStyle(.segmented)
                } else if trip.homeMode == .car {
                    Picker("Driving", selection: Binding(get: { trip.passenger == true }, set: { passenger in
                        store.update(tripID) { $0.passenger = passenger ? true : nil }
                    })) {
                        Text("Driving").tag(false)
                        Text("Passenger").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                CardRows(trip: trip, card: list, showsLabel: false, openMore: $openMore) { row in
                    card = row
                }
            } label: {
                MasterHeader(symbol: section.symbol, title: section.title(for: .trip),
                             line: done ? "Done" : section.line, done: done, small: true)
            }
            .tint(.orange)
        }
    }




    private func shootSection(_ trip: Trip) -> some View {
        Section {
            if exporting, let copyProgress {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(copyProgress)
                        .font(.subheadline)
                }
            } else if trip.clips.isEmpty {
                Text("Nothing filmed yet.")
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    pickingForCreative = false
                    pickingFolder = true
                } label: {
                    Label("Copy to SSD", systemImage: "externaldrive")
                        .font(.headline)
                }
            }
            PhotosPicker(selection: $pickedItems, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) {
                Label("Add from Photos", systemImage: "photo.on.rectangle.angled")
            }
            .disabled(exporting)
        } footer: {
            Text("Clips stay on this phone until two matching copies are confirmed.")
        }
    }


    private func completedSection(_ trip: Trip) -> some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(Color.green)
                VStack(alignment: .leading, spacing: 3) {
                    Text(trip.progressLine)
                        .font(.title3.weight(.semibold).monospacedDigit())
                    Text(trip.clips.count == 1 ? "1 clip" : "\(trip.clips.count) clips")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let done = trip.completedAt {
                        Text("Completed " + done.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text(trip.outingLine)
        } footer: {
            Text("Tap a shot below to watch its clips, name them and tag them. Then Export copies it all to the SSD.")
        }
    }


    private func completeButton(_ trip: Trip) -> some View {
        Section {
            if trip.completedAt == nil {
                Button {
                    store.setCompleted(true, tripID: tripID)
                } label: {
                    Label("Mark completed", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(Color.green)
                }
            } else {
                Button {
                    store.setCompleted(false, tripID: tripID)
                } label: {
                    Label("Reopen", systemImage: "arrow.uturn.backward")
                        .foregroundStyle(Color.orange)
                }
            }
        } footer: {
            Text(trip.completedAt == nil
                 ? "When you've got everything you wanted. It moves to Completed on the home page, where you can still "
                    + "tag its clips."
                 : "Brings back its shot list, to film more.")
        }
    }




    private func pageTitle(_ trip: Trip) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(spacing: 2) {
                Text(typeLine(trip))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 8) {
                    if let minutes = store.minutesOfVideoLeft {
                        SpaceBar(minutes: minutes, fraction: store.spaceFraction)
                    }
                    if let golden = goldenTime(for: trip, at: context.date) {
                        Label(golden, systemImage: "sun.horizon.fill")
                            .foregroundStyle(Color.orange)
                            .labelStyle(TightLabel())
                    }
                }
                .font(.caption2.weight(.semibold).monospacedDigit())
            }
        }
    }


    private func typeLine(_ trip: Trip) -> String {
        guard let category = trip.category else { return "Trip" }
        if category == .trip {
            return "Journey | " + trip.journeyKind.title
        }
        if let kind = trip.outingKind?.title, kind != category.title {
            return category.title + " | " + kind
        }
        return category.title
    }


    private func goldenTime(for trip: Trip, at date: Date) -> String? {

        let coordinate = trip.pinned == true ? nil : location.location?.coordinate
        guard let latitude = coordinate?.latitude ?? trip.latitude,
              let longitude = coordinate?.longitude ?? trip.longitude else { return nil }
        let sun = SunCalc.elevation(at: date, latitude: latitude, longitude: longitude)
        if sun.degrees >= 0 && sun.degrees < 6 {
            return "Golden now"
        }
        guard let next = SunCalc.nextCrossing(of: 6, rising: sun.degrees < 0, after: date, latitude: latitude,
                                              longitude: longitude) else { return nil }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: next)
    }

    private func subheading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 2, trailing: 16))
    }



    private func sectionBlock(_ section: ListSection, spot: Int?, title: String, trip: Trip) -> some View {
        let parts = trip.listParts.filter { $0.section == section && $0.spot == spot }
        let rows = parts.flatMap { $0.rows }
        let extras = trip.extras(in: section, spot: spot)
        let key = section.rawValue + (spot.map { "@\($0)" } ?? "")
        let open = Binding(get: { !closedSections.contains(key) },
                           set: { isOpen in
                               if isOpen {
                                   closedSections.remove(key)
                               } else {
                                   closedSections.insert(key)
                               }
                           })
        return Section {
            DisclosureGroup(isExpanded: open) {
                if let spot, section == .spot {
                    Button {
                        spotToEdit = SpotEdit(id: spot)
                    } label: {
                        Label("Rename, or main spot or found on the way", systemImage: "pencil")
                            .font(.subheadline)
                    }
                }
                ForEach(parts) { part in
                    sectionPart(part, showsTitle: parts.count > 1, trip: trip)
                }
                if !extras.isEmpty {
                    subheading("If it's there")
                    ForEach(extras) { row in
                        extraRow(row, trip: trip)
                    }
                }
                anotherButton(section, spot: spot, trip: trip)
            } label: {
                sectionLabel(section, title: title, rows: rows, spot: spot, trip: trip)
            }
            .tint(.orange)
        }
    }

    @ViewBuilder
    private func sectionPart(_ part: OutingPart, showsTitle: Bool, trip: Trip) -> some View {
        let picks = trip.creativePicks(from: creative.shots)
        ForEach(mounts(in: part.rows), id: \.self) { mount in
            subheading(showsTitle ? "\(part.title) · \(mount.title)" : mount.title)
            ForEach(part.rows.filter { $0.mount == mount }) { row in
                listRowButton(row, trip: trip)
                if let shots = picks[row.id], !shots.isEmpty {
                    creativeStrip(shots, row: row, trip: trip)
                }
            }
        }
    }


    private func sectionLabel(_ section: ListSection, title: String, rows: [ShotRow], spot: Int?,
                              trip: Trip) -> some View {
        let done = rows.filter { !trip.listTakes(of: $0).isEmpty }.count
        let target = rows.filter { !trip.listIsAway($0) }.count
        let minutes = trip.listMinutesLeft(rows)
        var line = section.line
        if let spot {
            let added = trip.spots ?? []
            let main = added.indices.contains(spot - 1) && added[spot - 1].main
            if section == .spot {
                line = main ? "Another main spot: the full list" : "Found on the way"
            } else if section == .travel {
                line = "Getting from the last spot to here"
            }
        } else if section == .spot, trip.category == .spot, !(trip.spots ?? []).isEmpty {
            line = "The main spot: " + trip.spotName(nil)
        }
        if target > 0 && minutes > 0 {
            line += " · about \(minutes) min"
        }
        return HStack(spacing: 12) {
            Image(systemName: section.symbol)
                .frame(width: 26)
                .foregroundStyle(Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if target > 0 {
                if done >= target {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                } else {
                    Text("\(done) of \(target)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }



    private func anotherButton(_ section: ListSection, spot: Int?, trip: Trip) -> some View {
        let filmed = trip.anotherTakes(in: section, spot: spot).count
        return Menu {
            Section("Film it like") {
                ForEach(section.anotherChoices) { shot in
                    Button(shot.title) {
                        var row = ShotRow(shot: shot, customLine: section.anotherLine)
                        row.stop = trip.category == .trip ? OutingKinds.journeyStop(section) : spot
                        row.section = section.rawValue
                        row.extra = true
                        card = row
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Color.orange)
                Text("Add another")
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


    private func addSpotSection(_ trip: Trip) -> some View {
        let added = trip.spots ?? []
        let canTakeOff = !added.isEmpty && !trip.clips.contains { $0.stop == added.count }
        return Section {
            Button {
                addingSpot = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add another spot")
                            .font(.headline)
                        Text("Found somewhere great on the way? Name it: it gets its own Travel and list.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .foregroundStyle(Color.primary)
            if canTakeOff, let last = added.last {
                Button(role: .destructive) {
                    store.removeLastSpot(tripID: tripID)
                } label: {
                    Text("Take off \(last.name)")
                }
            }
        }
    }


    private func creativeSection(_ trip: Trip) -> some View {
        let shots = OutingKinds.creative(for: trip.category ?? .spot)
        let key = "creative"
        let open = Binding(get: { !closedSections.contains(key) },
                           set: { isOpen in
                               if isOpen {
                                   closedSections.remove(key)
                               } else {
                                   closedSections.insert(key)
                               }
                           })
        return Section {
            DisclosureGroup(isExpanded: open) {
                ForEach(shots) { row in
                    extraRow(row, trip: trip)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .frame(width: 26)
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Creative shots")
                            .font(.headline)
                            .foregroundStyle(Color.primary)
                        Text("Whenever you want one. They don't count.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .tint(.orange)
        }
    }


    private func journeySection(_ trip: Trip) -> some View {
        let from = trip.journeyFrom ?? "Where from?"
        let to = trip.journeyTo ?? "where to?"
        return Section {
            Button {
                editingJourney = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: trip.journeyKind.symbol)
                        .font(.title3)
                        .frame(width: 26)
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(from) → \(to)")
                            .font(.headline)
                        Text(trip.journeyConditions.map { "\(trip.journeyKind.title) · \($0)" }
                             ?? "\(trip.journeyKind.title) · add the conditions, like foggy or night")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Change")
                        .font(.subheadline)
                        .foregroundStyle(Color.orange)
                }
                .padding(.vertical, 2)
            }
            .foregroundStyle(Color.primary)
        } footer: {
            Text("The conditions go with every clip, so a foggy night landing is always easy to find.")
        }
    }





    @ViewBuilder
    fileprivate func scoreSection(_ trip: Trip) -> some View {
        if trip.isScored {
            let verdict = trip.scoreFacts.verdict
            let given = trip.scoresLine
            let kind = (trip.outingKind?.title ?? trip.category?.title ?? "place").lowercased()
            Section {
                Button {
                    showScore = true
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(scoreHeadline(trip))
                                .font(.headline)
                            Text(given.isEmpty ? "Scored on what matters for a \(kind)" : given)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                            if !verdict.isEmpty {
                                Text("\u{201C}\(verdict)\u{201D}")
                                    .font(.subheadline.italic())
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } header: {
                Text("Score")
            } footer: {
                Text("For top-5 lists and posts: lists go by your score, or the estimate where you haven't given one.")
            }
        }
    }


    private func scoreHeadline(_ trip: Trip) -> String {
        let rating = trip.scoreFacts.rating
        let estimate = trip.scoreEstimate
        if let rating, let estimate {
            return "Your score \(TripFacts.score(rating)) · estimate \(Scores.text(estimate))"
        }
        if let rating {
            return "Your score \(TripFacts.score(rating))/10"
        }
        if let estimate {
            return "Estimate \(Scores.text(estimate))/10 · add your score"
        }
        return "Score it"
    }




    fileprivate func kindLine(_ trip: Trip) -> String {
        guard trip.category != .trip else {
            return "Journey · \(trip.journeyKind.title)"
        }
        var pieces: [String] = [trip.outingKind?.title ?? trip.category?.title ?? ""]
        if trip.category == .stay, let nights = trip.nights {
            pieces.append(nights == 1 ? "1 night" : "\(nights) nights")
        } else if let detail = trip.detail {
            pieces.append(detail)
        }
        return pieces.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func outingHeader(_ trip: Trip) -> some View {
        let done = trip.listDone
        let target = trip.listTarget
        let away = trip.listAwayCount
        let parent = trip.onTrip.flatMap { store.trip(id: $0) }
        return Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(kindLine(trip))
                    .font(.subheadline.weight(.semibold))
                if let parent {
                    Text("On your \(parent.place) trip")
                        .foregroundStyle(.secondary)
                }
                if trip.category != .trip, !trip.whereLine(day: 1).isEmpty {
                    Text(trip.whereLine(day: 1))
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text((trip.category == .trip ? "The journey: " : "") + "\(done) of \(target) shots")
                        .monospacedDigit()
                    Spacer()
                    if away > 0 {
                        Text("\(away) not today")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
                ProgressView(value: Double(min(done, target)), total: Double(max(target, 1)))
                    .tint(target > 0 && done >= target ? Color.green : Color.orange)
                if trip.category != .trip {
                    lightRow(trip)
                }
                outingStatusLines(trip)
            }
            .font(.subheadline)
            .padding(.vertical, 4)
        }
    }


    @ViewBuilder
    private func outingAlerts(_ trip: Trip) -> some View {
        let low = (store.minutesOfVideoLeft ?? 999) < 15
        if phoneWarning != nil || copyProgress != nil || trip.outingKind?.warning != nil || low {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    if low {
                        Label("Running low on space: copy a finished day to your SSD to free some up.",
                              systemImage: "externaldrive.badge.exclamationmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.red)
                    }
                    if let warning = phoneWarning {
                        Label(warning.text, systemImage: warning.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(warning.critical ? Color.red : Color.orange)
                    }
                    if let copyProgress {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(copyProgress)
                        }
                    }
                    if trip.category != .trip, let safety = trip.outingKind?.warning {
                        Label(safety, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.orange)
                    }
                }
                .font(.subheadline)
                .padding(.vertical, 2)
            }
        }
    }


    private func journeyPhotosSection(_ trip: Trip) -> some View {
        Section {
            PhotosPicker(selection: $pickedItems, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) {
                photosLabel("Add from Photos", "Shots from elsewhere, the route map, boarding passes")
            }
            .disabled(exporting)
        }
    }


    @ViewBuilder
    private func outingStatusLines(_ trip: Trip) -> some View {
        if store.spaceLeftText != nil {
            spaceLine()
        }
        if let warning = phoneWarning {
            Label(warning.text, systemImage: warning.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(warning.critical ? Color.red : Color.orange)
                .padding(.top, 2)
        }
        if let copyProgress {
            HStack(spacing: 12) {
                ProgressView()
                Text(copyProgress)
            }
            .padding(.top, 2)
        }
        if let safety = trip.outingKind?.warning {
            Label(safety, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.orange)
                .padding(.top, 2)
        }
        if trip.clips.isEmpty {
            Label("Before your first shot, wipe your lens. A smudge softens every shot.", systemImage: "sparkles")
                .padding(.top, 2)
        }
    }




    private func mounts(in rows: [ShotRow]) -> [Mount] {
        var result: [Mount] = []
        for row in rows where !result.contains(row.mount) {
            result.append(row.mount)
        }
        return result
    }


    private func partHeader(_ part: OutingPart, trip: Trip) -> String {
        let counting = part.rows.filter { !trip.listIsAway($0) }.count
        let minutes = trip.listMinutesLeft(part.rows)
        let shots = counting == 1 ? "1 shot" : "\(counting) shots"
        return [part.title, shots, minutes == 0 ? "all done" : "about \(minutes) min"].joined(separator: " · ")
    }

    private func partSection(_ part: OutingPart, trip: Trip) -> some View {
        let picks = trip.creativePicks(from: creative.shots)
        return Section {
            ForEach(mounts(in: part.rows), id: \.self) { mount in
                Text(mount.title.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 2, trailing: 16))
                ForEach(part.rows.filter { $0.mount == mount }) { row in
                    listRowButton(row, trip: trip)
                    if let shots = picks[row.id], !shots.isEmpty {
                        creativeStrip(shots, row: row, trip: trip)
                    }
                }
            }
        } header: {
            Text(partHeader(part, trip: trip))
        }
    }


    private func creativeStrip(_ shots: [CreativeShot], row: ShotRow, trip: Trip) -> some View {
        CreativeStrip(shots: shots, filmed: Set(trip.clips.compactMap(\.creative)),
                      open: Binding(get: { !creativeClosed.contains(row.id) },
                                    set: { isOpen in
                                        if isOpen {
                                            creativeClosed.remove(row.id)
                                        } else {
                                            creativeClosed.insert(row.id)
                                        }
                                    }),
                      onPick: { shot in
                          var creativeRow = row
                          creativeRow.creative = shot.id
                          card = creativeRow
                      },
                      onOwn: { card = row })
            .listRowSeparator(.hidden, edges: .top)
    }

    private func listRowButton(_ row: ShotRow, trip: Trip) -> some View {
        let status = trip.listStatus(of: row)
        let away = status == RowStatus.notToday
        let canSwipe = !away && trip.listTakes(of: row).isEmpty
        return Button {
            card = row
        } label: {
            ShotRowLabel(title: row.title, line: row.line, status: status)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if away {
                Button {
                    store.setNotToday(row.key, away: false, day: 1, tripID: tripID)
                } label: {
                    Label("Back on", systemImage: "arrow.uturn.backward")
                }
                .tint(.orange)
            } else if canSwipe {
                Button {
                    store.setNotToday(row.key, away: true, day: 1, tripID: tripID)
                } label: {
                    Label("Not today", systemImage: "moon.zzz.fill")
                }
                .tint(.gray)
            }
        }
    }


    private func notes(_ trip: Trip) -> String {
        var lines: [String] = []
        if let hint = trip.outingKind?.hint {
            lines.append(hint)
        }
        if let note = trip.outingKind?.note {
            lines.append(note)
        }
        if trip.category == .spot {
            lines.append("Near sunrise or sunset, SILHOUETTE is in Creative shots.")
        }
        if trip.category == .trip {
            lines.append("Every clip here is tagged with how you went, like plane.")
        }
        lines.append("Swipe a shot left for Not today when it can't be done here. It stops counting. Add another films "
            + "anything that fits a section, above the list.")
        return lines.joined(separator: " ")
    }

    private func notesSection(_ trip: Trip) -> some View {
        Section {
        } footer: {
            Text(notes(trip))
        }
    }


    @ViewBuilder
    private func addMoreSection(_ trip: Trip) -> some View {
        if let more = trip.outingKind?.addMore {
            let added = trip.addedStops ?? 0
            let canTakeOff = added > 0 && !trip.clips.contains { $0.stop == added }
            Section {
                Button {
                    store.addStop(tripID: tripID)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(more.title)
                                .font(.headline)
                            Text(more.line)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .foregroundStyle(Color.primary)
                if canTakeOff {
                    Button(role: .destructive) {
                        store.removeLastStop(tripID: tripID)
                    } label: {
                        Text("Take off \(more.partTitle) \(added + 1)")
                    }
                }
            } footer: {
                Text(notes(trip))
            }
        } else {
            notesSection(trip)
        }
    }


    private func moreShotsSection(_ trip: Trip) -> some View {
        let extras = trip.outingKind?.extras ?? []
        let creative = OutingKinds.creative(for: trip.category ?? .spot)
        return Section {
            DisclosureGroup(isExpanded: $moreShotsOpen) {
                if !extras.isEmpty {
                    Text("IF IT'S THERE")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(extras) { row in
                        extraRow(row, trip: trip)
                    }
                }
                if !creative.isEmpty {
                    Text("CREATIVE")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(creative) { row in
                        extraRow(row, trip: trip)
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("More shots")
                        .font(.headline)
                    Text(extras.isEmpty ? "Creative ones, whenever you want one. They don't count."
                         : "Worth having if they're there, and creative ones. They don't count.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            .tint(.orange)
        }
    }

    @ViewBuilder
    private func extraRow(_ row: ShotRow, trip: Trip) -> some View {
        let filmed = trip.listTakes(of: row).count
        let label = ShotRowLabel(title: row.title, line: row.line, status: filmed > 0 ? RowStatus.filmed(filmed) : nil,
                                 mount: row.mount.title)
        if row.shot == .matchCut {

            Menu {
                Section("Which move?") {
                    ForEach(MatchMove.allCases) { move in
                        Button {
                            card = ShotRow(shot: .matchCut, variant: move.rawValue)
                        } label: {
                            Text(moveTitle(move))
                        }
                    }
                }
            } label: {
                label
            }
        } else {
            Button {
                card = row
            } label: {
                label
            }
        }
    }


    private func moveTitle(_ move: MatchMove) -> String {
        let places = move.places(in: store.trips)
        guard places > 0 else { return move.title }
        return move.title + " · filmed at \(places) \(places == 1 ? "place" : "places")"
    }




    private func ideasHereSection(_ trip: Trip) -> some View {
        var seen: Set<UUID> = []
        var ideaIDs: [UUID] = []
        for clip in trip.clips.sorted(by: { $0.recordedAt < $1.recordedAt }) {
            if let idea = clip.idea, !seen.contains(idea) {
                seen.insert(idea)
                ideaIDs.append(idea)
            }
        }
        let ideas = ideaIDs.compactMap { store.trip(id: $0) }
        let noun = trip.category?.title.lowercased() ?? "spot"
        return Section {
            ForEach(ideas) { idea in
                NavigationLink {
                    IdeaView(ideaID: idea.id, filmAt: tripID)
                } label: {
                    let beats = idea.beats?.count ?? 0
                    ShotRowLabel(title: idea.place, line: "\(store.beatsFilmed(idea)) of \(beats) shots filmed",
                                 status: store.isFilmed(idea) ? RowStatus.filmed(beats) : nil)
                }
            }
            Button {
                pickingIdea = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Film one of your ideas here")
                            .font(.headline)
                        Text("A skit, a scene or a piece you planned")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .foregroundStyle(Color.primary)
        } header: {
            Text("Your ideas")
        } footer: {
            Text("Its clips stay with this \(noun), and never count towards its list.")
        }
    }




    private func outingHomeSection(_ trip: Trip) -> some View {
        let category = trip.category ?? .spot
        return Section {
            homeRow(ShotRow(shot: .talk, variant: 0), trip: trip, line: talkLine(category))
            homeRow(ShotRow(shot: .voiceover), trip: trip, line: voiceoverLine(category))
            outingFactsRow(trip)
            outingCostsRow(trip)
            PhotosPicker(selection: $pickedItems, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) {
                photosLabel("Add from Photos",
                            category == .trip ? "The route map, bookings, boarding passes"
                                : "Clips, photos and screenshots from elsewhere")
            }
            .disabled(exporting)
            if trip.outingKind?.hasTheirFootage == true {
                PhotosPicker(selection: $theirItems, matching: .any(of: [.videos, .images]), preferredItemEncoding: .current) {
                    photosLabel("Their photos and video", "Bought the package? Add it, marked as theirs")
                }
                .disabled(exporting)
            }
        } header: {
            Text("At home · for after")
        } footer: {
            Text("Nothing here has you talking on the spot: TALK and VOICEOVER read from a script written from the facts. "
                + "None of it counts towards the list.")
        }
    }

    private func photosLabel(_ title: String, _ line: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .foregroundStyle(Color.orange)
        }
        .foregroundStyle(Color.primary)
    }

    private func talkLine(_ category: OutingCategory) -> String {
        switch category {
        case .experience: return "Your verdict, read to camera from the facts"
        case .stay: return "Your honest review, read to camera from the facts"
        case .trip: return "The trip's story, read to camera"
        case .spot, .idea: return "Your script, read to camera, written from the facts"
        }
    }

    private func voiceoverLine(_ category: OutingCategory) -> String {
        switch category {
        case .experience: return "What it's like, read over the footage"
        case .stay: return "The tour, read over the footage"
        case .trip: return "The itinerary, read over the footage"
        case .spot, .idea: return "The same script, read over the footage"
        }
    }

    private func homeRow(_ row: ShotRow, trip: Trip, line: String) -> some View {
        let hasScript = trip.script(for: row.shot) != nil
        let shown = hasScript ? line
            : (row.shot == .talk ? "Add your script, then read it to camera" : "Add your script, then read it over the footage")
        return Button {
            card = row
        } label: {
            ShotRowLabel(title: row.title, line: shown, status: homeStatus(row, trip: trip))
        }
    }

    private func outingFactsRow(_ trip: Trip) -> some View {
        let facts = trip.dayFacts(1)
        let summary = facts?.summary ?? ""
        let category = trip.category ?? .spot
        let hint: String
        switch category {
        case .experience: hint = "Price, how long, booking, limits, what to wear, worth it"
        case .stay: hint = "Price a night, booking, what's included, worth it"
        case .trip: hint = "How long, the route, bookings and tips"
        case .spot, .idea: hint = "Distance, time, parking, cost, your score"
        }
        return Button {
            showFacts = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.factsTitle)
                        .font(.headline)
                    Text(summary.isEmpty ? hint : summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if facts != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.green)
                }
            }
        }
        .foregroundStyle(Color.primary)
    }


    private func outingCostsRow(_ trip: Trip) -> some View {
        var costs = trip.dayFacts(1)?.costs ?? []
        if trip.category == .trip {
            costs += store.outings(on: trip.id).filter { $0.currency == trip.currency }.flatMap { $0.allCosts }
        }
        let empty = trip.category == .trip ? "Flights and the car, plus every spot, experience and stay"
            : "Add what you pay for as you go, for price lists and cost guides"
        return Button {
            showCosts = true
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(trip.category == .trip ? "Trip costs" : "Costs")
                        .font(.headline)
                    Text(costs.isEmpty ? empty : "Spent " + trip.totalLine(costs))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Color.orange)
            }
        }
        .foregroundStyle(Color.primary)
    }




    private func tripMembersSection(_ trip: Trip) -> some View {
        let members = store.outings(on: trip.id)
        return Section {
            if members.isEmpty {
                Text("Nothing yet. Start a spot, an experience or a stay from the home page and it's tagged with this trip.")
                    .foregroundStyle(.secondary)
            }
            ForEach(members) { member in
                NavigationLink(value: member.id) {
                    OutingRow(trip: member, showsDay: true, tripStart: trip.createdAt)
                }
            }
        } header: {
            Text("On this trip")
        } footer: {
            Text("Each keeps its own list and folder. None of their shots count towards the trip.")
        }
    }

    @ViewBuilder
    private func endTripSection(_ trip: Trip) -> some View {
        Section {
            if trip.isOn {
                Button(role: .destructive) {
                    confirmingEnd = true
                } label: {
                    Text("End trip")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
            } else {
                Button {
                    store.resumeTrip(trip.id)
                } label: {
                    Text("Start it again")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
            }
        } footer: {
            Text(trip.isOn ? "Ending it stops the tagging. Nothing moves."
                 : "Starting it again tags what you start from now on, and ends any other trip that's on.")
        }
    }


    @ViewBuilder
    private func checkLabel(_ title: String, on: Bool) -> some View {
        if on {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }


    fileprivate func outingMenu(_ trip: Trip) -> some View {
        Menu {
            if trip.isMasterSpot {

                Section("Who's here") {
                    Button {
                        store.update(tripID) { $0.couple = nil }
                    } label: {
                        checkLabel("Just me", on: !trip.isCouple)
                    }
                    Button {
                        store.update(tripID) { $0.couple = true }
                    } label: {
                        checkLabel("Two of us", on: trip.isCouple)
                    }
                }
                Section("The places") {
                    ForEach(trip.placeNumbers, id: \.self) { place in
                        Button {
                            placeEdit = PlaceEdit(number: place, adding: false)
                        } label: {
                            Label(trip.spotName(place) + (trip.isQuickStop(place) ? " · quick stop" : " · main spot"),
                                  systemImage: "pencil")
                        }
                    }
                }
            }
            if let kind = trip.outingKind {
                Button {
                    showKindPicker = true
                } label: {
                    Label("Kind: \(kind.title)", systemImage: kind.symbol)
                }
            }
            if trip.category != .trip {

                Picker(selection: Binding(get: { trip.creativeChoice },
                                          set: { store.setCreativeAmount($0, tripID: tripID) })) {
                    ForEach(CreativeAmount.allCases) { amount in
                        Text(amount.title).tag(amount)
                    }
                } label: {
                    Label("Creative shots: \(trip.creativeChoice.title)", systemImage: "sparkles")
                }
                .pickerStyle(.menu)
                if !(trip.creativeSkipped ?? []).isEmpty {
                    Button {
                        for id in trip.creativeSkipped ?? [] {
                            store.setCreativeSkipped(id, skipped: false, tripID: tripID)
                        }
                    } label: {
                        Label("Bring back the creative shots you set aside", systemImage: "arrow.uturn.backward")
                    }
                }
                Button {
                    townDraft = trip.town(onDay: 1) ?? ""
                    editingTown = true
                } label: {
                    Label(trip.town(onDay: 1).map { "City or town: \($0)" } ?? "Add the city or town",
                          systemImage: "building.2.fill")
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }
}


struct KindPickerSheet: View {
    let tripID: UUID

    @EnvironmentObject var store: TripStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let trip = store.trip(id: tripID), let category = trip.category {
                    Section {
                        ForEach(OutingKinds.kinds(in: category)) { kind in
                            Button {
                                store.setKind(kind.id, tripID: tripID)
                                dismiss()
                            } label: {
                                KindRow(kind: kind, selected: kind.id == trip.kind)
                            }
                        }
                    } footer: {
                        Text("Takes you've filmed keep counting wherever their shot is on the new list.")
                    }
                }
            }
            .navigationTitle("What kind?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}


struct KindRow: View {
    let kind: OutingKind
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind.symbol)
                .frame(width: 28)
                .foregroundStyle(Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                    .font(.headline)
                Text(kind.line)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if kind.count > 0 {
                Text("\(kind.count) shots")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? Color.orange : Color.secondary)
        }
        .contentShape(Rectangle())
        .foregroundStyle(Color.primary)
    }
}
