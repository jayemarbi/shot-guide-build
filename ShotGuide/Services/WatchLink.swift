import CoreImage
import Foundation
import UIKit
import WatchConnectivity





final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()


    var onShutter: (() -> Void)?

    private let session: WCSession? = WCSession.isSupported() ? WCSession.default : nil
    private let queue = DispatchQueue(label: "watch.link")
    private var lastFrame: CFTimeInterval = 0


    private var inFlight = 0
    private let flightLock = NSLock()
    static let maxInFlight = 2
    private var status: [String: Any] = [:]
    private var lastStatusSent: [String: Any] = [:]
    private var creativeSent: String? = nil
    private lazy var context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])


    static let frameRate: Double = 15

    static let frameLongSide: CGFloat = 320


    var hold: PhoneHold {
        get { holdLock.lock(); defer { holdLock.unlock() }; return heldAs }
        set { holdLock.lock(); heldAs = newValue; holdLock.unlock() }
    }
    private var heldAs: PhoneHold = .upright
    private let holdLock = NSLock()

    private override init() {
        super.init()
    }

    func start() {
        guard let session, session.activationState != .activated else { return }
        session.delegate = self
        session.activate()
    }


    var isWatchOpen: Bool { watchOpen }

    private var watchOpen: Bool {
        guard let session, session.activationState == .activated else { return false }
        return session.isPaired && session.isWatchAppInstalled && session.isReachable
    }




    func wantsFrame() -> Bool {
        guard CACurrentMediaTime() - lastFrame >= 1 / Self.frameRate else { return false }
        flightLock.lock()
        let room = inFlight < Self.maxInFlight
        flightLock.unlock()
        return room && watchOpen
    }

    private func landed(_ flag: FlightFlag) {
        flightLock.lock()
        if !flag.done {
            flag.done = true
            inFlight = max(0, inFlight - 1)
        }
        flightLock.unlock()
    }


    private final class FlightFlag { var done = false }



    func previewFrame(_ image: CIImage) {
        guard wantsFrame() else { return }
        lastFrame = CACurrentMediaTime()
        let flag = FlightFlag()
        flightLock.lock()
        inFlight += 1
        flightLock.unlock()
        let extent = image.extent
        let scale = Self.frameLongSide / max(extent.width, extent.height, 1)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = context.createCGImage(small, from: small.extent),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.4) else {
            landed(flag)
            return
        }
        session?.sendMessageData(jpeg, replyHandler: { [weak self] _ in self?.landed(flag) },
                                 errorHandler: { [weak self] _ in self?.landed(flag) })

        queue.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.landed(flag) }
    }






    func update(_ values: [String: Any?]) {
        queue.async {
            for (key, value) in values {
                if let value {
                    self.status[key] = value
                } else {
                    self.status.removeValue(forKey: key)
                }
            }
            self.sendStatus()
        }
    }

    private func sendStatus() {
        guard watchOpen, let session else { return }
        guard !NSDictionary(dictionary: status).isEqual(to: lastStatusSent) else { return }
        lastStatusSent = status
        session.sendMessage(["status": status], replyHandler: nil, errorHandler: nil)
    }


    func speak(_ words: String) {
        queue.async {
            guard self.watchOpen, let session = self.session else { return }
            session.sendMessage(["say": words], replyHandler: nil, errorHandler: nil)
        }
    }


    func creativeStill(_ image: UIImage?, id: String?) {
        queue.async {
            guard self.watchOpen, let session = self.session, id != self.creativeSent else { return }
            self.creativeSent = id
            guard let image, let id else {
                session.sendMessage(["creativeStill": NSNull()], replyHandler: nil, errorHandler: nil)
                return
            }
            let width: CGFloat = 120
            let size = CGSize(width: width, height: width * image.size.height / max(image.size.width, 1))
            let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            if let data = small.jpegData(compressionQuality: 0.6) {
                session.sendMessage(["creativeStill": data, "creativeID": id], replyHandler: nil, errorHandler: nil)
            }
        }
    }



    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {

        queue.async {
            self.lastStatusSent = [:]
            self.creativeSent = nil
            self.sendStatus()
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        handle(message)
        replyHandler(["ok": true])
    }

    private func handle(_ message: [String: Any]) {
        if message["shutter"] != nil {
            DispatchQueue.main.async { self.onShutter?() }
        }
        if message["hello"] != nil {
            queue.async {
                self.lastStatusSent = [:]
                self.creativeSent = nil
                self.sendStatus()
            }
        }
    }
}
