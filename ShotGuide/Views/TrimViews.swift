import AVFoundation
import ImageIO
import SwiftUI
import UIKit




final class TrimModel: ObservableObject {

    static let shortest: Double = 1

    static let stripCount = 10

    let url: URL
    let isLog: Bool

    let isLog2: Bool
    let player: AVPlayer

    let latestStart: Double?
    let earliestEnd: Double?

    @Published private(set) var ready = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var start: Double = 0
    @Published private(set) var end: Double = 0

    @Published private(set) var position: Double = 0
    @Published private(set) var frames: [UIImage?] = Array(repeating: nil, count: TrimModel.stripCount)

    @Published private(set) var orientation: CGImagePropertyOrientation = .right

    @Published private(set) var wide = false

    private var keyframes: [CMTime] = []
    private var bytes: Int64 = 0
    private var observer: Any?

    private var holding = false


    init(url: URL, clip: Clip, player: AVPlayer? = nil) {
        self.url = url
        isLog = clip.isLog
        isLog2 = clip.isLog2
        self.player = player ?? AVPlayer(playerItem: AVPlayerItem(url: url))
        let limits = clip.trimLimits
        latestStart = limits.latestStart
        earliestEnd = limits.earliestEnd

        self.player.actionAtItemEnd = .none
    }

    deinit {
        if let observer {
            player.removeTimeObserver(observer)
        }
    }




    var isTrimmed: Bool {
        ready && (start > 0.05 || end < duration - 0.05)
    }

    var keptSeconds: Double {
        max(end - cut.startSeconds, 0)
    }


    var keptBytes: Int64 {
        guard duration > 0 else { return bytes }
        return Int64(Double(bytes) * min(keptSeconds / duration, 1))
    }

    var savedBytes: Int64 {
        max(bytes - keptBytes, 0)
    }


    var cut: TrimCut {
        let first = ClipTrimmer.keyframe(atOrBefore: start, in: keyframes)
        let last: CMTime? = end >= duration - 0.05 ? nil : CMTime(seconds: end, preferredTimescale: 60_000)
        return TrimCut(start: first, end: last, fileBytes: bytes > 0 ? bytes : nil)
    }



    @MainActor
    func load(cube: CubeLUT?, autoplay: Bool) async {
        guard !ready else { return }
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let length = try? await asset.load(.duration), CMTimeGetSeconds(length).isFinite,
              CMTimeGetSeconds(length) > 0 else { return }
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let transform = try? await track.load(.preferredTransform),
           let size = try? await track.load(.naturalSize) {
            orientation = MaskMaker.orientation(of: transform)
            let shown = size.applying(transform)
            wide = abs(shown.width) > abs(shown.height)
        }
        keyframes = await ClipTrimmer.keyframes(of: url)
        bytes = Int64(TripStore.fileSize(url) ?? 0)
        duration = CMTimeGetSeconds(length)
        start = 0
        end = duration
        ready = true
        watch()
        if autoplay {
            player.play()
        }

        for index in 0..<Self.stripCount {
            let seconds = duration * (Double(index) + 0.5) / Double(Self.stripCount)
            let time = duration > 20
                ? ClipTrimmer.keyframe(atOrBefore: seconds, in: keyframes)
                : CMTime(seconds: seconds, preferredTimescale: 60_000)
            frames[index] = await Thumbnails.frame(url, at: time, isLog: isLog, cube: cube?.forLog2(isLog2))
        }
    }

