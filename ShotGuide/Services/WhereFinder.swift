import CoreLocation
import Foundation



@MainActor
final class WhereFinder: ObservableObject {
    struct Place: Codable, Equatable {
        var latitude: Double
        var longitude: Double
        var town: String
        var state: String
        var countryCode: String

        var continent: String { GeoData.continent(for: countryCode) }
    }

    private static let key = "lastPlaceNames"
    @Published private(set) var last: Place?
    private var looking = false
    private let geocoder = CLGeocoder()

    init() {
        last = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    }


    func names(near location: CLLocation?) -> Place? {
        guard let last, let location else { return nil }
        let there = CLLocation(latitude: last.latitude, longitude: last.longitude)
        return location.distance(from: there) < 15_000 ? last : nil
    }


    func update(_ location: CLLocation?) {
        guard let location, !looking else { return }
        if let last, location.distance(from: CLLocation(latitude: last.latitude, longitude: last.longitude)) < 5_000 {
            return
        }
        looking = true
        geocoder.reverseGeocodeLocation(location) { [weak self] marks, _ in
            let found = marks?.first.map { PinnedPlace.from($0, at: location.coordinate) }
            Task { @MainActor in
                guard let self else { return }
                self.looking = false
                guard let found, !found.countryCode.isEmpty else { return }
                let place = Place(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                  town: found.town, state: found.stateName, countryCode: found.countryCode)
                self.last = place
                if let data = try? JSONEncoder().encode(place) {
                    UserDefaults.standard.set(data, forKey: Self.key)
                }
            }
        }
    }
}
