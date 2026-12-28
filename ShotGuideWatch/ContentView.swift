import SwiftUI





struct ContentView: View {
    @ObservedObject private var link = PhoneLink.shared

    var body: some View {

        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Group {
                if link.phase == "guiding" || link.phase == "inPlace" {
                    screen
                } else {
                    Button(action: link.shutter) {
                        screen
                    }
                    .buttonStyle(.plain)
                    .handGestureShortcut(.primaryAction)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { link.hello() }
    }

    private var screen: some View {
        GeometryReader { geo in
            content(in: geo.size)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func content(in area: CGSize) -> some View {
        if let image = link.preview, link.previewIsLive {
            ZStack {
                picture(image, in: area)
                VStack(spacing: 0) {
                    top
                    Spacer(minLength: 0)
                    bottom
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 10)
                if link.phase == "counting", let n = link.count {
                    Text("\(n)")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .frame(width: 84, height: 84)
                        .background(Color.black.opacity(0.4), in: Circle())
                        .overlay(Circle().stroke(Color.orange, lineWidth: 4))
                        .allowsHitTesting(false)
                }
            }
        } else {
            waiting
        }
    }





    private func picture(_ image: UIImage, in area: CGSize) -> some View {
        let rect = fill(image.size, in: area, keeping: link.target)
        return ZStack {
            Image(uiImage: image)
                .resizable()
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .accessibilityLabel("What the phone is filming")
            boxes(in: rect)
        }
        .frame(width: area.width, height: area.height)
        .clipped()
    }

    private func fill(_ image: CGSize, in area: CGSize, keeping focus: CGRect?) -> CGRect {
        guard image.width > 0, image.height > 0 else { return CGRect(origin: .zero, size: area) }
        let scale = max(area.width / image.width, area.height / image.height)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        var x = (area.width - size.width) / 2
        var y = (area.height - size.height) / 2
        if let focus {
            x = min(0, max(area.width - size.width, area.width / 2 - focus.midX * size.width))
            y = min(0, max(area.height - size.height, area.height / 2 - focus.midY * size.height))
        }
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }


    @ViewBuilder
    private func boxes(in frame: CGRect) -> some View {
        let inPlace = link.phase == "inPlace"
        if let target = link.target {
            let r = place(target, in: frame)
            RoundedRectangle(cornerRadius: 3)
                .stroke(inPlace ? Color.green : Color.orange,
                        style: StrokeStyle(lineWidth: 2, dash: inPlace ? [] : [5, 3]))
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
                .allowsHitTesting(false)
        }
        if let you = link.you, !inPlace {
            let r = place(you, in: frame)
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.white, lineWidth: 2)
                .frame(width: r.width, height: r.height)
                .position(x: r.midX, y: r.midY)
                .allowsHitTesting(false)
        }
    }

    private func place(_ box: CGRect, in frame: CGRect) -> CGRect {
        CGRect(x: frame.minX + box.minX * frame.width, y: frame.minY + box.minY * frame.height,
               width: max(4, box.width * frame.width), height: max(4, box.height * frame.height))
    }

    private var waiting: some View {
        VStack(spacing: 6) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 34))
                .foregroundStyle(.orange)
            Text(link.reachable ? "Open a shot's camera on your phone" : "Open Shot Guide on your phone")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }




    private var top: some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(link.phase == "recording" ? Color.red : Color.white)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.4), in: Capsule())
            Spacer(minLength: 0)
        }
        .allowsHitTesting(false)
    }

    private var title: String {
        if link.phase == "recording" {
            let clock = time(link.elapsed ?? 0)
            return link.planned.map { "● \(clock) / \(time($0))" } ?? "● \(clock)"
        }
        return link.creative ?? link.shot ?? "Shot Guide"
    }

    @ViewBuilder
    private var bottom: some View {
        switch link.phase {
        case "inPlace":
            Button(action: link.shutter) {
                Label("Record", systemImage: "record.circle")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity)
            }
            .tint(.red)
            .buttonStyle(.borderedProminent)
            .opacity(0.88)
            .handGestureShortcut(.primaryAction)
        case "guiding":
            panel(main: link.steps ?? short(link.hint) ?? "Walk into the frame",
                  small: "Record shows when you're there", still: true)
        case "finding":
            panel(main: short(link.hint) ?? "Finding you", small: nil, still: false, size: link.size)
        case "counting":
            panel(main: "Got you · hold still", small: nil, colour: .green, still: false)
        case "recording":
            panel(main: "Tap to stop", small: tracking, colour: .orange, still: false)
        default:
            panel(main: "Tap to start", small: tracking ?? link.battery.map { "Phone battery \($0)%" },
                  colour: .orange, still: true, smallWarns: (link.battery ?? 100) < 20 && tracking == nil)
        }
    }


    private func panel(main: String, small: String?, colour: Color = .white, still: Bool, size: Double? = nil,
                       smallWarns: Bool = false) -> some View {
        HStack(spacing: 8) {
            if still, link.creative != nil, let image = link.creativeStill {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 22, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.orange, lineWidth: 1.5))
                    .accessibilityLabel("The creative shot to aim for")
            }
            VStack(spacing: 2) {
                Text(main)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(colour)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let small {
                    Text(small)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(smallWarns ? Color.red : (small.hasPrefix("Gimbal tracking") ? .yellow : .white.opacity(0.75)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if let size {
                    sizeBar(size)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
        .allowsHitTesting(false)
    }


    private var tracking: String? {
        guard let gimbal = link.gimbal, gimbal.hasPrefix("Tracking") else { return nil }
        return "Gimbal tracking"
    }


    private func sizeBar(_ size: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule().fill(Color.white)
                    .frame(width: geo.size.width * min(1, max(0.03, size / 1.5)))
                Rectangle().fill(Color.orange)
                    .frame(width: 2, height: 12)
                    .offset(x: geo.size.width / 1.5 - 1)
            }
        }
        .frame(width: 120, height: 6)
    }


    private func short(_ hint: String?) -> String? {
        guard let hint else { return nil }
        if hint.hasPrefix("Come a little closer") { return "Come closer" }
        if hint.hasPrefix("Step back") { return "Step back" }
        if hint.hasPrefix("Stand in the middle") { return "Stand in the middle" }
        return hint.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    private func time(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
