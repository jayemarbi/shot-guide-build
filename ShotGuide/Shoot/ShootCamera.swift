import SwiftUI


struct FilmRequest: Identifiable, Equatable {
    var id = UUID()
    var tripID: UUID

    var item: ShootItem? = nil

    var ref: String? = nil
    var quick = false
}



struct FilmOverride: Equatable {
    var title: String
    var native = false
    var shot: ShotType = .bRoll
    var role: String? = nil
    var variant: Int? = nil
    var lens: LensChoice = .wide
    var fps = 30
    var mount: Mount = .handheld
    var filming: Filming = .portrait
    var length: Double = 20
    var stopsByItself = false

    var before = ""

    var timingID: String? = nil

    var catalogID: String? = nil
    var variation: String? = nil
    var level: String? = nil
    var planItem: String? = nil
    var scriptID: String? = nil
    var place: String? = nil
    var quick = false

    var youInIt = false

    var said = ""

    private static let withoutYou: Set<String> = [
        "SC-003", "SC-016", "SC-017", "SC-019", "SC-020", "SC-027", "SC-030", "SC-034", "SC-039", "SC-043", "SC-047",
        "SC-065", "SC-066", "SC-084", "SC-085"
    ]



    private static let plain: Set<ShotType> = [
        .wide, .walkaway, .moment, .detail, .food, .talk, .pov, .bRoll, .reaction, .ambient, .sounds, .follow, .orbit,
        .wildlife, .onTheWay, .gearUp, .slomo, .tele, .silhouette, .reflection
    ]


    static var quickCapture: FilmOverride {
        FilmOverride(title: "Quick capture", shot: .bRoll, fps: 30, filming: .either, timingID: "quick", quick: true)
    }


    static func make(_ resolved: ResolvedShot?, item: ShootItem?, plan: ShootPlan?) -> FilmOverride {
        let film = resolved?.shot.film
        var out = FilmOverride(title: item?.title ?? resolved?.name ?? "Your shot")
        out.catalogID = resolved?.shot.id
        out.variation = resolved?.variation?.key
        out.level = item?.level
        out.planItem = item?.id
        out.scriptID = item?.script
        out.timingID = resolved?.ref ?? "custom"
        out.place = plan?.places.first { $0.id == (item?.location ?? plan?.currentPlace ?? "") }?.name

        let setup = item?.setup ?? film?.mount ?? "handheld"
        out.mount = Mount(setup: film?.mount == "mounted" ? "mounted" : setup)
        out.lens = LensChoice(rawValue: film?.lens ?? "wide") ?? .wide
        out.fps = film?.fps ?? 30
        out.length = item?.recordS ?? film?.lengthS ?? 20

        out.native = film?.native == true && resolved?.variation == nil

        if out.native && out.mount == .tripod && film?.mount != "tripod" {
            out.native = false
        }
        out.youInIt = out.mount == .tripod && !withoutYou.contains(out.catalogID ?? "")
        out.stopsByItself = film?.stopByItself == true

        let wanted = ShotType(rawValue: film?.shot ?? "")
        if out.native, let wanted {
            out.shot = wanted
            out.role = film?.role
            out.variant = film?.variant.flatMap { wanted.variants.firstIndex(of: $0) }
        } else {
            out.native = false
            if let wanted, plain.contains(wanted) {
                out.shot = wanted
            } else {
                out.shot = out.mount == .tripod ? .moment : .bRoll
            }

            out.variant = out.shot == .talk ? out.shot.variants.firstIndex(of: "One line") : nil
        }

        switch item?.orientation {
        case "landscape": out.filming = .landscape
        case "either": out.filming = .either
        case "portrait": out.filming = .portrait
        default: out.filming = resolved?.shot.landscapeOption == true ? .either : .portrait
        }

        var words: [String] = []
        if let id = item?.script, let script = plan?.scripts.first(where: { $0.id == id }), script.kind != "voiceover" {
            words.append("\u{201C}\(script.text)\u{201D}")
        }
        if let instructions = item?.instructions, !instructions.isEmpty {
            words.append(instructions)
        }
        if let note = item?.note, !note.isEmpty {
            words.append(note)
        }
        out.said = sentences(words)
        out.before = sentences(words + (resolved?.steps ?? []))
        return out
    }

    private static func sentences(_ lines: [String]) -> String {
        lines.map { line in
            guard let last = line.last else { return "" }
            return ".!?\u{201D}".contains(last) ? line : line + "."
        }.joined(separator: "\n")
    }


    func apply(to plan: inout ShotPlan) {
        plan.filming = filming
        guard !native else {
            if !said.isEmpty {
                plan.before = plan.before.isEmpty ? said : said + "\n" + plan.before
            }
            return
        }
        plan.group = youInIt ? .inShot : .inHand
        plan.lens = lens
        plan.fps = fps
        plan.mount = mount
        plan.timelapseInterval = nil
        plan.zoomRamp = nil
        plan.steps = []
        plan.overlay = nil
        plan.placement = nil
        plan.role = nil
        plan.exposure = shot == .silhouette ? .silhouette : .auto
        plan.countdown = 5
        plan.manualLength = length
        plan.autoStop = stopsByItself ? length : nil
        plan.before = before
    }
}

extension Mount {

    init(setup: String) {
        switch setup {
        case "tripod": self = .tripod
        case "gimbal": self = .gimbal
        case "mounted": self = .mounted
        default: self = .handheld
        }
    }
}


struct FilmRequestScreen: View {
    let request: FilmRequest
    @EnvironmentObject var store: TripStore
    @EnvironmentObject var packs: PackStore

    private var film: FilmOverride {
        guard !request.quick else {
            var quick = FilmOverride.quickCapture
            let trip = store.trip(id: request.tripID)
            if let plan = trip?.shoot, let id = plan.currentPlace {
                quick.place = plan.places.first { $0.id == id }?.name
            }
            if let trip {
                quick.before = "Saving to \(trip.place)."
            }
            return quick
        }
        let plan = store.trip(id: request.tripID)?.shoot
        let ref = request.item?.ref ?? request.ref
        return FilmOverride.make(ref.flatMap { packs.catalogue.resolve($0) }, item: request.item, plan: plan)
    }

    var body: some View {
        let film = self.film
        ShotCameraView(tripID: request.tripID, shot: film.shot, day: store.trip(id: request.tripID)?.lastDayNumber ?? 1,
                       fixedVariant: film.variant, role: film.native ? film.role : nil, extra: request.quick,
                       shotLine: request.quick ? "GRAB" : request.item?.line, film: film)
    }
}
