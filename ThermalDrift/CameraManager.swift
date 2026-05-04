import AVFoundation
import CoreImage
import Vision
import UIKit

@MainActor
final class CameraManager: NSObject, ObservableObject {
    @Published var latestImage: CIImage?
    var palette: ThermalPalette = .ironbow

    private let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "thermal.camera.queue")
    private var currentPosition: AVCaptureDevice.Position = .front
    private let segmentationRequest: VNGeneratePersonSegmentationRequest = {
        let r = VNGeneratePersonSegmentationRequest()
        r.qualityLevel = .balanced
        r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return r
    }()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    func start() async {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        guard granted else { return }
        configureSession()
        queue.async { [session] in session.startRunning() }
    }

    func flipCamera() {
        currentPosition = (currentPosition == .front) ? .back : .front
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.inputs.forEach { self.session.removeInput($0) }
            if let input = self.makeInput(position: self.currentPosition) {
                self.session.addInput(input)
            }
            self.session.commitConfiguration()
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720

        if let input = makeInput(position: currentPosition) {
            session.addInput(input)
        }

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        if let connection = videoOutput.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            connection.isVideoMirrored = (currentPosition == .front)
        }
        session.commitConfiguration()
    }

    private func makeInput(position: AVCaptureDevice.Position) -> AVCaptureDeviceInput? {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device) else { return nil }
        return input
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput,
                                   didOutput sampleBuffer: CMSampleBuffer,
                                   from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try? handler.perform([request])

        let source = CIImage(cvPixelBuffer: pixelBuffer)
        let mask: CIImage? = (request.results?.first?.pixelBuffer).map { CIImage(cvPixelBuffer: $0) }

        let palette = MainActor.assumeIsolated { self.palette }
        let output = ThermalRenderer.render(source: source, mask: mask, palette: palette)

        Task { @MainActor in
            self.latestImage = output
        }
    }
}
