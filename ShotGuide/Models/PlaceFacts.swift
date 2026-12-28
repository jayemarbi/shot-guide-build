import Foundation





enum CostKind: String, Codable, CaseIterable, Identifiable {
    case gettingThere
    case stay
    case food
    case activities
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gettingThere: return "Getting there"
        case .stay: return "Stay"
        case .food: return "Food and drink"
        case .activities: return "Activities"
        case .other: return "Other"
        }
    }
}


struct CostItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var amount: Double
    var kind: CostKind? = nil

    var addedAt = Date()
    var day: Int? = nil
}


struct FactLink: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var url: String


    var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return URL(string: url)?.host ?? url
    }


    static func normalised(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("://") else { return trimmed }
        return "https://" + trimmed
    }
}


enum Money {


    static func amount(from text: String) -> Double? {
        let kept = Array(text.filter { ($0.isASCII && $0.isNumber) || $0 == "." || $0 == "," })
        guard kept.contains(where: { $0.isNumber }) else { return nil }
        let marks = kept.indices.filter { kept[$0] == "." || kept[$0] == "," }
        var decimalAt: Int? = nil
        if let last = marks.last {
            let sameKind = marks.filter { kept[$0] == kept[last] }.count
            let digitsAfter = kept.count - last - 1
            if sameKind < marks.count {

                decimalAt = last
            } else if sameKind == 1 && digitsAfter > 0 && digitsAfter <= 2 {

                decimalAt = last
            }
        }
        var number = ""
        for (index, character) in kept.enumerated() {
            if character.isNumber {
                number.append(character)
            } else if index == decimalAt {
                number.append(".")
            }
        }
        if number.hasPrefix(".") {
            number = "0" + number
        }
        return Double(number).map { ($0 * 100).rounded() / 100 }
    }


    static func format(_ amount: Double, currency: String) -> String {
        amount.formatted(.currency(code: currency))
    }


    static func currency(forCountry code: String) -> String {
        if !code.isEmpty, let currency = Locale(identifier: "en_" + code.uppercased()).currency?.identifier {
            return currency
        }
        return Locale.current.currency?.identifier ?? "AUD"
    }


    static func choices(including current: String) -> [String] {
        let common = ["AED", "ARS", "AUD", "BRL", "CAD", "CHF", "CLP", "CNY", "COP", "CRC", "CZK", "DKK", "EGP", "EUR",
                      "FJD", "GBP", "HKD", "IDR", "INR", "ISK", "JPY", "KRW", "KZT", "LKR", "MAD", "MXN", "MYR", "NOK",
                      "NPR", "NZD", "PEN", "PHP", "PLN", "SEK", "SGD", "THB", "TRY", "TWD", "USD", "VND", "XPF", "ZAR"]
        return Array(Set(common + [current])).sorted()
    }


    static func currencyName(_ code: String) -> String {
        Locale.current.localizedString(forCurrencyCode: code).map { "\(code) · \($0)" } ?? code
    }


    static var lastPeople: Int {
        get { max(1, UserDefaults.standard.integer(forKey: "costs.people")) }
        set { UserDefaults.standard.set(max(1, newValue), forKey: "costs.people") }
    }
}

extension Trip {

    var currency: String {
        if let currencyCode, !currencyCode.isEmpty {
            return currencyCode
        }
        return Money.currency(forCountry: countryCode)
    }


    var people: Int {
        max(1, costPeople ?? Money.lastPeople)
    }


    var costsByPlace: [(place: String, costs: [CostItem])] {
        var places: [String] = []
        var result: [(place: String, costs: [CostItem])] = []
        for tripDay in allDays where !places.contains(tripDay.place) {
            places.append(tripDay.place)
            let costs = dayFacts(tripDay.number)?.costs ?? []
            if !costs.isEmpty {
                result.append((place: tripDay.place, costs: costs))
            }
        }
        return result
    }


    var allCosts: [CostItem] {
        costsByPlace.flatMap { $0.costs }
    }

    static func total(_ costs: [CostItem]) -> Double {
        costs.reduce(0) { $0 + $1.amount }
    }


    func totalLine(_ costs: [CostItem]) -> String {
        let total = Self.total(costs)
        let line = Money.format(total, currency: currency)
        guard people > 1 else { return line }
        return line + " · " + Money.format(total / Double(people), currency: currency) + " each"
    }


    func timeZone(onDay number: Int) -> TimeZone {
        clips(onDay: number).min { $0.recordedAt < $1.recordedAt }
            .flatMap { TimeZone(identifier: $0.timeZoneID) } ?? .current
    }

