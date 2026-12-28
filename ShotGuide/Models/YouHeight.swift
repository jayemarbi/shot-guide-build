import Foundation




enum YouHeight {
    static let centimetres = Bundle.main.object(forInfoDictionaryKey: "YouHeight") as? Int ?? 175

    static var metres: Double { Double(centimetres) / 100 }
}
