import CoreGraphics
import CoreMotion
import Foundation


struct TakeMotion {

    let shake: Double


    let tilt: Double?
}


enum PhoneHold: String {
    case upright

    case sidewaysLeft

    case sidewaysRight
    case upsideDown

    var isSideways: Bool { self == .sidewaysLeft || self == .sidewaysRight }


    var angle: Double {
        switch self {
        case .upright: return 0
        case .sidewaysLeft: return -90
        case .sidewaysRight: return 90
        case .upsideDown: return 180
        }
    }


    var screenRotation: Double { -angle }


    var recordingAngle: CGFloat {
        switch self {
        case .upright: return 90
        case .sidewaysLeft: return 0
        case .sidewaysRight: return 180
        case .upsideDown: return 270
        }
    }


    static func wrap(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value <= -180 { value += 360 }
        return value
    }


    static func from(lean: Double) -> PhoneHold? {
        let value = wrap(lean)
        switch abs(value) {
        case ...35: return .upright
        case 55...125: return value < 0 ? .sidewaysLeft : .sidewaysRight
        case 145...: return .upsideDown
        default: return nil
        }
    }
}



final class LevelMeter: ObservableObject {

    @Published private(set) var tilt: Double? = nil

    @Published private(set) var hold: PhoneHold = .upright


    var offLevel: Double? {
        tilt.map { PhoneHold.wrap($0 - hold.angle) }
    }

    private struct Sample {
        let time: TimeInterval
        let jitter: Double
        let tilt: Double?
    }

    private let manager = CMMotionManager()

    private var recording = false
    private var takeHold: PhoneHold = .upright
    private var samples: [Sample] = []
    private var smoothX = 0.0
    private var smoothY = 0.0
    private var smoothZ = 0.0
    private var smoothed = false

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let gravity = motion.gravity
            let lean: Double? = abs(gravity.z) > 0.85 ? nil : atan2(gravity.x, -gravity.y) * 180 / Double.pi
            self.tilt = lean
            if let lean, let newHold = PhoneHold.from(lean: lean), newHold != self.hold {
                self.hold = newHold
            }
            self.record(motion, lean: lean)
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        tilt = nil
        recording = false
        samples = []
    }


    func beginTake() {
        samples = []
        smoothed = false
        takeHold = hold
        recording = true
    }


    func endTake() -> TakeMotion? {
        guard recording else { return nil }
        recording = false
        let all = samples
        samples = []
        guard let first = all.first?.time, let last = all.last?.time else { return nil }
        let middle = all.filter { $0.time > first + 0.7 && $0.time < last - 0.7 }
        let used = middle.count >= 15 ? middle : all
        guard !used.isEmpty else { return nil }
        let squares = used.reduce(0.0) { $0 + $1.jitter * $1.jitter }
        let shake = (squares / Double(used.count)).squareRoot()
        let leans = used.compactMap { $0.tilt }
        let tilt: Double? = leans.count * 2 >= used.count ? leans.reduce(0, +) / Double(leans.count) : nil
        return TakeMotion(shake: shake, tilt: tilt)
    }


    private func record(_ motion: CMDeviceMotion, lean: Double?) {
        guard recording else { return }
        let rate = motion.rotationRate
        if !smoothed {
            smoothX = rate.x
            smoothY = rate.y
            smoothZ = rate.z
            smoothed = true
        }
        let blend = 0.15
        smoothX += blend * (rate.x - smoothX)
        smoothY += blend * (rate.y - smoothY)
        smoothZ += blend * (rate.z - smoothZ)
        let dx = rate.x - smoothX
        let dy = rate.y - smoothY
        let dz = rate.z - smoothZ
        let jitter = (dx * dx + dy * dy + dz * dz).squareRoot() * 180 / Double.pi
        let offLevel = lean.map { PhoneHold.wrap($0 - takeHold.angle) }
        samples.append(Sample(time: motion.timestamp, jitter: jitter, tilt: offLevel))
    }
}
