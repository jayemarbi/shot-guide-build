import CryptoKit
import Foundation






enum FileCheck {

    static let backupListPath = "_Studio/backed-up.json"


    static func sha256(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let more: Bool? = autoreleasepool {
                do {
                    guard let data = try handle.read(upToCount: 8 * 1_048_576), !data.isEmpty else { return false }
                    hasher.update(data: data)
                    return true
                } catch {
                    return nil
                }
            }
            guard let more else { return nil }
            if !more { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }


    static func volumeID(of url: URL) -> String? {
        let values = try? url.resourceValues(forKeys: [.volumeUUIDStringKey, .volumeNameKey, .volumeTotalCapacityKey])
        if let id = values?.volumeUUIDString, !id.isEmpty {
            return id
        }
        guard let name = values?.volumeName else { return nil }
        return name + " " + String(values?.volumeTotalCapacity ?? 0)
    }


    static func volumeName(of url: URL) -> String? {
        (try? url.resourceValues(forKeys: [.volumeNameKey]))?.volumeName
    }



    static let backupListDays = 14



    static func backedUp(at root: URL) -> (hashes: Set<String>, made: Date?)? {
        let url = root.appendingPathComponent(backupListPath)
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = json["files"] as? [String: Any] else { return nil }
        var hashes = Set<String>()
        for case let entry as [String: Any] in files.values {
            if let hash = entry["sha256"] as? String {
                hashes.insert(hash.lowercased())
            }
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return (hashes, (json["made"] as? String).flatMap { formatter.date(from: $0) })
    }


    static func isRecent(_ made: Date?) -> Bool {
        guard let made else { return false }
        return Date().timeIntervalSince(made) < Double(backupListDays) * 86_400
    }







    private static let namesKey = "driveNames"
    private static let separateKey = "separateDrivePairs"
    private static let sameKey = "sameDrivePairs"

    static func pairKey(_ a: String, _ b: String) -> String {
        [a, b].sorted().joined(separator: "|")
    }

    static func remember(name: String?, for id: String?) {
        guard let name, let id else { return }
        var names = UserDefaults.standard.dictionary(forKey: namesKey) as? [String: String] ?? [:]
        names[id] = name
        UserDefaults.standard.set(names, forKey: namesKey)
    }

    static func name(of id: String) -> String {
        (UserDefaults.standard.dictionary(forKey: namesKey) as? [String: String])?[id] ?? "the other drive"
    }

    static func areSeparate(_ a: String, _ b: String) -> Bool? {
        let key = pairKey(a, b)
        if (UserDefaults.standard.stringArray(forKey: separateKey) ?? []).contains(key) { return true }
        if (UserDefaults.standard.stringArray(forKey: sameKey) ?? []).contains(key) { return false }
        return nil
    }

    static func setSeparate(_ a: String, _ b: String, _ separate: Bool) {
        let key = pairKey(a, b)
        for storeKey in [separateKey, sameKey] {
            var pairs = UserDefaults.standard.stringArray(forKey: storeKey) ?? []
            pairs.removeAll { $0 == key }
            if (storeKey == separateKey) == separate {
                pairs.append(key)
            }
            UserDefaults.standard.set(pairs, forKey: storeKey)
        }
    }
}
