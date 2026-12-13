import AVFoundation
import SwiftUI
import Vision

/// Front camera + Apple Vision body and hand pose, all on device.
/// Every ~66 ms (about 15 fps, like the web app) it turns a camera frame into
/// one 225-value landmark frame for the sign model.
final class CameraTracker: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Status: Equatable {
        case idle, starting, running
        case denied
        case unavailable(String)
    }

    // Published on the main thread.
    @Published private(set) var status: Status = .idle
    /// Hands Vision found in the latest frame (0–2).
    @Published private(set) var handCount = 0
    /// Whether the latest frame had the signer's shoulders (needed to check signs).
    @Published private(set) var bodyInFrame = false
    /// Hand points in the camera image (top-left origin, un-mirrored, 0–1), for the overlay.
    @Published private(set) var handPoints: [CGPoint] = []
    /// Camera image size after rotation, for laying out the overlay.
    @Published private(set) var imageSize = CGSize(width: 4, height: 3)

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.signspeak.camera", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private var configured = false
    private var lastProcessed: CFTimeInterval = 0
    private let frameInterval: CFTimeInterval = 0.066
    private let bodyRequest = VNDetectHumanBodyPoseRequest()
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()
    private var rotation: AVCaptureDevice.RotationCoordinator?
    /// Latest capture rotation, kept so it can be applied once the output exists. Only touched on `queue`.
    private var captureAngle: CGFloat?
    private var rotationObserver: NSKeyValueObservation?

    // Recording state, only touched on `queue`.
    private var recording: LandmarkClip?
    private var recordStarted: CFTimeInterval = 0

    static var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }

    // MARK: Start / stop

    func start() {
        guard status != .running, status != .starting else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            status = .starting
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted { self.configureAndRun() } else { self.status = .denied }
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async {
                self.status = .idle
                self.handCount = 0
                self.handPoints = []
            }
        }
    }

    private func configureAndRun() {
        status = .starting
        queue.async {
            if !self.configured {
                if let problem = self.configure() {
                    DispatchQueue.main.async { self.status = .unavailable(problem) }
                    return
                }
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { self.status = self.session.isRunning ? .running : .unavailable("The camera didn't start.") }
        }
    }

    /// Returns a problem description, or nil when ready.
    private func configure() -> String? {
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video)
        guard let device else { return "No camera on this device." }
        self.device = device
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // 4:3 at 640×480, like the web app's webcam request.
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            return "The camera is busy or not allowed."
        }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return "The camera output isn't available." }
        session.addOutput(output)
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            // Un-mirrored frames, like the recorded training videos and the web app.
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        applyCaptureAngle()
        return nil
    }

    /// The preview layer and the frames the model sees both follow the device's rotation.
    func attach(previewLayer: AVCaptureVideoPreviewLayer) {
        guard let device = device
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(for: .video) else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotation = coordinator
        let apply = { [weak self, weak previewLayer] in
            guard let self else { return }
            let previewAngle = coordinator.videoRotationAngleForHorizonLevelPreview
            if let c = previewLayer?.connection, c.isVideoRotationAngleSupported(previewAngle) { c.videoRotationAngle = previewAngle }
            let captureAngle = coordinator.videoRotationAngleForHorizonLevelCapture
            self.queue.async {
                self.captureAngle = captureAngle
                self.applyCaptureAngle()
            }
        }
        apply()
        rotationObserver = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.new]) { _, _ in
            DispatchQueue.main.async { apply() }
        }
    }

    private func applyCaptureAngle() {
        guard let angle = captureAngle, let c = output.connection(with: .video), c.isVideoRotationAngleSupported(angle) else { return }
        c.videoRotationAngle = angle
    }

    // MARK: Recording

    func beginRecording() {
        queue.async {
            self.recording = LandmarkClip()
            self.recordStarted = CACurrentMediaTime()
        }
    }

    /// Ends the take and returns it with its frame rate.
    func endRecording(_ done: @escaping (LandmarkClip, Double?) -> Void) {
        queue.async {
            let clip = self.recording ?? LandmarkClip()
            let seconds = CACurrentMediaTime() - self.recordStarted
            self.recording = nil
            let fps = clip.frames >= 2 && seconds > 0 ? Double(clip.frames) / seconds : nil
            DispatchQueue.main.async { done(clip, fps) }
        }
    }

    func cancelRecording() { queue.async { self.recording = nil } }

    // MARK: Frames

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastProcessed >= frameInterval * 0.9 else { return }
        lastProcessed = now
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let width = Double(CVPixelBufferGetWidth(pixels)), height = Double(CVPixelBufferGetHeight(pixels))
        let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:])
        do {
            try handler.perform([bodyRequest, handRequest])
        } catch {
            return
        }
        let mapped = Self.map(body: bodyRequest.results ?? [], hands: handRequest.results ?? [], width: width, height: height)
        if let frame = mapped.frame, recording != nil {
            recording?.append(frame)
        }
        let size = CGSize(width: width, height: height)
        DispatchQueue.main.async {
            self.handCount = mapped.hands
            self.bodyInFrame = mapped.frame != nil
            self.handPoints = mapped.overlay
            if self.imageSize != size { self.imageSize = size }
        }
    }

    private static let minConfidence: Float = 0.3

    private static let bodyJoints: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName, Int, Int)] = [
        // (left, right, MediaPipe left index, MediaPipe right index)
        (.leftEye, .rightEye, PoseMapping.leftEye, PoseMapping.rightEye),
        (.leftEar, .rightEar, PoseMapping.leftEar, PoseMapping.rightEar),
        (.leftShoulder, .rightShoulder, PoseMapping.leftShoulder, PoseMapping.rightShoulder),
        (.leftElbow, .rightElbow, PoseMapping.leftElbow, PoseMapping.rightElbow),
        (.leftWrist, .rightWrist, PoseMapping.leftWrist, PoseMapping.rightWrist),
        (.leftHip, .rightHip, PoseMapping.leftHip, PoseMapping.rightHip),
        (.leftKnee, .rightKnee, PoseMapping.leftKnee, PoseMapping.rightKnee),
        (.leftAnkle, .rightAnkle, PoseMapping.leftAnkle, PoseMapping.rightAnkle),
    ]

    private static let handJoints: [VNHumanHandPoseObservation.JointName] = [
        .wrist,
        .thumbCMC, .thumbMP, .thumbIP, .thumbTip,
        .indexMCP, .indexPIP, .indexDIP, .indexTip,
        .middleMCP, .middlePIP, .middleDIP, .middleTip,
        .ringMCP, .ringPIP, .ringDIP, .ringTip,
        .littleMCP, .littlePIP, .littleDIP, .littleTip,
    ]

    /// Vision → model layout. Vision points are 0–1 with a bottom-left origin.
    static func map(body: [VNHumanBodyPoseObservation], hands: [VNHumanHandPoseObservation],
                    width: Double, height: Double) -> (frame: LandmarkFrame?, hands: Int, overlay: [CGPoint]) {
        // Same x:y scale as a 640×480 landscape frame, whatever the camera's rotation.
        let unit = min(width, height)
        func point(_ p: VNRecognizedPoint) -> ImagePoint {
            ImagePoint(x: Double(p.location.x) * width / (unit * 4 / 3), y: (1 - Double(p.location.y)) * height / unit)
        }
        var overlay: [CGPoint] = []
        var mappedHands: [PoseMapping.Hand] = []
        for hand in hands.prefix(2) {
            guard let points = try? hand.recognizedPoints(.all) else { continue }
            var list: [ImagePoint?] = []
            for name in handJoints {
                if let p = points[name], p.confidence >= minConfidence {
                    list.append(point(p))
                    overlay.append(CGPoint(x: p.location.x, y: 1 - p.location.y))
                } else {
                    list.append(nil)
                }
            }
            guard list[0] != nil else { continue }
            let isRight: Bool? = hand.chirality == .right ? true : hand.chirality == .left ? false : nil
            mappedHands.append(PoseMapping.Hand(points: list, isRight: isRight))
        }

        // The signer: the person with the widest shoulders (closest to the camera).
        var best: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]?
        var bestWidth = 0.0
        for person in body {
            guard let points = try? person.recognizedPoints(.all),
                  let l = points[.leftShoulder], let r = points[.rightShoulder],
                  l.confidence >= minConfidence, r.confidence >= minConfidence else { continue }
            let w = Double(hypot(l.location.x - r.location.x, l.location.y - r.location.y))
            if w > bestWidth { bestWidth = w; best = points }
        }
        guard let joints = best else { return (nil, mappedHands.count, overlay) }

        // In an un-mirrored frame the signer's right shoulder is on the image's left.
        // If Vision's labels say otherwise, read them the other way round.
        let swap = joints[.leftShoulder]!.location.x < joints[.rightShoulder]!.location.x
        var known: [Int: ImagePoint] = [:]
        if let nose = joints[.nose], nose.confidence >= minConfidence { known[PoseMapping.nose] = point(nose) }
        for (leftName, rightName, leftIndex, rightIndex) in bodyJoints {
            let l = swap ? rightName : leftName, r = swap ? leftName : rightName
            if let p = joints[l], p.confidence >= minConfidence { known[leftIndex] = point(p) }
            if let p = joints[r], p.confidence >= minConfidence { known[rightIndex] = point(p) }
        }
        return (PoseMapping.frame(pose: known, hands: mappedHands), mappedHands.count, overlay)
    }
}
