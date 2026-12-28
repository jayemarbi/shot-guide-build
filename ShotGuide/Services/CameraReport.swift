import AVFoundation
import UIKit




enum CameraReport {
    static let fileName = "Camera check.txt"


    static func write(to documents: URL) {
        DispatchQueue.global(qos: .utility).async {
            let text = make()
            try? text.write(to: documents.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
        }
    }

    static func make() -> String {
        var lines: [String] = []
        let device = UIDevice.current
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        lines.append("Shot Guide \(version) (\(build)) camera check, \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("Phone: \(InstallInfo.phoneModel ?? "?"), \(device.systemName) \(device.systemVersion)")
        if let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = values.volumeTotalCapacity, let free = values.volumeAvailableCapacityForImportantUsage {
            lines.append("Storage: \(gigabytes(Int64(total))) in all, \(gigabytes(free)) free")
        }
        lines.append("Center Stage on: \(AVCaptureDevice.isCenterStageEnabled ? "yes" : "no")")
        lines.append("Heat: \(InstallInfo.thermalState)")
        lines.append("")

        let types: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
            .builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera
        ]
        for position in [AVCaptureDevice.Position.back, .front] {
            let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position).devices
            for camera in found {
                lines.append(contentsOf: describe(camera))
                lines.append("")
            }
        }
        lines.append("Lens zoom as the app shows it: ultra wide \(CameraController.formatZoom(CameraController.ultraWideZoom)), "
                     + "telephoto \(CameraController.formatZoom(CameraController.teleZoom))")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func describe(_ camera: AVCaptureDevice) -> [String] {
        let side = camera.position == .front ? "front" : "back"
        var lines = ["== \(camera.localizedName) (\(side), \(camera.deviceType.rawValue))"]
        lines.append("aperture f/\(String(format: "%.2f", camera.lensAperture)), "
                     + "closest focus \(camera.minimumFocusDistance) mm, "
                     + "zoom shown x\(String(format: "%.2f", camera.displayVideoZoomFactorMultiplier)), "
                     + "zoom \(String(format: "%.1f", camera.minAvailableVideoZoomFactor))"
                     + "-\(String(format: "%.1f", camera.maxAvailableVideoZoomFactor))")
        if camera.isVirtualDevice {
            let switches = camera.virtualDeviceSwitchOverVideoZoomFactors.map { String(format: "%.2f", $0.doubleValue) }
            lines.append("lenses: \(camera.constituentDevices.map { $0.localizedName }.joined(separator: ", ")); "
                         + "switches at \(switches.joined(separator: ", "))")
        }

        var seen: [String: Double] = [:]
        var order: [String] = []
        for format in camera.formats {
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            guard Int(size.width) * 9 == Int(size.height) * 16, size.width >= 1920 else { continue }
            let pixel = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            let tenBit = pixel == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
                || pixel == kCVPixelFormatType_420YpCbCr10BiPlanarFullRange
            let spaces = format.supportedColorSpaces.map(spaceName).joined(separator: "+")
            let steady = stabilisation(format)
            let key = "\(size.width)x\(size.height) \(tenBit ? "10-bit" : "8-bit") \(spaces)"
                + (format.isVideoBinned ? " binned" : "") + " | steady: \(steady)"
            let top = format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 0
            if seen[key] == nil { order.append(key) }
            seen[key] = max(seen[key] ?? 0, top)
        }
        for key in order {
            lines.append("  up to \(Int(seen[key] ?? 0)) fps: \(key)")
        }
        return lines
    }

    private static func spaceName(_ space: AVCaptureColorSpace) -> String {
        if CameraController.isLog2(space) { return "AppleLog2" }
        switch space {
        case .sRGB: return "sRGB"
        case .P3_D65: return "P3"
        case .HLG_BT2020: return "HLG"
        case .appleLog: return "AppleLog"
        default: return "space\(space.rawValue)"
        }
    }

    private static func stabilisation(_ format: AVCaptureDevice.Format) -> String {
        let modes: [(AVCaptureVideoStabilizationMode, String)] = [
            (.standard, "standard"), (.cinematic, "cinematic"), (.cinematicExtended, "extended"),
            (.cinematicExtendedEnhanced, "enhanced")
        ]
        let names = modes.filter { format.isVideoStabilizationModeSupported($0.0) }.map { $0.1 }
        return names.isEmpty ? "none" : names.joined(separator: ",")
    }

    private static func gigabytes(_ bytes: Int64) -> String {
        "\(Int(Double(max(bytes, 0)) / 1_000_000_000)) GB"
    }
}
