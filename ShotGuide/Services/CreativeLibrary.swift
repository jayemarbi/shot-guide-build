import Foundation
import UIKit



final class CreativeLibrary: ObservableObject {
    static let shared = CreativeLibrary()


    @Published private(set) var shots: [CreativeShot] = []
    @Published private(set) var made: Date? = nil

    let folder: URL
    private var stills: [String: UIImage] = [:]


    static let driveFolder = "_Studio/creative-shots"

    private init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("Creative shots", isDirectory: true)
        load()
    }

    func shot(_ id: String?) -> CreativeShot? {
        guard let id else { return nil }
        return shots.first { $0.id == id }
    }

    func still(for shot: CreativeShot) -> UIImage? {
        if let image = stills[shot.id] {
            return image
        }
        let name = (shot.still as NSString).lastPathComponent
        guard let url = Bundle.main.url(forResource: name, withExtension: nil),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        stills[shot.id] = image
        return image
    }





    func personSpot(for shot: CreativeShot) -> (x: Double, feet: Double, height: Double)? {
        guard let spot = shot.spot else { return nil }
        return (x: spot.x, feet: spot.feet, height: spot.height)
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func load() {
        guard let url = Bundle.main.url(forResource: "creative-pack", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pack = try? Self.decoder.decode(CreativePack.self, from: data) else {
            shots = []
            made = nil
            return
        }
        shots = pack.shots.sorted { ($0.saved ?? .distantPast) > ($1.saved ?? .distantPast) }
        made = pack.made
        stills = [:]
    }


    struct Update {
        let total: Int
        let new: Int
    }
}
