import Foundation





enum TimingStore {


    private static let renewed: [ShotType: String] = [.clone: ".1.24"]


    private static func shotKey(_ shot: ShotType, plan: ShotPlan) -> String {
        let base = "timing.\(shot.rawValue).\(plan.isInShot ? "inShot" : "inHand")" + (renewed[shot] ?? "")
        guard !shot.variants.isEmpty, let version = plan.variantName else { return base }
        return base + "." + version
    }


    private static func key(_ shot: ShotType, plan: ShotPlan) -> String {
        let base = shotKey(shot, plan: plan)
        guard shot.variants.isEmpty, let role = plan.role else { return base }
        return base + ".role." + role.id
    }




    static func load(_ shot: ShotType, plan: ShotPlan, catalogue: String? = nil) -> ShotTiming {
        if let catalogue {
            if let data = UserDefaults.standard.data(forKey: "timing.catalogue.\(catalogue)"),
               let saved = try? JSONDecoder().decode(ShotTiming.self, from: data) {
                return saved
            }
            return plan.defaultTiming
        }
        for candidate in [key(shot, plan: plan), shotKey(shot, plan: plan)] {
            if let data = UserDefaults.standard.data(forKey: candidate),
               let saved = try? JSONDecoder().decode(ShotTiming.self, from: data) {
                return saved
            }
        }
        return plan.defaultTiming
    }

    static func save(_ timing: ShotTiming, shot: ShotType, plan: ShotPlan, catalogue: String? = nil) {
        if let data = try? JSONEncoder().encode(timing) {
            let name = catalogue.map { "timing.catalogue.\($0)" } ?? key(shot, plan: plan)
            UserDefaults.standard.set(data, forKey: name)
        }
    }
}
