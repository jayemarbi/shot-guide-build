import CoreGraphics
import CoreVideo
import ImageIO
import QuartzCore
import Vision










final class GimbalFollower: @unchecked Sendable {

    var onTarget: ((CGRect) -> Void)?

    var onSeen: ((Bool) -> Void)?

    private let queue = DispatchQueue(label: "shotguide.gimbalfollower")
    private let lock = NSLock()
    private var busy = false
    private var lastLook: CFTimeInterval = 0
    private var orientation: CGImagePropertyOrientation = .up
    private var last: CGRect?
    private var lastSeen: CFTimeInterval = 0
    private var seen = false
    private var active = false
    private let fx = OneEuro(), fy = OneEuro(), fw = OneEuro(), fh = OneEuro()

    func setActive(_ on: Bool) {
        lock.lock()
        active = on
        lock.unlock()
    }

    func setHold(_ hold: PhoneHold) {
        lock.lock()
        orientation = PersonFinder.orientation(for: hold)
        lock.unlock()
    }

    func reset() {
        lock.lock()
        last = nil
        seen = false
        lock.unlock()
        [fx, fy, fw, fh].forEach { $0.reset() }
    }


    func process(_ buffer: CVPixelBuffer) {
        let now = CACurrentMediaTime()
        lock.lock()
        guard active, !busy, now - lastLook >= 1.0 / 15 else {
            lock.unlock()
            return
        }
        busy = true
        lastLook = now
        let orientation = self.orientation
        let previous = (last != nil && now - lastSeen < 1.5) ? last : nil
        lock.unlock()

        queue.async {
            var found: CGRect? = nil
            if let previous {

                let roi = Self.expand(previous, by: 3)
                found = Self.detect(buffer, orientation: orientation, roi: roi, near: previous)
            }
            if found == nil {
                found = Self.detect(buffer, orientation: orientation, roi: nil, near: previous)
            }
            let t = CACurrentMediaTime()
            self.lock.lock()
            var lost = false
            if let box = found {
                self.last = box
                self.lastSeen = t
            } else if t - self.lastSeen > 2 {
                lost = true
                self.last = nil
            }
            let becameSeen = found != nil && !self.seen
            if found != nil { self.seen = true }
            let becameLost = lost && self.seen
            if lost { self.seen = false }
            self.busy = false
            self.lock.unlock()

            guard let box = found else {
                if becameLost {
                    [self.fx, self.fy, self.fw, self.fh].forEach { $0.reset() }
                    DispatchQueue.main.async { self.onSeen?(false) }
                }
                return
            }
            let x = self.fx.filter(Double(box.midX), at: t)
            let y = self.fy.filter(Double(box.midY), at: t)
            let w = self.fw.filter(Double(box.width), at: t)
            let h = self.fh.filter(Double(box.height), at: t)

            let smooth = CGRect(x: x - w / 2, y: 1 - (y + h / 2), width: w, height: h)
            DispatchQueue.main.async {
                if becameSeen { self.onSeen?(true) }
                self.onTarget?(smooth)
            }
        }
    }

    private static func detect(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, roi: CGRect?,
                               near previous: CGRect?) -> CGRect? {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        if let roi { request.regionOfInterest = roi }
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
        guard (try? handler.perform([request])) != nil, let people = request.results, !people.isEmpty else { return nil }

        let boxes: [CGRect] = people.map { p in
            let b = p.boundingBox
            guard let roi else { return b }
            return CGRect(x: roi.minX + b.minX * roi.width, y: roi.minY + b.minY * roi.height,
                          width: b.width * roi.width, height: b.height * roi.height)
        }
        if let previous {

            return boxes.min { cost($0, previous) < cost($1, previous) }
        }

        return boxes.max { score($0) < score($1) }
    }

    private static func cost(_ b: CGRect, _ p: CGRect) -> Double {
        let d = hypot(Double(b.midX - p.midX), Double(b.midY - p.midY))
        let s = abs(log(Double(max(b.height, 0.001) / max(p.height, 0.001))))
        return d + 0.3 * s
    }

    private static func score(_ box: CGRect) -> Double {
        let dx = Double(box.midX) - 0.5
        let dy = Double(box.midY) - 0.5
        return Double(box.width * box.height) * max(0.1, 1 - (dx * dx + dy * dy).squareRoot() * 1.5)
    }

    private static func expand(_ b: CGRect, by k: CGFloat) -> CGRect {
        let w = min(1, max(b.width * k, 0.25)), h = min(1, max(b.height * k, 0.25))
        let x = min(max(b.midX - w / 2, 0), 1 - w), y = min(max(b.midY - h / 2, 0), 1 - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }
}


final class OneEuro {
    private let minCutoff: Double, beta: Double, dCutoff: Double
    private var x: Double?
    private var dx = 0.0
    private var t: CFTimeInterval = 0

    init(minCutoff: Double = 0.6, beta: Double = 1.5, dCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.dCutoff = dCutoff
    }

    func reset() { x = nil }

    func filter(_ value: Double, at time: CFTimeInterval) -> Double {
        guard let prev = x else {
            x = value
            t = time
            return value
        }
        let dt = max(1.0 / 120, time - t)
        t = time
        let a = { (cutoff: Double) -> Double in
            let tau = 1 / (2 * Double.pi * cutoff)
            return 1 / (1 + tau / dt)
        }
        let rawDx = (value - prev) / dt
        let ad = a(dCutoff)
        dx = ad * rawDx + (1 - ad) * dx
        let cutoff = minCutoff + beta * abs(dx)
        let ax = a(cutoff)
        let out = ax * value + (1 - ax) * prev
        x = out
        return out
    }
}
