import AVFoundation
import UIKit

struct CaptureConfig: Equatable {
    var lens: LensChoice
    var fps: Int
    var stabilisation: Stabilisation
    var timelapseInterval: Double?

    var exposureBias: Float = 0

    var playsMusic: Bool = false


    var speaksPrompts: Bool = false

    var zoomsAcrossLenses: Bool = false

    var usesFlash: Bool = false
}

struct RecordingResult {
    let url: URL
    let fps: Int
    let resolution: String
    let lensLabel: String
    let elapsed: Double

    let log: Bool

    var log2 = false

    let sideways: Bool

    var interrupted = false
}


struct WhiteBalance: Codable, Hashable {
    var red: Float
    var green: Float
    var blue: Float
    var kelvin: Int
    var tint: Int

    var lens: String
}


struct TakeSettings {
    var whiteBalance: WhiteBalance? = nil
    var iso: Int? = nil

    var shutter: Double? = nil

    var aperture: Double? = nil
}

enum CameraError: Error {
    case cannotAdd
}


final class CameraController: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case ready
        case recording
        case finishing
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var lensLabel: String = ""
    @Published private(set) var formatLabel: String = ""
    @Published private(set) var exposureLocked = false
    @Published private(set) var availableLenses: [LensChoice] = []
    @Published private(set) var lensTitles: [LensChoice: String] = [:]

    @Published private(set) var currentLens: LensChoice? = .wide
    @Published private(set) var hasTorch = false

    @Published private(set) var displayZoom: Double = 1

    @Published private(set) var logActive = false

    @Published private(set) var startProblem: String? = nil

    @Published private(set) var rolling = false

    @Published private(set) var zoomLimits: ClosedRange<Double> = 0.5...10


    @Published private(set) var logNote: String? = nil

    @Published private(set) var flashNote: String? = nil


    @Published private(set) var deviceLens: LensChoice? = nil

    @Published private(set) var saveProblem: String? = nil

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "shotguide.camera.session")
    private let dataQueue = DispatchQueue(label: "shotguide.camera.data")
    private let movieOutput = AVCaptureMovieFileOutput()
    private let dataOutput = AVCaptureVideoDataOutput()

    private let previewOutput = AVCaptureVideoDataOutput()

    private let logRecorder = LogRecorder()


    private var device: AVCaptureDevice?
    private var config: CaptureConfig?
    private var exposureBias: Float = 0
    private var pinchStart: CGFloat = 1

    private var startCancelled = false

    private var recordsLog = false

    private var recordFPS = 30

    private var daylightLockOn = false


    private var mainConfig: CaptureConfig?
    private var activeFPS = 30
    private var activeLog = false
    private var activeLog2 = false
    private var activeResolution = ""
    private var activeSideways = false
    private var startTime: CFTimeInterval = 0
    private var ticker: Timer?
    private var finishHandler: ((RecordingResult?) -> Void)?


    var onRecordingStarted: ((Double) -> Void)?


    private var writer: AVAssetWriter?
    private var writerInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var lapseInterval: Double = 1
    private var lapseFrames: Int64 = 0
    private var lapseLast: CMTime = .invalid
    private var lapseActive = false
    private var previewFront = false
    private var previewLog = false
    private var previewLog2 = false

    private var personFinder: PersonFinder?
    private var gimbalFeed: ((CVPixelBuffer) -> Void)?

    override init() {
        super.init()

        movieOutput.minFreeDiskSpaceLimit = 1_000_000_000


        for name in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.runtimeErrorNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(cameraTakenAway), name: name, object: session)
        }
    }

    @objc private func cameraTakenAway() {
        DispatchQueue.main.async {
            if self.phase == .recording, self.activeLog {

                self.stoppedByInterruption = true
                self.stopRecording()
            }
        }
    }


    private var stoppedByInterruption = false



    static func requestAccess(completion: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { videoAllowed in
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                DispatchQueue.main.async { completion(videoAllowed) }
            }
        }
    }



    func configure(_ newConfig: CaptureConfig) {
        mainConfig = newConfig
        sessionQueue.async {
            if self.config == newConfig, self.session.isRunning {
                DispatchQueue.main.async { self.phase = .ready }
                return
            }
            self.config = newConfig
            self.applyConfiguration(newConfig)
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
            self.config = nil
        }
    }

    private func report(_ phase: Phase) {
        DispatchQueue.main.async { self.phase = phase }
    }



    private func applyConfiguration(_ config: CaptureConfig, logRefusal: String? = nil) {
        let isLapse = config.timelapseInterval != nil

        session.beginConfiguration()
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        for input in session.inputs {
            session.removeInput(input)
        }
        for output in session.outputs {
            session.removeOutput(output)
        }

        guard let device = Self.pickDevice(for: config) else {
            session.commitConfiguration()
            report(.failed("No camera is available."))
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw CameraError.cannotAdd }
            session.addInput(input)
        } catch {
            session.commitConfiguration()
            report(.failed("The camera couldn't be opened."))
            return
        }
        self.device = device



        let playsToHeadphones = config.playsMusic || config.speaksPrompts
        session.automaticallyConfiguresApplicationAudioSession = !playsToHeadphones
        if config.playsMusic {
            Self.prepareMusicAudioSession()
        } else if config.speaksPrompts {
            Self.preparePromptAudioSession(front: config.lens == .front)
        }

        var hasMic = false
        if !isLapse,
           let microphone = AVCaptureDevice.default(for: .audio),
           let microphoneInput = try? AVCaptureDeviceInput(device: microphone),
           session.canAddInput(microphoneInput) {
            session.addInput(microphoneInput)
            hasMic = true


            if !config.playsMusic && microphoneInput.isMultichannelAudioModeSupported(.stereo) {
                microphoneInput.multichannelAudioMode = .stereo
            }
            if !config.playsMusic && microphoneInput.isWindNoiseRemovalSupported {
                microphoneInput.isWindNoiseRemovalEnabled = true
            }
        }




        let wantsLog = !isLapse && config.fps <= 60
        let logFormat = wantsLog && logRefusal == nil ? Self.pickLogFormat(device: device, fps: config.fps) : nil
        var recordsLog = false
        var logProblem: String? = logRefusal
        if isLapse {
            dataOutput.alwaysDiscardsLateVideoFrames = true
            dataOutput.setSampleBufferDelegate(self, queue: dataQueue)
            if session.canAddOutput(dataOutput) {
                session.addOutput(dataOutput)
            }
        } else {
            if logFormat != nil, session.canAddOutput(logRecorder.videoOutput) {
                session.addOutput(logRecorder.videoOutput)
                if hasMic, session.canAddOutput(logRecorder.audioOutput) {
                    session.addOutput(logRecorder.audioOutput)
                }
                recordsLog = true
            } else {
                addMovieOutput()
            }

            previewOutput.alwaysDiscardsLateVideoFrames = true
            previewOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            previewOutput.automaticallyConfiguresOutputBufferDimensions = false
            previewOutput.deliversPreviewSizedOutputBuffers = true
            previewOutput.setSampleBufferDelegate(self, queue: dataQueue)
            if session.canAddOutput(previewOutput) {
                session.addOutput(previewOutput)
            } else if recordsLog {

                for output in [logRecorder.videoOutput, logRecorder.audioOutput] as [AVCaptureOutput]
                where session.outputs.contains(output) {
                    session.removeOutput(output)
                }
                recordsLog = false
                logProblem = "the phone can't show the picture while it films Log"
                addMovieOutput()
                if session.canAddOutput(previewOutput) {
                    session.addOutput(previewOutput)
                }
            }
        }

        if let format = (recordsLog ? logFormat : nil) ?? Self.pickFormat(device: device, fps: config.fps) {
            do {
                try device.lockForConfiguration()
                device.activeFormat = format
                if recordsLog {
                    device.activeColorSpace = Self.logSpace(format) ?? .appleLog
                } else if format.supportedColorSpaces.contains(.sRGB) {
                    device.activeColorSpace = .sRGB
                }
                device.unlockForConfiguration()
            } catch {}
        }

        let recordOutput: AVCaptureOutput = isLapse ? dataOutput : (recordsLog ? logRecorder.videoOutput : movieOutput)
        if let connection = recordOutput.connection(with: .video) {
            if !isLapse {


                let angle: CGFloat = recordsLog ? 0 : 90
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            }
            if connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = Self.stabilisationMode(config.stabilisation, format: device.activeFormat)
            }
            if config.lens == .front, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            if !isLapse, !recordsLog, movieOutput.availableVideoCodecTypes.contains(.hevc) {
                movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: connection)
            }
        }


        if !isLapse, let previewConnection = previewOutput.connection(with: .video) {
            if previewConnection.isVideoRotationAngleSupported(90) {
                previewConnection.videoRotationAngle = 90
            }
            if previewConnection.isVideoMirroringSupported {
                previewConnection.automaticallyAdjustsVideoMirroring = false
                previewConnection.isVideoMirrored = false
            }
        }
        session.commitConfiguration()

        if recordsLog {


            if !Self.isLogSpace(device.activeColorSpace) || !logRecorder.chooseTenBit() {
                applyConfiguration(config, logRefusal: "this camera can't give it the 10-bit picture it needs")
                return
            }
        } else if !isLapse {
            chooseHEVC()
        }
        self.recordsLog = recordsLog
        if wantsLog && !recordsLog && logProblem == nil {
            if config.lens == .front {
                logProblem = "the front camera has no Log"
            } else if device.isVirtualDevice {
                logProblem = "the 3-lens camera this shot needs has no Log"
            } else if logFormat == nil {
                logProblem = "this camera has no Log at \(config.fps) fps"
            } else {
                logProblem = "the phone couldn't set up Log recording"
            }
        }
        let logText = logProblem.map { "Not filming in Log: \($0)." }
        let flashText = config.usesFlash && !device.hasTorch
            ? "This camera has no flash, so the signals only come through your AirPods." : nil
        let singleLens = Self.singleLens(device)
        let front = config.lens == .front
        let previewInLog = recordsLog
        let log2 = recordsLog && Self.isLog2(device.activeColorSpace)
        dataQueue.async {
            self.previewFront = front
            self.previewLog = previewInLog
            self.previewLog2 = log2
        }


        let fps = Self.clampFPS(config.fps, format: device.activeFormat)
        do {
            try device.lockForConfiguration()
            let frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            device.videoZoomFactor = Self.clampZoom(Self.zoomFactor(for: config.lens, device: device), device: device)
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }


            if daylightLockOn, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                device.setWhiteBalanceModeLocked(with: Self.clampGains(Self.daylightGains(device), device: device),
                                                 completionHandler: nil)
            }
            let bias = min(max(config.exposureBias, device.minExposureTargetBias), device.maxExposureTargetBias)
            device.setExposureTargetBias(bias, completionHandler: nil)
            device.unlockForConfiguration()
        } catch {}
        exposureBias = config.exposureBias
        recordFPS = isLapse ? 30 : fps
        let startZoom = Double(device.videoZoomFactor) * Self.displayMultiplier(device)

        if !session.isRunning {
            session.startRunning()
        }

        let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let resolution = "\(dimensions.width)x\(dimensions.height)"
        let lenses = Self.lenses(for: device, config: config)
        var titles: [LensChoice: String] = [:]
        for lens in lenses {
            titles[lens] = Self.label(for: lens, device: device)
        }

        let shownLens = singleLens ?? config.lens
        let label = Self.label(for: shownLens, device: device)
        let formatText = "\(Self.resolutionName(dimensions)) · " + (isLapse ? "Time-lapse" : "\(fps) fps")
            + (recordsLog ? (log2 ? " · Log 2" : " · Log") : " · Normal colour")
        let torch = device.hasTorch
        let multiplier = Self.displayMultiplier(device)
        let lowest = Double(device.minAvailableVideoZoomFactor) * multiplier
        let highest = max(lowest, Double(min(device.maxAvailableVideoZoomFactor, 40)) * multiplier)
        DispatchQueue.main.async {
            self.zoomLimits = lowest...highest
            self.activeFPS = isLapse ? 30 : fps
            self.activeLog = recordsLog
            self.activeLog2 = log2
            self.logActive = recordsLog
            self.logNote = logText
            self.flashNote = flashText
            self.deviceLens = singleLens
            self.activeResolution = resolution
            self.availableLenses = lenses
            self.lensTitles = titles
            self.currentLens = shownLens
            self.lensLabel = label
            self.formatLabel = formatText
            self.hasTorch = torch
            self.exposureLocked = false
            self.displayZoom = startZoom
            self.phase = .ready
        }
    }


    private func addMovieOutput() {
        guard session.canAddOutput(movieOutput) else { return }
        session.addOutput(movieOutput)


        if #available(iOS 26.0, *), movieOutput.isDeferredStartSupported {
            movieOutput.isDeferredStartEnabled = false
        }
    }



    private func chooseHEVC() {
        guard let connection = movieOutput.connection(with: .video),
              movieOutput.availableVideoCodecTypes.contains(.hevc) else { return }
        movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: connection)
    }





    func setLens(_ lens: LensChoice) {
        sessionQueue.async {
            guard let device = self.device else { return }
            if let own = Self.singleLens(device), own != lens, own != .front, lens != .front, var config = self.config {
                config.lens = lens
                self.config = config
                DispatchQueue.main.async { self.mainConfig?.lens = lens }
                self.applyConfiguration(config)
                return
            }
            self.jumpZoom(to: lens, device: device)
        }
    }



    func resetZoom(to lens: LensChoice) {
        sessionQueue.async {
            guard let device = self.device else { return }
            self.jumpZoom(to: Self.singleLens(device) ?? lens, device: device)
        }
    }


    private func jumpZoom(to lens: LensChoice, device: AVCaptureDevice) {
        let factor = Self.clampZoom(Self.zoomFactor(for: lens, device: device), device: device)
        do {
            try device.lockForConfiguration()
            device.ramp(toVideoZoomFactor: factor, withRate: 8)
            device.unlockForConfiguration()
        } catch {}
        let label = Self.label(for: lens, device: device)
        let zoom = Double(factor) * Self.displayMultiplier(device)
        DispatchQueue.main.async {
            self.currentLens = lens
            self.lensLabel = label
            self.displayZoom = zoom
        }
    }


    func setZoom(display value: Double) {
        sessionQueue.async {
            guard let device = self.device else { return }
            let multiplier = Self.displayMultiplier(device)
            let factor = Self.clampZoom(CGFloat(value / multiplier), device: device)
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = factor
                device.unlockForConfiguration()
            } catch {}
            let zoom = Double(factor) * multiplier
            DispatchQueue.main.async {
                self.lensLabel = Self.formatZoom(zoom)
                self.currentLens = nil
                self.displayZoom = zoom
            }
        }
    }


    func rampZoom(toDisplay value: Double) {
        sessionQueue.async {
            guard let device = self.device else { return }
            let multiplier = Self.displayMultiplier(device)
            let factor = Self.clampZoom(CGFloat(value / multiplier), device: device)
            do {
                try device.lockForConfiguration()
                device.ramp(toVideoZoomFactor: factor, withRate: 4)
                device.unlockForConfiguration()
            } catch {}
            let zoom = Double(factor) * multiplier
            DispatchQueue.main.async {
                self.lensLabel = Self.formatZoom(zoom)
                self.currentLens = nil
                self.displayZoom = zoom
            }
        }
    }



    func pinchZoom(scale: CGFloat, began: Bool) {
        sessionQueue.async {
            guard let device = self.device else { return }
            if began {
                self.pinchStart = device.videoZoomFactor
            }
            let multiplier = Self.displayMultiplier(device)
            let ceiling = CGFloat(20 / multiplier)
            let factor = min(Self.clampZoom(self.pinchStart * scale, device: device), max(ceiling, device.minAvailableVideoZoomFactor))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = factor
                device.unlockForConfiguration()
            } catch {}
            let zoom = Double(factor) * multiplier
            DispatchQueue.main.async {
                self.lensLabel = Self.formatZoom(zoom)
                self.currentLens = nil
                self.displayZoom = zoom
            }
        }
    }


    func rampZoom(fromDisplay: Double, toDisplay: Double, duration: Double) {
        sessionQueue.async {
            guard let device = self.device else { return }
            let multiplier = Self.displayMultiplier(device)
            let from = Self.clampZoom(CGFloat(fromDisplay / multiplier), device: device)
            let to = Self.clampZoom(CGFloat(toDisplay / multiplier), device: device)
            let doublings = abs(log2(Double(to) / Double(from)))
            let rate = Float(doublings / max(duration, 0.1))
            do {
                try device.lockForConfiguration()
                device.ramp(toVideoZoomFactor: to, withRate: max(rate, 0.05))
                device.unlockForConfiguration()
            } catch {}
            let zoom = Double(to) * multiplier
            DispatchQueue.main.async {
                self.lensLabel = Self.formatZoom(zoom)
                self.displayZoom = zoom
            }
        }
    }




    func focus(at devicePoint: CGPoint, lock: Bool) {
        sessionQueue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                }
                if lock {
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                    if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                } else {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()
            } catch {}
            DispatchQueue.main.async { self.exposureLocked = lock }
        }
    }


    func nudgeExposure(by delta: Float) {
        sessionQueue.async {
            guard let device = self.device else { return }
            let bias = min(max(self.exposureBias + delta, device.minExposureTargetBias), device.maxExposureTargetBias)
            self.exposureBias = bias
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(bias, completionHandler: nil)
                device.unlockForConfiguration()
            } catch {}
        }
    }


    func lockFocusAndExposure() {
        sessionQueue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                }
                if device.isExposureModeSupported(.locked) {
                    device.exposureMode = .locked
                }
                device.unlockForConfiguration()
            } catch {}
            DispatchQueue.main.async { self.exposureLocked = true }
        }
    }


    func resetFocusAndExposure() {
        sessionQueue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch {}
            DispatchQueue.main.async { self.exposureLocked = false }
        }
    }


    func blinkTorch() {
        setTorch(true)
        sessionQueue.asyncAfter(deadline: .now() + 0.25) {
            self.setTorch(false)
        }
    }


    func flickerTorch(seconds: Double = 3) {
        let flashes = Int(seconds / 0.2)
        for index in 0..<flashes {
            sessionQueue.asyncAfter(deadline: .now() + Double(index) * 0.2) {
                self.setTorch(true)
            }
            sessionQueue.asyncAfter(deadline: .now() + Double(index) * 0.2 + 0.1) {
                self.setTorch(false)
            }
        }
    }


    func setPersonFinder(_ finder: PersonFinder?) {
        dataQueue.async {
            self.personFinder = finder
        }
    }


    func setGimbalFeed(_ feed: ((CVPixelBuffer) -> Void)?) {
        dataQueue.async {
            self.gimbalFeed = feed
        }
    }


    var gimbalLens: AVCaptureDevice.DeviceType {
        device?.deviceType ?? .builtInWideAngleCamera
    }

    func setTorch(_ on: Bool) {
        sessionQueue.async {
            guard let device = self.device, device.hasTorch else { return }
            do {
                try device.lockForConfiguration()
                if on {
                    if device.isTorchModeSupported(.on) {
                        device.torchMode = .on
                    }
                } else if device.torchMode != .off {
                    device.torchMode = .off
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }




    static let daylightKelvin: Float = 5600






    func beginTake(reuse: WhiteBalance?, daylight: Bool, lens: LensChoice, completion: @escaping (TakeSettings) -> Void) {
        sessionQueue.async {
            guard let device = self.device else {
                DispatchQueue.main.async { completion(TakeSettings()) }
                return
            }

            let camera = Self.singleLens(device) ?? lens
            var balance: WhiteBalance? = nil
            do {
                try device.lockForConfiguration()
                if device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                    var gains = device.deviceWhiteBalanceGains
                    if daylight {
                        gains = Self.daylightGains(device)
                    } else if let reuse, reuse.lens == camera.rawValue {
                        gains = AVCaptureDevice.WhiteBalanceGains(redGain: reuse.red, greenGain: reuse.green, blueGain: reuse.blue)
                    }


                    if [gains.redGain, gains.greenGain, gains.blueGain].allSatisfy({ $0.isFinite && $0 > 0 }) {
                        gains = Self.clampGains(gains, device: device)
                        device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                        balance = Self.whiteBalance(gains, device: device, lens: camera)
                    }
                } else if device.isWhiteBalanceModeSupported(.locked) {
                    device.whiteBalanceMode = .locked
                    balance = Self.whiteBalance(Self.clampGains(device.deviceWhiteBalanceGains, device: device), device: device, lens: camera)
                }
                device.unlockForConfiguration()
            } catch {}
            let seconds = CMTimeGetSeconds(device.exposureDuration)
            let iso = device.iso
            let aperture = Double(device.lensAperture)
            let settings = TakeSettings(whiteBalance: balance,
                                        iso: iso.isFinite && iso > 0 ? Int(iso.rounded()) : nil,
                                        shutter: seconds.isFinite && seconds > 0 ? seconds : nil,
                                        aperture: aperture.isFinite && aperture > 0 ? aperture : nil)
            DispatchQueue.main.async { completion(settings) }
        }
    }



    func setDaylightLock(_ on: Bool) {
        sessionQueue.async {
            self.daylightLockOn = on
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if on, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                    device.setWhiteBalanceModeLocked(with: Self.clampGains(Self.daylightGains(device), device: device),
                                                     completionHandler: nil)
                } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    static func daylightGains(_ device: AVCaptureDevice) -> AVCaptureDevice.WhiteBalanceGains {
        device.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: daylightKelvin,
                                                                                                tint: 0))
    }


    func endTake() {
        sessionQueue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if self.daylightLockOn, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
                    device.setWhiteBalanceModeLocked(with: Self.clampGains(Self.daylightGains(device), device: device),
                                                     completionHandler: nil)
                } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    static func clampGains(_ gains: AVCaptureDevice.WhiteBalanceGains, device: AVCaptureDevice) -> AVCaptureDevice.WhiteBalanceGains {
        let top = device.maxWhiteBalanceGain
        func clamp(_ value: Float) -> Float { value.isFinite ? min(max(value, 1), top) : 1 }
        return AVCaptureDevice.WhiteBalanceGains(redGain: clamp(gains.redGain), greenGain: clamp(gains.greenGain), blueGain: clamp(gains.blueGain))
    }

    static func whiteBalance(_ gains: AVCaptureDevice.WhiteBalanceGains, device: AVCaptureDevice, lens: LensChoice) -> WhiteBalance {
        let values = device.temperatureAndTintValues(for: gains)
        func whole(_ value: Float) -> Int { value.isFinite ? Int(value.rounded()) : 0 }
        return WhiteBalance(red: gains.redGain, green: gains.greenGain, blue: gains.blueGain,
                            kelvin: whole(values.temperature), tint: whole(values.tint), lens: lens.rawValue)
    }





    func startRecording(to url: URL, hold: PhoneHold, latitude: Double?, longitude: Double?,
                        onFinish: @escaping (RecordingResult?) -> Void) {
        guard phase == .ready else { return }
        finishHandler = onFinish
        elapsed = 0
        phase = .recording
        let interval = mainConfig?.timelapseInterval
        let used: PhoneHold = mainConfig?.lens == .front ? .upright : hold
        activeSideways = used.isSideways
        if mainConfig?.speaksPrompts == true {

            Self.setStereoOrientation(for: used)
        }
        startProblem = nil
        saveProblem = nil
        stoppedByInterruption = false
        rolling = false
        sessionQueue.async {
            self.startCancelled = false
            if let interval {
                self.startLapse(to: url, interval: interval, hold: used, latitude: latitude, longitude: longitude)
            } else if self.recordsLog {
                self.startLog(to: url, hold: used, latitude: latitude, longitude: longitude, triesLeft: 60)
            } else {
                self.startMovie(to: url, hold: used, latitude: latitude, longitude: longitude, triesLeft: 60)
            }
        }
    }



    private func startLog(to url: URL, hold: PhoneHold, latitude: Double?, longitude: Double?, triesLeft: Int) {
        guard !startCancelled else { return }
        guard session.isRunning, session.outputs.contains(logRecorder.videoOutput) else {
            if triesLeft > 0 {
                sessionQueue.asyncAfter(deadline: .now() + 0.1) {
                    self.startLog(to: url, hold: hold, latitude: latitude, longitude: longitude, triesLeft: triesLeft - 1)
                }
            } else {
                DispatchQueue.main.async {
                    self.startProblem = "The camera isn't running."
                    self.deliver(url: nil)
                }
            }
            return
        }
        let sound = session.outputs.contains(logRecorder.audioOutput)
            ? logRecorder.audioOutput.recommendedAudioSettingsForAssetWriter(writingTo: .mov)
            : nil
        let take = LogRecorder.Take(url: url,
                                    transform: CGAffineTransform(rotationAngle: hold.recordingAngle * .pi / 180),
                                    fps: recordFPS,
                                    metadata: Self.locationMetadata(latitude: latitude, longitude: longitude),
                                    audioSettings: sound,
                                    clock: session.synchronizationClock ?? CMClockGetHostTimeClock())
        logRecorder.start(take, onStarted: { [weak self] lag in

            self?.recordingStarted(lag: lag)
        }, onFailed: { [weak self] problem, hadStarted, kept in
            guard let self else { return }
            if hadStarted {
                self.saveProblem = problem
            } else {
                self.startProblem = problem
            }

            self.deliver(url: kept, interrupted: kept != nil)
        })
    }





    private func startMovie(to url: URL, hold: PhoneHold, latitude: Double?, longitude: Double?, triesLeft: Int) {
        guard !startCancelled else { return }
        var problem: String? = "The camera isn't running."
        let connection = movieOutput.connection(with: .video)
        if session.isRunning, session.outputs.contains(movieOutput), let connection, connection.isEnabled, connection.isActive {
            if connection.isVideoRotationAngleSupported(hold.recordingAngle) {
                connection.videoRotationAngle = hold.recordingAngle
            }
            movieOutput.metadata = Self.locationMetadata(latitude: latitude, longitude: longitude)
            let refused = SGCatchException {


                if self.movieOutput.availableVideoCodecTypes.contains(.hevc) {
                    self.movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: connection)
                }
                self.movieOutput.startRecording(to: url, recordingDelegate: self)
            }
            problem = refused.map { Self.shortReason($0.reason ?? $0.name.rawValue) }
        }
        guard let problem else { return }
        if triesLeft > 0 {
            sessionQueue.asyncAfter(deadline: .now() + 0.1) {
                self.startMovie(to: url, hold: hold, latitude: latitude, longitude: longitude, triesLeft: triesLeft - 1)
            }
        } else {
            DispatchQueue.main.async {
                self.startProblem = problem
                self.deliver(url: nil)
            }
        }
    }



    static func shortReason(_ text: String) -> String {
        guard let range = text.range(of: "] ") else { return text }
        return String(text[range.upperBound...])
    }

    func stopRecording() {
        guard phase == .recording else { return }
        phase = .finishing
        ticker?.invalidate()
        ticker = nil
        let isLapse = mainConfig?.timelapseInterval != nil

        let pressed = CMClockGetTime(session.synchronizationClock ?? CMClockGetHostTimeClock())
        sessionQueue.async {
            if isLapse {
                self.finishLapse()
            } else if self.recordsLog {

                self.startCancelled = true
                self.logRecorder.stop(at: pressed) { url, problem in
                    DispatchQueue.main.async {
                        if let problem {
                            self.saveProblem = problem
                        }
                        self.deliver(url: url, interrupted: url != nil && problem != nil)
                    }
                }
            } else if self.movieOutput.isRecording {
                self.movieOutput.stopRecording()
            } else {


                self.startCancelled = true
                self.sessionQueue.asyncAfter(deadline: .now() + 0.5) {
                    if self.movieOutput.isRecording {
                        self.movieOutput.stopRecording()
                    } else {
                        DispatchQueue.main.async { self.deliver(url: nil) }
                    }
                }
            }
        }
    }


    private func recordingStarted(lag: Double = 0) {
        rolling = true
        startTime = CACurrentMediaTime() - lag
        onRecordingStarted?(lag)
        elapsed = 0
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.elapsed = CACurrentMediaTime() - self.startTime
        }
    }

    private func deliver(url: URL?, interrupted: Bool = false) {
        let interrupted = interrupted || stoppedByInterruption
        if stoppedByInterruption, saveProblem == nil {
            saveProblem = "The camera was interrupted (a call, or the app was put away)."
        }
        stoppedByInterruption = false
        rolling = false
        ticker?.invalidate()
        ticker = nil
        let result = url.map {
            RecordingResult(url: $0, fps: activeFPS, resolution: activeResolution, lensLabel: lensLabel, elapsed: elapsed,
                            log: activeLog, log2: activeLog && activeLog2, sideways: activeSideways,
                            interrupted: interrupted)
        }
        phase = .ready
        let handler = finishHandler
        finishHandler = nil
        handler?(result)
    }



    static func prepareMusicAudioSession() {
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try? audio.setActive(true)
        if let builtIn = audio.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? audio.setPreferredInput(builtIn)
        }
    }




    static func preparePromptAudioSession(front: Bool) {
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try? audio.setActive(true)
        let inputs = audio.availableInputs ?? []
        let plugged = inputs.first { $0.portType == .usbAudio || $0.portType == .headsetMic }
        if let input = plugged ?? inputs.first(where: { $0.portType == .builtInMic }) {
            try? audio.setPreferredInput(input)
            if input.portType == .builtInMic {
                prepareStereo(input, front: front)
            }
        }
    }




    static func prepareStereo(_ input: AVAudioSessionPortDescription, front: Bool) {
        let stereo = (input.dataSources ?? []).filter { $0.supportedPolarPatterns?.contains(.stereo) == true }
        let side: AVAudioSession.Orientation = front ? .front : .back
        guard let source = stereo.first(where: { $0.orientation == side }) ?? stereo.first else { return }
        try? source.setPreferredPolarPattern(.stereo)
        try? input.setPreferredDataSource(source)
    }



    static func setStereoOrientation(for hold: PhoneHold) {
        let audio = AVAudioSession.sharedInstance()
        guard audio.currentRoute.inputs.contains(where: { $0.portType == .builtInMic }) else { return }
        let orientation: AVAudioSession.StereoOrientation
        switch hold {
        case .upright: orientation = .portrait
        case .upsideDown: orientation = .portraitUpsideDown
        case .sidewaysLeft: orientation = .landscapeRight
        case .sidewaysRight: orientation = .landscapeLeft
        }
        try? audio.setPreferredInputOrientation(orientation)
    }

    static func locationMetadata(latitude: Double?, longitude: Double?) -> [AVMetadataItem] {
        guard let latitude, let longitude else { return [] }
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataLocationISO6709
        item.dataType = kCMMetadataDataType_QuickTimeMetadataLocation_ISO6709 as String
        item.value = String(format: "%+09.5f%+010.5f/", latitude, longitude) as NSString
        return [item]
    }



    private func startLapse(to url: URL, interval: Double, hold: PhoneHold, latitude: Double?, longitude: Double?) {
        do {
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            var settings = dataOutput.recommendedVideoSettings(forVideoCodecType: .hevc, assetWriterOutputFileType: .mov) ?? [:]
            if settings.isEmpty, let device {
                let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
                settings = [
                    AVVideoCodecKey: AVVideoCodecType.hevc,
                    AVVideoWidthKey: Int(dimensions.width),
                    AVVideoHeightKey: Int(dimensions.height)
                ]
            }
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.expectsMediaDataInRealTime = true


            input.transform = CGAffineTransform(rotationAngle: hold.recordingAngle * .pi / 180)
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
            guard writer.canAdd(input) else { throw CameraError.cannotAdd }
            writer.add(input)
            writer.metadata = Self.locationMetadata(latitude: latitude, longitude: longitude)
            guard writer.startWriting() else { throw writer.error ?? CameraError.cannotAdd }
            writer.startSession(atSourceTime: .zero)
            dataQueue.async {
                self.writer = writer
                self.writerInput = input
                self.adaptor = adaptor
                self.lapseInterval = interval
                self.lapseFrames = 0
                self.lapseLast = .invalid
                self.lapseActive = true
            }
            DispatchQueue.main.async { self.recordingStarted() }
        } catch {
            DispatchQueue.main.async { self.deliver(url: nil) }
        }
    }

    private func finishLapse() {
        dataQueue.async {
            self.lapseActive = false
            guard let writer = self.writer, let input = self.writerInput else {
                DispatchQueue.main.async { self.deliver(url: nil) }
                return
            }
            let frames = self.lapseFrames
            let url = writer.outputURL
            self.writer = nil
            self.writerInput = nil
            self.adaptor = nil
            if frames == 0 {
                writer.cancelWriting()
                DispatchQueue.main.async { self.deliver(url: nil) }
                return
            }
            input.markAsFinished()
            writer.finishWriting {
                let succeeded = writer.status == .completed
                DispatchQueue.main.async { self.deliver(url: succeeded ? url : nil) }
            }
        }
    }







    static func pickDevice(for config: CaptureConfig) -> AVCaptureDevice? {
        if config.lens == .front {
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
        let main = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        if config.fps > 60 {

            return main
        }
        let multi = multiLensCamera()
        if config.zoomsAcrossLenses, let multi {
            return multi
        }
        guard let single = singleCamera(for: config.lens) ?? main else { return multi }
        if config.usesFlash, !single.hasTorch, let multi, multi.hasTorch,
           pickLogFormat(device: multi, fps: config.fps) != nil {
            return multi
        }
        return single
    }


    static func multiLensCamera() -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera]
        for type in types {
            if let device = AVCaptureDevice.default(type, for: .video, position: .back) {
                return device
            }
        }
        return nil
    }


    static func singleCamera(for lens: LensChoice) -> AVCaptureDevice? {
        switch lens {
        case .ultraWide: return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
        case .tele: return AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
        case .wide: return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .front: return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        }
    }


    static func singleLens(_ device: AVCaptureDevice) -> LensChoice? {
        if device.position == .front { return .front }
        switch device.deviceType {
        case .builtInUltraWideCamera: return .ultraWide
        case .builtInTelephotoCamera: return .tele
        case .builtInWideAngleCamera: return .wide
        default: return nil
        }
    }



    static func zoomMultiplier(_ device: AVCaptureDevice) -> Double {
        let own = Double(device.displayVideoZoomFactorMultiplier)
        if own.isFinite, own > 0 {
            return own
        }
        return hasConstituent(device, .builtInUltraWideCamera) ? 0.5 : 1.0
    }


    static let ultraWideZoom: Double = {
        if let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
            return zoomMultiplier(triple)
        }
        if let dualWide = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) {
            return zoomMultiplier(dualWide)
        }
        return 0.5
    }()



    static let teleZoom: Double = {
        if let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back),
           let last = triple.virtualDeviceSwitchOverVideoZoomFactors.last?.doubleValue, last > 0 {
            return last * zoomMultiplier(triple)
        }
        if let dual = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back),
           let first = dual.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue, first > 0 {
            return first
        }
        return 2
    }()


    static func lensZoom(_ lens: LensChoice) -> Double {
        switch lens {
        case .ultraWide: return ultraWideZoom
        case .wide, .front: return 1
        case .tele: return teleZoom
        }
    }


    static func pickFormat(device: AVCaptureDevice, fps: Int) -> AVCaptureDevice.Format? {
        let wanted = Double(fps)
        let eightBit: Set<FourCharCode> = [
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        func topRate(_ format: AVCaptureDevice.Format) -> Double {
            format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 0
        }
        let candidates = device.formats.filter { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let isWidescreen = Int(dimensions.width) * 9 == Int(dimensions.height) * 16
            return eightBit.contains(CMFormatDescriptionGetMediaSubType(format.formatDescription))
                && topRate(format) >= wanted - 0.5
                && isWidescreen
        }
        func score(_ format: AVCaptureDevice.Format) -> Int {
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            var points = 0
            if dimensions.width == 3840 {
                points += 1000
            } else if dimensions.width == 1920 {
                points += 500
            } else {
                points += Int(dimensions.width) / 20
            }
            if format.isVideoStabilizationModeSupported(.cinematicExtended) { points += 40 }
            if !format.isVideoBinned { points += 20 }
            if CMFormatDescriptionGetMediaSubType(format.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange {
                points += 5
            }
            return points
        }
        return candidates.max { score($0) < score($1) }
    }



    static func pickLogFormat(device: AVCaptureDevice, fps: Int) -> AVCaptureDevice.Format? {
        let wanted = Double(fps)
        func topRate(_ format: AVCaptureDevice.Format) -> Double {
            format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 0
        }
        let candidates = device.formats.filter { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let isWidescreen = Int(dimensions.width) * 9 == Int(dimensions.height) * 16
            return logSpace(format) != nil && topRate(format) >= wanted - 0.5 && isWidescreen
        }
        func score(_ format: AVCaptureDevice.Format) -> Int {
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            var points = 0
            if dimensions.width == 3840 {
                points += 1000
            } else if dimensions.width == 1920 {
                points += 500
            } else {
                points += Int(dimensions.width) / 20
            }
            if format.isVideoStabilizationModeSupported(.cinematicExtended) { points += 40 }
            if !format.isVideoBinned { points += 20 }
            if CMFormatDescriptionGetMediaSubType(format.formatDescription) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange {
                points += 5
            }

            if isLog2(logSpace(format) ?? .appleLog) { points += 10 }
            return points
        }
        return candidates.max { score($0) < score($1) }
    }



    static func logSpace(_ format: AVCaptureDevice.Format) -> AVCaptureColorSpace? {
        if #available(iOS 26.0, *), format.supportedColorSpaces.contains(.appleLog2) {
            return .appleLog2
        }
        if format.supportedColorSpaces.contains(.appleLog) {
            return .appleLog
        }
        return nil
    }

    static func isLog2(_ space: AVCaptureColorSpace) -> Bool {
        if #available(iOS 26.0, *) {
            return space == .appleLog2
        }
        return false
    }

    static func isLogSpace(_ space: AVCaptureColorSpace) -> Bool {
        space == .appleLog || isLog2(space)
    }

    static func clampFPS(_ fps: Int, format: AVCaptureDevice.Format) -> Int {
        let ranges = format.videoSupportedFrameRateRanges
        let top = ranges.map { $0.maxFrameRate }.max() ?? 30
        let bottom = ranges.map { $0.minFrameRate }.min() ?? 1
        return Int(min(max(Double(fps), bottom), top).rounded(.down))
    }

    static func stabilisationMode(_ wanted: Stabilisation, format: AVCaptureDevice.Format) -> AVCaptureVideoStabilizationMode {
        let order: [AVCaptureVideoStabilizationMode]
        switch wanted {
        case .off:
            return .off
        case .standard:
            order = [.standard]
        case .cinematic:
            order = [.cinematicExtended, .cinematic, .standard]
        case .strongest:
            order = [.cinematicExtendedEnhanced, .cinematicExtended, .cinematic, .standard]
        }
        return order.first { format.isVideoStabilizationModeSupported($0) } ?? .off
    }

    static func hasConstituent(_ device: AVCaptureDevice, _ type: AVCaptureDevice.DeviceType) -> Bool {
        device.constituentDevices.contains { $0.deviceType == type }
    }



    static func displayMultiplier(_ device: AVCaptureDevice) -> Double {
        if let lens = singleLens(device) {
            return lensZoom(lens)
        }
        return zoomMultiplier(device)
    }

    static func zoomFactor(for lens: LensChoice, device: AVCaptureDevice) -> CGFloat {

        if singleLens(device) != nil {
            return 1
        }
        let switchOvers = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
        let hasUltraWide = hasConstituent(device, .builtInUltraWideCamera)
        switch lens {
        case .ultraWide, .front:
            return 1
        case .wide:
            return hasUltraWide ? (switchOvers.first ?? 2) : 1
        case .tele:
            if hasConstituent(device, .builtInTelephotoCamera), let last = switchOvers.last {
                return last
            }
            return hasUltraWide ? 4 : 2
        }
    }

    static func clampZoom(_ factor: CGFloat, device: AVCaptureDevice) -> CGFloat {
        min(max(factor, device.minAvailableVideoZoomFactor), min(device.maxAvailableVideoZoomFactor, 40))
    }



    static func lenses(for device: AVCaptureDevice, config: CaptureConfig) -> [LensChoice] {
        guard config.lens != .front, config.fps <= 60 else { return [] }
        var lenses: [LensChoice] = []
        if singleLens(device) == nil {
            if hasConstituent(device, .builtInUltraWideCamera) { lenses.append(.ultraWide) }
            lenses.append(.wide)
            if hasConstituent(device, .builtInTelephotoCamera) { lenses.append(.tele) }
        } else {
            if singleCamera(for: .ultraWide) != nil { lenses.append(.ultraWide) }
            lenses.append(.wide)
            if singleCamera(for: .tele) != nil { lenses.append(.tele) }
        }
        return lenses.count > 1 ? lenses : []
    }

    static func label(for lens: LensChoice, device: AVCaptureDevice) -> String {
        if lens == .front { return "Front" }
        if singleLens(device) != nil {
            return formatZoom(lensZoom(lens))
        }
        return formatZoom(Double(zoomFactor(for: lens, device: device)) * displayMultiplier(device))
    }

    static func formatZoom(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() ? "\(Int(rounded))x" : String(format: "%.1fx", rounded)
    }

    static func resolutionName(_ dimensions: CMVideoDimensions) -> String {
        switch dimensions.width {
        case 3840: return "4K"
        case 1920: return "1080p"
        case 1280: return "720p"
        default: return "\(dimensions.width)×\(dimensions.height)"
        }
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async { self.recordingStarted() }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        var succeeded = true
        if let error = error as NSError? {
            succeeded = (error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
            if succeeded {

                let reason = error.localizedFailureReason ?? error.localizedDescription
                DispatchQueue.main.async {
                    self.saveProblem = reason
                    self.deliver(url: outputFileURL, interrupted: true)
                }
                return
            }
        }
        guard succeeded else {

            let reason = (error as NSError?).map { $0.localizedFailureReason ?? $0.localizedDescription }
            Salvage.keepOrSetAside(outputFileURL) { kept in
                DispatchQueue.main.async {
                    self.saveProblem = reason
                    self.deliver(url: kept, interrupted: kept != nil)
                }
            }
            return
        }
        DispatchQueue.main.async { self.deliver(url: outputFileURL) }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let frame = CMSampleBufferGetImageBuffer(sampleBuffer) {
            LookRenderer.shared.renderPreview(frame, orientation: Self.upright(connection, front: previewFront), log: previewLog,
                                              log2: previewLog2)
            if output === previewOutput, let finder = personFinder {
                finder.process(frame)
            }
            if output === previewOutput, let feed = gimbalFeed {
                feed(frame)
            }
        }
        guard output === dataOutput, lapseActive, let input = writerInput, let adaptor else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if lapseLast.isValid, CMTimeGetSeconds(CMTimeSubtract(time, lapseLast)) < lapseInterval {
            return
        }
        guard input.isReadyForMoreMediaData, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        if adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: lapseFrames, timescale: 30)) {
            lapseFrames += 1
            lapseLast = time
        }
    }



    static func upright(_ connection: AVCaptureConnection, front: Bool) -> CGImagePropertyOrientation {
        if abs(connection.videoRotationAngle - 90) < 1 {
            return front ? .upMirrored : .up
        }
        return front ? .leftMirrored : .right
    }
}
