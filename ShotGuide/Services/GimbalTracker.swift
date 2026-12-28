import AVFoundation

#if canImport(DockKit)
import DockKit
#endif
import Foundation
import SwiftUI







@MainActor
final class GimbalTracker: ObservableObject {
    static let shared = GimbalTracker()

    enum Framing: String, CaseIterable, Identifiable {
        case automatic, center, left, right
        var id: String { rawValue }
        var title: String {
            switch self {
            case .automatic: return "Auto"
            case .center: return "Centre"
            case .left: return "Left third"
            case .right: return "Right third"
            }
        }
        #if canImport(DockKit)
        var mode: DockAccessory.FramingMode {
            switch self {
            case .automatic: return .automatic
            case .center: return .center
            case .left: return .left
            case .right: return .right
            }
        }
        #endif

        var targetX: Double {
            switch self {
            case .left: return 1.0 / 3
            case .right: return 2.0 / 3
            default: return 0.5
            }
        }
    }

    enum Follower: String, CaseIterable, Identifiable {
        case shotGuide, apple
        var id: String { rawValue }
        var title: String { self == .shotGuide ? "Shot Guide (smooth)" : "Apple" }
    }

    @Published private(set) var connected = false
    @Published private(set) var name = ""
    @Published private(set) var tracking = false
    @Published private(set) var framing: Framing = .center
    @Published private(set) var follower: Follower = .shotGuide
    @Published private(set) var seesYou = false

    @Published private(set) var lastResult = ""

    let finder = GimbalFollower()

    var lens: AVCaptureDevice.DeviceType = .builtInWideAngleCamera

    #if canImport(DockKit)
    private var accessory: DockAccessory?
    #endif
    private var watching = false
    private var sending = false
    private var moving = false
    private var aim = CGRect(x: 0.45, y: 0.3, width: 0.1, height: 0.4)

    private init() {
        finder.onTarget = { [weak self] box in self?.follow(box) }
        finder.onSeen = { [weak self] seen in self?.seesYou = seen }
    }


    func start() {
        guard !watching else { return }
        watching = true
        Task { await watch() }
    }

    private func watch() async {
        #if canImport(DockKit)
        do {
            for await change in try DockAccessoryManager.shared.accessoryStateChanges {
                if change.state == .docked, let found = optional(change.accessory) {
                    accessory = found
                    connected = true
                    name = found.identifier.name


                    await setTracking(false)
                } else if change.state == .undocked {
                    finder.setActive(false)
                    accessory = nil
                    connected = false
                    tracking = false
                    seesYou = false
                    lastResult = ""
                }
            }
        } catch {
            lastResult = "DockKit isn't available: \(error.localizedDescription)"
        }
        #endif
        watching = false
    }

    func setTracking(_ on: Bool) async {
        finder.reset()
        finder.setActive(on && follower == .shotGuide && connected)
        moving = false
        #if canImport(DockKit)
        do {

            try await DockAccessoryManager.shared.setSystemTrackingEnabled(on && follower == .apple)
            tracking = on
            lastResult = on ? "Tracking you (\(follower.title))" : "Tracking off"
        } catch {
            tracking = on
            lastResult = "Tracking switch not accepted: \(error.localizedDescription)"
        }
        #else
        tracking = on
        #endif
    }

    func setFollower(_ wanted: Follower) async {
        follower = wanted
        await setTracking(tracking)
    }

    func setFraming(_ wanted: Framing) async {
        framing = wanted
        moving = false
        #if canImport(DockKit)
        guard let accessory else { return }
        do {
            try await accessory.setFramingMode(wanted.mode)
            lastResult = "Keeping you: \(wanted.title)"
        } catch {
            lastResult = follower == .shotGuide ? "Keeping you: \(wanted.title) (Shot Guide)"
                                                : "\(wanted.title) not accepted: \(error.localizedDescription)"
        }
        #endif
    }


    private func follow(_ box: CGRect) {
        #if canImport(DockKit)
        guard tracking, follower == .shotGuide, let accessory, !sending else { return }
        let dx = Double(box.midX) - framing.targetX
        let dy = Double(box.midY) - 0.45

        let start = abs(dx) > 0.07 || abs(dy) > 0.12
        let settle = abs(dx) < 0.025 && abs(dy) < 0.05
        if moving && settle { moving = false }
        if !moving && start { moving = true }
        if moving {

            let shiftX = CGFloat(framing.targetX - 0.5)
            aim = CGRect(x: box.minX - shiftX, y: box.minY, width: box.width, height: box.height)
        } else {

            aim = CGRect(x: 0.5 - box.width / 2, y: 0.45 - box.height / 2, width: box.width, height: box.height)
        }
        sending = true
        let target = aim
        let lens = self.lens
        Task {
            do {
                let observation = DockAccessory.Observation(identifier: 0, type: .humanBody, rect: target)
                let camera = DockAccessory.CameraInformation(captureDevice: lens, cameraPosition: .back,
                                                             orientation: .corrected, cameraIntrinsics: nil,
                                                             referenceDimensions: nil)
                try await accessory.track([observation], cameraInformation: camera)
            } catch {

                lastResult = "Shot Guide targets not accepted (\(error.localizedDescription)); using Apple's tracking"
                follower = .apple
                await setTracking(true)
            }
            sending = false
        }
        #endif
    }


    private func optional<T>(_ value: T?) -> T? { value }
}



struct GimbalBadge: View {
    @ObservedObject private var gimbal = GimbalTracker.shared

    var body: some View {
        Group {
            if gimbal.connected {
                Menu {
                    Button(gimbal.tracking ? "Stop tracking" : "Track me") {
                        Task { await gimbal.setTracking(!gimbal.tracking) }
                    }
                    Picker("Tracker", selection: Binding(
                        get: { gimbal.follower },
                        set: { wanted in Task { await gimbal.setFollower(wanted) } })) {
                        ForEach(GimbalTracker.Follower.allCases) { f in
                            Text(f.title).tag(f)
                        }
                    }
                    Picker("Keep me", selection: Binding(
                        get: { gimbal.framing },
                        set: { wanted in Task { await gimbal.setFraming(wanted) } })) {
                        ForEach(GimbalTracker.Framing.allCases) { framing in
                            Text(framing.title).tag(framing)
                        }
                    }
                    if !gimbal.lastResult.isEmpty {
                        Text(gimbal.lastResult)
                    }
                } label: {
                    Label(label, systemImage: gimbal.tracking ? (gimbal.seesYou || gimbal.follower == .apple ? "scope" : "eye.slash") : "circle.dashed")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(gimbal.tracking ? Color.yellow : Color.white)
                }
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task { gimbal.start() }
    }

    private var label: String {
        guard gimbal.tracking else { return "Gimbal" }
        if gimbal.follower == .shotGuide && !gimbal.seesYou { return "Looking for you" }
        return "Tracking · \(gimbal.framing.title)"
    }
}
