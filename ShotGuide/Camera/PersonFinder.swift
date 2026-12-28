import CoreGraphics
import CoreVideo
import ImageIO
import QuartzCore
import Vision



final class PersonFinder {


    var onMeasure: ((Double?) -> Void)?


    var onPeople: (([CGRect]) -> Void)?

    private let queue = DispatchQueue(label: "shotguide.personfinder")
    private let lock = NSLock()
    private var busy = false
    private var lastLook: CFTimeInterval = 0
    private var orientation: CGImagePropertyOrientation = .up
    private var upperBodyOnly = false



    func setUp(hold: PhoneHold, upperBodyOnly: Bool) {
        lock.lock()
        orientation = Self.orientation(for: hold)
        self.upperBodyOnly = upperBodyOnly
        lock.unlock()
    }



    static func orientation(for hold: PhoneHold) -> CGImagePropertyOrientation {
        switch hold {
        case .upright: return .up
        case .sidewaysLeft: return .left
        case .sidewaysRight: return .right
        case .upsideDown: return .down
        }
    }


    func process(_ buffer: CVPixelBuffer) {
        let now = CACurrentMediaTime()
        lock.lock()
        guard !busy, now - lastLook >= 0.2 else {
            lock.unlock()
            return
        }
        busy = true
        lastLook = now
        let orientation = self.orientation
        let upperBody = upperBodyOnly
        lock.unlock()

        queue.async {
            let request = VNDetectHumanRectanglesRequest()
            request.upperBodyOnly = upperBody
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
            var height: Double? = nil
            var boxes: [CGRect] = []
            if (try? handler.perform([request])) != nil, let people = request.results, !people.isEmpty {

                boxes = people.map { CGRect(x: $0.boundingBox.minX, y: 1 - $0.boundingBox.maxY,
                                            width: $0.boundingBox.width, height: $0.boundingBox.height) }

                if let best = people.max(by: { Self.score($0.boundingBox) < Self.score($1.boundingBox) }) {
                    height = Double(best.boundingBox.height)
                }
            }
            self.lock.lock()
            self.busy = false
            self.lock.unlock()
            DispatchQueue.main.async {
                self.onMeasure?(height)
                self.onPeople?(boxes)
            }
        }
    }

    private static func score(_ box: CGRect) -> Double {
        let dx = Double(box.midX) - 0.5
        let dy = Double(box.midY) - 0.5
        let offCentre = (dx * dx + dy * dy).squareRoot()
        return Double(box.width * box.height) * max(0.1, 1 - offCentre * 1.5)
    }
}
