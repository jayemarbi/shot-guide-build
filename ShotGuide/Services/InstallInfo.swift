import Foundation
import UIKit



enum InstallInfo {
    static let expiry: Date? = readExpiry()


    static var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }


    static var batteryPercent: Int? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        return level >= 0 ? Int((level * 100).rounded()) : nil
    }


    static let phoneModel: String? = {
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return model.isEmpty ? nil : model
    }()

    private static func readExpiry() -> Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }

        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), options: [], in: start.lowerBound..<data.endIndex) else {
            return nil
        }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        let list = try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil)
        return (list as? [String: Any])?["ExpirationDate"] as? Date
    }


    static func dayAndTime(_ date: Date) -> String {
        let day = DateFormatter()
        day.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return day.string(from: date) + " at " + time(date)
    }


    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }


    static func urgentTitle(expiry: Date, now: Date) -> String {
        if expiry <= now {
            return "This install has run out"
        }
        let calendar = Calendar.current
        if calendar.isDateInToday(expiry) {
            return "Runs out today at " + time(expiry)
        }
        if calendar.isDateInTomorrow(expiry) {
            return "Runs out tomorrow at " + time(expiry)
        }
        return "Runs out " + dayAndTime(expiry)
    }
}
