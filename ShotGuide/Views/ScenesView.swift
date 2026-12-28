import SwiftUI
import UIKit




struct ScenesView: View {
    @ObservedObject private var creative = CreativeLibrary.shared
    @State private var open: Set<SceneGroup> = []

    private let scenes = SceneBook.all

    var body: some View {
        List {
            ForEach(SceneGroup.allCases) { group in
                let items = scenes.filter { $0.group == group }
                let count = items.count + (group == .creative ? creative.shots.count : 0)
                if count > 0 {
                    Section {
                        DisclosureGroup(isExpanded: binding(group)) {
                            if group == .creative {
                                ForEach(creative.shots) { shot in
                                    NavigationLink {
                                        CreativeShotDetail(shot: shot)
                                    } label: {
                                        creativeRow(shot)
                                    }
                                }
                            }
                            ForEach(items) { scene in
                                NavigationLink {
                                    SceneDetail(scene: scene)
                                } label: {
                                    sceneRow(scene)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: group.symbol)
                                    .frame(width: 28)
                                    .foregroundStyle(Color.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.title)
                                        .font(.headline)
                                    Text(group.line)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(count)")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .navigationTitle("Scenes")
    }

    private func binding(_ group: SceneGroup) -> Binding<Bool> {
        Binding(get: { open.contains(group) },
                set: { isOpen in
                    if isOpen {
                        open.insert(group)
                    } else {
                        open.remove(group)
                    }
                })
    }

    private func creativeRow(_ shot: CreativeShot) -> some View {
        HStack(spacing: 12) {
            CreativeStill(shot: shot)
                .frame(width: 40, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(shot.title)
                    .font(.subheadline.weight(.semibold))
                Text(shot.what)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private func sceneRow(_ scene: ShotScene) -> some View {
        HStack(spacing: 12) {
            SceneStill(scene: scene)
                .frame(width: 40, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(scene.row.title)
                    .font(.subheadline.weight(.semibold))
                Text(scene.captures)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}


enum SceneGroup: String, CaseIterable, Identifiable {
    case creative
    case travel
    case spot
    case bRoll
    case sounds
    case journey
    case home

    var id: String { rawValue }

    var title: String {
        switch self {
        case .creative: return "Creative"
        case .travel: return "Travel"
        case .spot: return "At the spot"
        case .bRoll: return "B-roll"
        case .sounds: return "Sounds"
        case .journey: return "Journeys"
        case .home: return "At home and talking"
        }
    }

    var line: String {
        switch self {
        case .creative: return "From the reels you send, and the app's own tricks"
        case .travel: return "Getting there: the trail, the drive, the signs"
        case .spot: return "The place, and you in it"
        case .bRoll: return "Little moments for between the big shots"
        case .sounds: return "Sound on its own"
        case .journey: return "Planes, trains, boats and long drives"
        case .home: return "Filmed before or after the day"
        }
    }

    var symbol: String {
        switch self {
        case .creative: return "sparkles"
        case .travel: return ListSection.travel.symbol
        case .spot: return ListSection.spot.symbol
        case .bRoll: return ListSection.bRoll.symbol
        case .sounds: return ListSection.sounds.symbol
        case .journey: return OutingCategory.trip.symbol
        case .home: return "house.fill"
        }
    }
}


struct ShotScene: Identifiable, Hashable {
    let id: String
    let row: ShotRow
    let group: SceneGroup

    var suits: [String]

    var lines: [String]

    let type: TripType


    var captures: String {
        if let purpose = row.roleInfo?.purpose {
            return purpose
        }
        if row.shot.rolesAreVariants, let variant = row.variant, row.shot.roles.indices.contains(variant) {
            return row.shot.roles[variant].purpose
        }
        return row.shot.summary
    }


    var stillName: String {
        "scene-" + row.plainID.replacingOccurrences(of: ".", with: "-").replacingOccurrences(of: "~", with: "-")
    }
}


enum SceneBook {
    static let all: [ShotScene] = build()

    private static func build() -> [ShotScene] {
        var scenes: [ShotScene] = []
        var index: [String: Int] = [:]

        func add(_ row: ShotRow, section: ListSection?, kind: String, type: TripType, line: String?) {
            var plain = row
            plain.customLine = nil
            plain.stop = nil
            plain.idea = nil
            plain.beat = nil
            plain.creative = nil
            plain.section = nil
            plain.extra = nil
            plain.name = nil
            plain.mountOverride = nil
            let key = plain.plainID
            if let at = index[key] {
                if !scenes[at].suits.contains(kind) {
                    scenes[at].suits.append(kind)
                }
                if let line, !line.isEmpty, !scenes[at].lines.contains(line) {
                    scenes[at].lines.append(line)
                }
                return
            }
            index[key] = scenes.count
            scenes.append(ShotScene(id: key, row: plain, group: group(of: row.shot, section: section), suits: [kind],
                                lines: line.map { [$0] } ?? [], type: type))
        }

        for kind in OutingKinds.spots + OutingKinds.experiences + OutingKinds.stays {
            for part in kind.parts {
                for row in part.rows {
                    add(row, section: OutingKinds.section(of: row, inPart: part.title), kind: kind.title,
                        type: kind.tripType, line: row.customLine)
                }
            }
            for row in kind.addMore?.rows ?? [] {
                add(row, section: .spot, kind: kind.title, type: kind.tripType, line: row.customLine)
            }
            for row in kind.extras {
                add(row, section: OutingKinds.section(ofExtra: row), kind: kind.title, type: kind.tripType,
                    line: row.customLine)
            }
        }
        for row in OutingKinds.roadShots {
            add(row, section: .travel, kind: "Road trips", type: .road, line: row.customLine)
        }
        for row in OutingKinds.foundSpotRows {
            add(row, section: .spot, kind: "Spots found on the way", type: .mountain, line: row.customLine)
        }
        for mode in JourneyMode.allCases {
            for part in OutingKinds.journey(mode, from: "", to: "") {
                for row in part.rows {
                    add(row, section: .departure, kind: "Journey · " + mode.title, type: .road, line: nil)
                }
            }
        }

        for shot in ShotType.allCases where !scenes.contains(where: { $0.row.shot == shot }) {
            add(ShotRow(shot: shot), section: nil, kind: "Anywhere", type: .mountain, line: nil)
        }
        return scenes
    }

    private static func group(of shot: ShotType, section: ListSection?) -> SceneGroup {
        if shot.isCreative {
            return .creative
        }
        if shot.isAtHome {
            return .home
        }
        switch section {
        case .travel: return .travel
        case .bRoll: return .bRoll
        case .sounds: return .sounds
        case .departure, .between, .arrival, .beforeYouLeave, .headingHome: return .journey
        case .spot, nil: return .spot
        }
    }
}


struct SceneStill: View {
    let scene: ShotScene

    var body: some View {
        if let url = Bundle.main.url(forResource: scene.stillName, withExtension: "jpg"),
           let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(Color.secondary.opacity(0.15))
                .overlay(Image(systemName: scene.row.inShot ? "person.fill" : "camera.fill").foregroundStyle(.secondary))
        }
    }
}


struct SceneDetail: View {
    let scene: ShotScene

    private var shot: ShotType { scene.row.shot }


    private var way: GuideWay? {
        let ways = GuideWay.ways(for: ShotSlot(shot: shot, half: scene.row.half), type: scene.type)
        if let role = scene.row.role, let found = ways.first(where: { $0.id == role }) {
            return found
        }
        if let variant = scene.row.variant, let found = ways.first(where: { $0.id == "version-\(variant)" }) {
            return found
        }
        return ways.first
    }

    private var hasStill: Bool {
        Bundle.main.url(forResource: scene.stillName, withExtension: "jpg") != nil
    }

    var body: some View {
        List {
            Section {
                if hasStill {
                    SceneStill(scene: scene)
                        .aspectRatio(9 / 16, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(Color.clear)
                } else {
                    Label("No reference yet. One of your own clips goes here once you've filmed it.",
                          systemImage: "photo")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Reference")
            }
            Section("What it captures") {
                Text(scene.captures)
                if !scene.lines.isEmpty {
                    ForEach(scene.lines.prefix(6), id: \.self) { line in
                        Text("“" + line + "”")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section("How to film it") {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.orange)
                            .frame(width: 18)
                        Text(step)
                    }
                }
            }
            if let edit = editLine {
                Section("What the edit makes of it") {
                    Text(edit)
                }
            }
            Section {
                LabeledContent("Shot", value: shot.title)
                LabeledContent("On", value: scene.row.mount.title)
                LabeledContent("You", value: scene.row.inShot ? "In it" : "Behind the phone")
                LabeledContent("Suits", value: scene.suits.joined(separator: ", "))
            } header: {
                Text("Type of shot")
            }
        }
        .navigationTitle(scene.row.title)
        .navigationBarTitleDisplayMode(.inline)
    }


    private var steps: [String] {
        var steps: [String] = []
        if let way {
            steps += way.settings(for: shot).map { "Settings: " + $0 }
            if let before = way.before {
                steps.append(before)
            }
            if let placement = way.placement {
                steps.append("Where you stand: " + placement)
            }
        }
        steps += shot.tips
        return steps.isEmpty ? ["The camera sets it up for you."] : steps
    }


    private var editLine: String? {
        guard shot.isCreative, let way, let purpose = way.purpose, purpose != scene.captures else { return nil }
        return purpose
    }
}
