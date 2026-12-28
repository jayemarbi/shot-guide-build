import Foundation


struct GuideSub: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
}


struct GuideSlot: Decodable, Hashable {

    let sub: String?

    let level: String

    let priority: Int

    let when: String
    let covers: String
    let shots: [String]
}


struct GuideContext: Decodable, Identifiable, Hashable {
    let id: String
    let name: String

    let catalogueContext: String
    let subs: [GuideSub]
    let slots: [GuideSlot]

    enum CodingKeys: String, CodingKey {
        case id, name, subs, slots
        case catalogueContext = "catalogue_context"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        catalogueContext = c.soft(.catalogueContext, "")
        subs = try c.decodeIfPresent([GuideSub].self, forKey: .subs) ?? []
        slots = try c.decodeIfPresent([GuideSlot].self, forKey: .slots) ?? []
    }
}


struct ShootGuides: Decodable {
    let contexts: [GuideContext]

    static let empty = ShootGuides(contexts: [])
}