    private func watch() {
        guard observer == nil else { return }
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            self?.tick(CMTimeGetSeconds(time))
        }
    }


    private func tick(_ now: Double) {
        guard now.isFinite, !holding else { return }
        position = now
        if player.rate > 0 && (now >= end - 0.03 || now < start - 0.25) {
            seek(to: start, exactly: true)
        }
    }




    func moveStart(to seconds: Double) {
        guard ready else { return }
        hold()
        var limit = end - Self.shortest
        if let latestStart {
            limit = min(limit, latestStart)
        }
        start = min(max(seconds, 0), max(limit, 0))
        show(start)
    }


    func moveEnd(to seconds: Double) {
        guard ready else { return }
        hold()
        var limit = start + Self.shortest
        if let earliestEnd {
            limit = max(limit, earliestEnd)
        }
        end = max(min(seconds, duration), min(limit, duration))
        show(end)
    }


    func letGo() {
        guard ready else { return }
        holding = false
        start = cut.startSeconds
        seek(to: start, exactly: true)
        position = start
        player.play()
    }


    func reset() {
        guard ready else { return }
        holding = false
        start = 0
        end = duration
        seek(to: 0, exactly: true)
        position = 0
        player.play()
    }

    func togglePlay() {
        if player.rate > 0 {
            player.pause()
        } else {
            if position < start || position >= end - 0.05 {
                seek(to: start, exactly: true)
            }
            player.play()
        }
    }

    private func hold() {
        if !holding {
            holding = true
            player.pause()
        }
    }

    private func show(_ seconds: Double) {
        position = seconds

        seek(to: seconds, exactly: false)
    }

    private func seek(to seconds: Double, exactly: Bool) {
        let tolerance = exactly ? CMTime.zero : CMTime(seconds: 0.08, preferredTimescale: 600)
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 60_000), toleranceBefore: tolerance,
                    toleranceAfter: tolerance)
    }
}


struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerSurfaceView {
        let view = PlayerSurfaceView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerSurfaceView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

final class PlayerSurfaceView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {

        layer as! AVPlayerLayer
    }
}



struct TrimBar: View {
    @ObservedObject var model: TrimModel

    private let height: CGFloat = 52
    private let handle: CGFloat = 18


    @State private var startOrigin: Double? = nil
    @State private var endOrigin: Double? = nil

    var body: some View {
        GeometryReader { geometry in
            let span = max(geometry.size.width - handle * 2, 1)
            let length = max(model.duration, 0.001)
            let secondsPerPoint = length / Double(span)
            let startX = handle + CGFloat(model.start / length) * span
            let endX = handle + CGFloat(model.end / length) * span
            let playX = handle + CGFloat(min(max(model.position, 0), length) / length) * span
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(0..<model.frames.count, id: \.self) { index in
                        frameCell(model.frames[index])
                            .frame(width: span / CGFloat(model.frames.count), height: height)
                            .clipped()
                    }
                }
                .frame(width: span, height: height)
                .offset(x: handle)
                Rectangle()
                    .fill(Color.black.opacity(0.62))
                    .frame(width: max(startX - handle, 0), height: height)
                    .offset(x: handle)
                Rectangle()
                    .fill(Color.black.opacity(0.62))
                    .frame(width: max(handle + span - endX, 0), height: height)
                    .offset(x: endX)
                VStack(spacing: 0) {
                    Rectangle().fill(Color.yellow).frame(height: 3)
                    Spacer(minLength: 0)
                    Rectangle().fill(Color.yellow).frame(height: 3)
                }
                .frame(width: max(endX - startX, 0), height: height)
                .offset(x: startX)
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2, height: height + 8)
                    .shadow(radius: 1)
                    .offset(x: playX - 1, y: -4)
                handleView(leading: true)
                    .offset(x: startX - handle)
                    .gesture(startDrag(secondsPerPoint: secondsPerPoint))
                handleView(leading: false)
                    .offset(x: endX)
                    .gesture(endDrag(secondsPerPoint: secondsPerPoint))
            }
        }
        .frame(height: height)
        .opacity(model.ready ? 1 : 0.4)
        .allowsHitTesting(model.ready)
    }

    @ViewBuilder
    private func frameCell(_ image: UIImage?) -> some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(Color.white.opacity(0.08))
        }
    }

    private func handleView(leading: Bool) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: leading ? 6 : 0, bottomLeadingRadius: leading ? 6 : 0,
                               bottomTrailingRadius: leading ? 0 : 6, topTrailingRadius: leading ? 0 : 6)
            .fill(Color.yellow)
            .overlay {
                Image(systemName: leading ? "chevron.compact.left" : "chevron.compact.right")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(Color.black.opacity(0.7))
            }
            .frame(width: handle, height: height)
            .contentShape(Rectangle().inset(by: -12))
            .accessibilityLabel(leading ? "Start of the trim" : "End of the trim")
    }

    private func startDrag(secondsPerPoint: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let origin = startOrigin ?? model.start
                if startOrigin == nil {
                    startOrigin = origin
                }
                model.moveStart(to: origin + Double(value.translation.width) * secondsPerPoint)
            }
            .onEnded { _ in
                startOrigin = nil
                model.letGo()
            }
    }

    private func endDrag(secondsPerPoint: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let origin = endOrigin ?? model.end
                if endOrigin == nil {
                    endOrigin = origin
                }
                model.moveEnd(to: origin + Double(value.translation.width) * secondsPerPoint)
            }
            .onEnded { _ in
                endOrigin = nil
                model.letGo()
            }
    }
}



