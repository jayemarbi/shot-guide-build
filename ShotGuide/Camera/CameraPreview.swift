import AVFoundation
import AVKit
import SwiftUI
import UIKit

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }




    let lookLayer = LookRenderer.makeLayer(filling: true)

    var previewLayer: AVCaptureVideoPreviewLayer {

        layer as! AVCaptureVideoPreviewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.addSublayer(lookLayer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        layer.addSublayer(lookLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lookLayer.frame = bounds
        CATransaction.commit()
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        LookRenderer.shared.attachPreview(lookLayer, pixelSize: size)
    }
}




struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    var hold: PhoneHold = .upright
    var onTap: (CGPoint, CGPoint) -> Void
    var onHold: (CGPoint, CGPoint) -> Void
    var onDrag: (CGFloat) -> Void
    var onButton: () -> Void

    var onSecondaryButton: () -> Void

    var onPinch: (CGFloat, UIGestureRecognizer.State) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill

        let coordinator = context.coordinator
        coordinator.view = view

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.tapped(_:)))
        view.addGestureRecognizer(tap)
        let hold = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.held(_:)))
        hold.minimumPressDuration = 0.6
        view.addGestureRecognizer(hold)
        let drag = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.dragged(_:)))

        drag.maximumNumberOfTouches = 1
        view.addGestureRecognizer(drag)
        let pinch = UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.pinched(_:)))
        view.addGestureRecognizer(pinch)

        let buttons = AVCaptureEventInteraction(
            primary: { event in
                if event.phase == .ended {
                    coordinator.parent.onButton()
                }
            },
            secondary: { event in
                if event.phase == .ended {
                    coordinator.parent.onSecondaryButton()
                }
            })
        view.addInteraction(buttons)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.parent = self
        uiView.setNeedsLayout()
    }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        weak var view: PreviewView?

        init(parent: CameraPreview) {
            self.parent = parent
        }

        private func points(for gesture: UIGestureRecognizer) -> (view: CGPoint, device: CGPoint)? {
            guard let view else { return nil }
            let location = gesture.location(in: view)
            return (location, view.previewLayer.captureDevicePointConverted(fromLayerPoint: location))
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let point = points(for: gesture) else { return }
            parent.onTap(point.view, point.device)
        }

        @objc func held(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let point = points(for: gesture) else { return }
            parent.onHold(point.view, point.device)
        }

        @objc func dragged(_ gesture: UIPanGestureRecognizer) {
            guard let view else { return }
            let translation = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)

            let towardsBottom: CGFloat
            switch parent.hold {
            case .upright: towardsBottom = translation.y
            case .sidewaysLeft: towardsBottom = -translation.x
            case .sidewaysRight: towardsBottom = translation.x
            case .upsideDown: towardsBottom = -translation.y
            }
            parent.onDrag(towardsBottom)
        }

        @objc func pinched(_ gesture: UIPinchGestureRecognizer) {
            parent.onPinch(gesture.scale, gesture.state)
        }
    }
}
