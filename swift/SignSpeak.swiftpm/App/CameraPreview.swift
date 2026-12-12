import AVFoundation
import SwiftUI

/// Live, mirrored camera preview (like a mirror), with the tracked hand points on top.
struct CameraPreview: View {
    @ObservedObject var tracker: CameraTracker
    var showPoints = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                PreviewLayerView(tracker: tracker)
                if showPoints {
                    Canvas { context, size in
                        let fill = fillRect(image: tracker.imageSize, in: size)
                        for p in tracker.handPoints {
                            // Mirror x to match the preview.
                            let x = fill.minX + (1 - p.x) * fill.width
                            let y = fill.minY + p.y * fill.height
                            context.fill(Path(ellipseIn: CGRect(x: x - 3.5, y: y - 3.5, width: 7, height: 7)),
                                         with: .color(Theme.success.opacity(0.9)))
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityLabel("Your camera, mirrored")
    }

    /// Where an aspect-filled image lands inside `size`.
    private func fillRect(image: CGSize, in size: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0 else { return CGRect(origin: .zero, size: size) }
        let scale = max(size.width / image.width, size.height / image.height)
        let w = image.width * scale, h = image.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}

private struct PreviewLayerView: UIViewRepresentable {
    let tracker: CameraTracker

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.backgroundColor = .black
        view.previewLayer.session = tracker.session
        view.previewLayer.videoGravity = .resizeAspectFill
        tracker.attach(previewLayer: view.previewLayer)
        return view
    }

    func updateUIView(_ uiView: LayerView, context: Context) {}
}