struct TrimEditor: View {
    @ObservedObject var model: TrimModel

    var showsPicture = true

    var problem: String? = nil

    var trimAction: (() -> Void)? = nil
    var working = false
    var onReset: () -> Void = {}

    @EnvironmentObject var looks: LookLibrary

    @AppStorage("trimLoopSound") private var sound = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsPicture {
                picture
            }
            if !model.ready || model.duration >= 2 {
                TrimBar(model: model)
                readout
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.orange)
            }
            if let trimAction, model.isTrimmed {
                Button(action: trimAction) {
                    Label(working ? "Trimming…" : "Trim it to \(String(format: "%.1f", model.keptSeconds)) s",
                          systemImage: "scissors")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(working)
            }
        }
        .task(id: ObjectIdentifier(model)) {
            if showsPicture {
                model.player.isMuted = !sound
            }
            await model.load(cube: looks.gradingCube, autoplay: showsPicture)
        }
        .onChange(of: sound) { _, value in
            if showsPicture {
                model.player.isMuted = !value
            }
        }
        .onDisappear {
            if showsPicture {
                model.player.pause()
            }
        }
    }

    private var picture: some View {
        Group {
            if model.isLog {
                LookPlayer(player: model.player, orientation: model.orientation, log2: model.isLog2)
            } else {
                PlayerSurface(player: model.player)
            }
        }
        .aspectRatio(model.wide ? 16.0 / 9.0 : 9.0 / 16.0, contentMode: .fit)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .topLeading) {
            if model.isLog {
                Text("LOG · \(lookName.uppercased())")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(10)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
                sound.toggle()
            } label: {
                Image(systemName: sound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(9)
                    .background(.black.opacity(0.55), in: Circle())
            }
            .padding(10)
            .accessibilityLabel(sound ? "Turn the sound off" : "Turn the sound on")
        }
        .contentShape(Rectangle())
        .onTapGesture { model.togglePlay() }
        .frame(maxHeight: model.wide ? 220 : 380)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("The take, playing. Tap to pause.")
    }

    private var lookName: String {
        looks.selected.isAsRecorded ? "as recorded" : looks.selected.name
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if model.isTrimmed {
                Text("Keeping \(Self.seconds(model.keptSeconds)) of \(Self.seconds(model.duration)) s · saves about "
                     + ClipTrimmer.sizeText(model.savedBytes))
            } else {
                Text("Drag either end in to trim it.")
            }
            Spacer(minLength: 0)
            if model.isTrimmed && !working {
                Button("Reset") {
                    model.reset()
                    onReset()
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .font(.footnote.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    static func seconds(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
