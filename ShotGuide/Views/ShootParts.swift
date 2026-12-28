import AVFoundation
import SwiftUI



enum ShootStyle {
    static let card = Color(white: 0.11)
    static let raised = Color(white: 0.17)
    static let soft = Color(red: 1, green: 0.8, blue: 0.5)
    static let corner: CGFloat = 22
}


struct MainButton: View {
    let title: String
    var symbol: String? = nil
    var quiet = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(quiet ? ShootStyle.raised : Color.orange, in: Capsule())
            .foregroundStyle(quiet ? Color.white : Color.black)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}


struct QuickCaptureButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.white)
                    .frame(width: 11, height: 11)
                    .padding(6)
                    .background(Color.red, in: Circle())
                Text("Quick capture")
                    .font(.title3.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Color.orange, in: Capsule())
            .foregroundStyle(Color.black)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the camera straight away")
    }
}


struct RecordCorner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color.red)
                .frame(width: 42, height: 42)
                .padding(11)
                .background(ShootStyle.card, in: Circle())
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Quick capture")
    }
}


struct ChoiceChip: View {
    let title: String
    var symbol: String? = nil
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
                    .fontWeight(on ? .semibold : .regular)
            }
            .font(.body)
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .background(on ? Color.orange.opacity(0.22) : ShootStyle.card, in: Capsule())
            .overlay(Capsule().strokeBorder(on ? Color.orange : Color.clear, lineWidth: 1.5))
            .foregroundStyle(Color.white)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}


struct CardRow: View {
    let symbol: String
    let title: String
    var line: String? = nil

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                if let line {
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(ShootStyle.card, in: RoundedRectangle(cornerRadius: ShootStyle.corner))
        .contentShape(Rectangle())
    }
}


struct ShotPicture: View {
    let shot: CatalogueShot?
    @EnvironmentObject var packs: PackStore
    @State private var image: UIImage? = nil

    var body: some View {
        Color(white: 0.15)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: Self.symbol(for: shot))
                        .font(.title2)
                        .foregroundStyle(Color.orange.opacity(0.7))
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: "\(shot?.id ?? "") \(packs.packVersion ?? "")") {
                image = nil
                guard let shot, let url = packs.thumbURL(for: shot) else { return }
                image = await Self.load(url)
            }
    }

    static func symbol(for shot: CatalogueShot?) -> String {
        guard let shot else { return "video.fill" }
        switch shot.setup {
        case "tripod": return "figure.stand"
        case "gimbal": return "figure.walk.motion"
        default: return "video.fill"
        }
    }

    private static let cache = NSCache<NSURL, UIImage>()

    private static func load(_ url: URL) async -> UIImage? {
        if let kept = cache.object(forKey: url as NSURL) {
            return kept
        }
        let read = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
            return image.preparingForDisplay() ?? image
        }.value
        if let read {
            cache.setObject(read, forKey: url as NSURL)
        }
        return read
    }
}



struct ReferencePlayer: UIViewRepresentable {
    let url: URL
    let playing: Bool
    let halfSpeed: Bool

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
        var url: URL? = nil
        private var player: AVQueuePlayer? = nil
        private var looper: AVPlayerLooper? = nil

        func show(_ url: URL, playing: Bool, halfSpeed: Bool) {
            if self.url != url {
                stop()
                self.url = url
                let player = AVQueuePlayer()
                player.isMuted = true
                player.volume = 0
                player.preventsDisplaySleepDuringVideoPlayback = false
                player.allowsExternalPlayback = false
                looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
                self.player = player
                playerLayer?.player = player
                playerLayer?.videoGravity = .resizeAspect
            }
            player?.defaultRate = halfSpeed ? 0.5 : 1
            player?.rate = playing ? (halfSpeed ? 0.5 : 1) : 0
        }

        func stop() {
            player?.pause()
            looper?.disableLooping()
            looper = nil
            playerLayer?.player = nil
            player = nil
            url = nil
        }
    }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Reference clip"
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        view.show(url, playing: playing, halfSpeed: halfSpeed)
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) {
        view.stop()
    }
}


enum ShootWords {
    static func setup(_ item: ShootItem) -> String {
        if item.propPhone { return "Prop the phone up" }
        return setup(item.setup)
    }

    static func setup(_ setup: String) -> String {
        switch setup {
        case "tripod": return "Tripod"
        case "gimbal": return "Gimbal"
        case "mounted": return "On a mount"
        default: return "In your hand"
        }
    }

    static func setupSymbol(_ setup: String) -> String {
        switch setup {
        case "tripod": return "camera.on.rectangle"
        case "gimbal": return "gyroscope"
        case "mounted": return "bicycle"
        default: return "hand.raised.fill"
        }
    }

    static func level(_ level: String) -> String {
        switch level {
        case "essential": return "Essential"
        case "creative": return "Creative"
        default: return "Supporting"
        }
    }


    static func length(_ item: ShootItem, _ resolved: ResolvedShot?) -> String? {
        if let seconds = item.recordS, seconds > 0 {
            return "Film for \(Int(seconds)) s"
        }
        guard let record = resolved?.shot.record, !record.isEmpty else { return nil }
        return record
    }
}
