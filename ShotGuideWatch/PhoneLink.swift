import AVFoundation
import Foundation
import ImageIO
import SwiftUI
import UIKit
import WatchConnectivity
import WatchKit



final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneLink()

    @Published var preview: UIImage? = nil
    @Published var status: [String: Any] = [:]
    @Published var creativeStill: UIImage? = nil
    @Published var reachable = false

    private var lastFrame = Date.distantPast

    private let speech = AVSpeechSynthesizer()

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }



    var phase: String { status["phase"] as? String ?? "idle" }
    var shot: String? { status["shot"] as? String }
    var hint: String? { status["hint"] as? String }
    var size: Double? { status["size"] as? Double }
    var count: Int? { status["count"] as? Int }
    var elapsed: Double? { status["elapsed"] as? Double }
    var planned: Double? { status["planned"] as? Double }
    var gimbal: String? { status["gimbal"] as? String }
    var battery: Int? { status["battery"] as? Int }
    var creative: String? { status["creative"] as? String }

    var target: CGRect? { Self.rect(status["target"]) }
    var you: CGRect? { Self.rect(status["you"]) }
    var steps: String? { status["steps"] as? String }

    private static func rect(_ value: Any?) -> CGRect? {
        guard let v = value as? [Double], v.count == 4 else { return nil }
        return CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1])
    }


    var previewIsLive: Bool { Date().timeIntervalSince(lastFrame) < 2 }



    func shutter() {
        WKInterfaceDevice.current().play(.click)
        guard WCSession.default.isReachable else {
            WKInterfaceDevice.current().play(.failure)
            return
        }
        WCSession.default.sendMessage(["shutter": true], replyHandler: { _ in }, errorHandler: { _ in
            WKInterfaceDevice.current().play(.failure)
        })
    }

    func hello() {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["hello": true], replyHandler: nil, errorHandler: nil)
    }



    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            self.hello()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.reachable = session.isReachable
            self.hello()
        }
    }


    func session(_ session: WCSession, didReceiveMessageData messageData: Data, replyHandler: @escaping (Data) -> Void) {

        replyHandler(Data())
        show(messageData)
    }

    func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        show(messageData)
    }


    private func show(_ data: Data) {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, options) else { return }
        let image = UIImage(cgImage: decoded)
        DispatchQueue.main.async {
            self.preview = image
            self.lastFrame = Date()
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { self.take(message) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler([:])
        DispatchQueue.main.async { self.take(message) }
    }

    private func take(_ message: [String: Any]) {
        if let new = message["status"] as? [String: Any] {
            tap(from: status, to: new)
            status = new
        }
        if let words = message["say"] as? String {
            speech.stopSpeaking(at: .word)
            let utterance = AVSpeechUtterance(string: words)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-AU") ?? AVSpeechSynthesisVoice(language: "en-GB")
            speech.speak(utterance)
        }
        if message.keys.contains("creativeStill") {
            creativeStill = (message["creativeStill"] as? Data).flatMap { UIImage(data: $0) }
        }
    }


    private func tap(from old: [String: Any], to new: [String: Any]) {
        let device = WKInterfaceDevice.current()
        let oldPhase = old["phase"] as? String, newPhase = new["phase"] as? String
        if let n = new["count"] as? Int, n != old["count"] as? Int {
            device.play(n == 1 ? .directionUp : .click)
        }
        if newPhase != oldPhase {
            switch newPhase {
            case "counting" where oldPhase == "finding": device.play(.success)
            case "inPlace": device.play(.success)
            case "recording": device.play(.start)
            case "ready" where oldPhase == "recording", "idle" where oldPhase == "recording": device.play(.stop)
            default: break
            }
        }
        let hint = new["hint"] as? String
        if hint != nil, hint != old["hint"] as? String {
            device.play(.directionDown)
        }
    }
}