    private func timeFormatter(onDay number: Int) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        formatter.timeZone = timeZone(onDay: number)
        return formatter
    }



    func sunLine(day number: Int) -> String? {
        let tripDay = day(number)
        guard let latitude = tripDay.latitude ?? self.latitude, let longitude = tripDay.longitude ?? self.longitude else {
            return nil
        }
        let times = SunCalc.dayTimes(on: tripDay.startedAt, timeZone: timeZone(onDay: number), latitude: latitude,
                                     longitude: longitude)
        let formatter = timeFormatter(onDay: number)
        func time(_ date: Date?) -> String? {
            date.map { formatter.string(from: $0) }
        }
        var parts: [String] = []
        if let sunrise = time(times.sunrise) {
            let golden: String = time(times.morningGoldenEnds).map { ", golden hour until " + $0 } ?? ""
            parts.append("Sunrise " + sunrise + golden + ".")
        }
        if let sunset = time(times.sunset) {
            let golden: String = time(times.eveningGoldenStarts).map { "Golden hour from " + $0 + ", sunset " } ?? "Sunset "
            parts.append(golden + sunset + ".")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }




    func timeline(day number: Int) -> [String] {
        let formatter = timeFormatter(onDay: number)
        let zone = timeZone(onDay: number)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let dateFormatter = DateFormatter()
        dateFormatter.timeZone = zone
        dateFormatter.setLocalizedDateFormatFromTemplate("dMMM")
        let today = day(number).startedAt
        var onTheDay: [(at: Date, line: String)] = []
        var fromOtherDays: [(at: Date, line: String)] = []
        for spot in spots(onDay: number) {

            let first = spot.clips.first { calendar.isDate($0.recordedAt, inSameDayAs: today) }
            guard let arrived = first ?? spot.clips.first else { continue }
            let count = spot.clips.count
            let clipCount = count == 1 ? "1 clip" : "\(count) clips"
            let time = formatter.string(from: arrived.recordedAt)
            let name = spot.name ?? "Spot \(spot.number)"
            if first != nil {
                onTheDay.append((at: arrived.recordedAt, line: "\(time)  \(name) · \(clipCount)"))
            } else {
                let date = dateFormatter.string(from: arrived.recordedAt)
                fromOtherDays.append((at: arrived.recordedAt, line: "\(date) \(time)  \(name) · \(clipCount)"))
            }
        }
        let ordered = onTheDay.sorted { $0.at < $1.at } + fromOtherDays.sorted { $0.at < $1.at }
        return ordered.map { $0.line }
    }




    var factsText: String? {
        var places: [String] = []
        var sections: [String] = []
        for tripDay in allDays where !places.contains(tripDay.place) {
            places.append(tripDay.place)
            var blocks: [String] = []
            let facts = dayFacts(tripDay.number) ?? TripFacts()

            let text = isScored ? facts.text(withRating: false) : facts.text
            if !text.isEmpty {
                blocks.append(text)
            }
            if tripDay.number == allDays.first?.number, let score = scoreText {
                blocks.append(score)
            }
            if !facts.costs.isEmpty {
                blocks.append(costsText(facts.costs))
            }
            if !facts.links.isEmpty {
                blocks.append((["Links:"] + facts.links.map { "- \($0.title): \($0.url)" }).joined(separator: "\n"))
            }
            for day in allDays where day.place == tripDay.place {
                let lines = [day.label(in: timeZone(onDay: day.number))] + [sunLine(day: day.number)].compactMap { $0 }
                    + timeline(day: day.number)
                if lines.count > 1 {
                    blocks.append(lines.joined(separator: "\n"))
                }
            }
            if !blocks.isEmpty {
                sections.append(([tripDay.place] + blocks).joined(separator: "\n\n"))
            }
        }
        if costsByPlace.count > 1 {
            sections.append("Whole trip\n\nSpent: " + totalLine(allCosts))
        }
        return sections.isEmpty ? nil : sections.joined(separator: "\n\n\n") + "\n"
    }


    private func costsText(_ costs: [CostItem]) -> String {
        let header = "Spent, in \(currency)" + (people > 1 ? ", shared between \(people)" : "") + ":"
        let items = costs.map { cost -> String in
            let details: [String] = [cost.kind?.title, cost.day.map { "day \($0)" }].compactMap { $0 }
            let amount = Money.format(cost.amount, currency: currency)
            let note = details.isEmpty ? "" : " (\(details.joined(separator: ", ")))"
            return "- \(cost.name): \(amount)\(note)"
        }
        return ([header] + items + ["Total: " + totalLine(costs)]).joined(separator: "\n")
    }
}
