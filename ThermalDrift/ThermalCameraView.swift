import SwiftUI
import MetalKit
import CoreImage

struct ThermalCameraView: UIViewRepresentable {
    @ObservedObject var camera: CameraManager

    func makeCoordinator() -> Coordinator { Coordinator(camera: camera) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.framebufferOnly = false
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 30
        view.colorPixelFormat = .bgra8Unorm
        view.delegate = context.coordinator
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject, MTKViewDelegate {
        private let camera: CameraManager
        private var commandQueue: MTLCommandQueue?
        private var ciContext: CIContext?

        init(camera: CameraManager) { self.camera = camera }

        func attach(to view: MTKView) {
            guard let device = view.device else { return }
            commandQueue = device.makeCommandQueue()
            ciContext = CIContext(mtlDevice: device)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let queue = commandQueue,
                  let buffer = queue.makeCommandBuffer(),
                  let ciContext else { return }

            let bg = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: view.drawableSize))
            let image = camera.latestImage.map { fit($0, in: view.drawableSize) } ?? bg

            ciContext.render(image,
                             to: drawable.texture,
                             commandBuffer: buffer,
                             bounds: CGRect(origin: .zero, size: view.drawableSize),
                             colorSpace: CGColorSpaceCreateDeviceRGB())
            buffer.present(drawable)
            buffer.commit()
        }

        private func fit(_ image: CIImage, in size: CGSize) -> CIImage {
            let src = image.extent
            guard src.width > 0, src.height > 0 else { return image }
            let scale = max(size.width / src.width, size.height / src.height)
            let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let dx = (size.width - scaled.extent.width) / 2 - scaled.extent.origin.x
            let dy = (size.height - scaled.extent.height) / 2 - scaled.extent.origin.y
            return scaled.transformed(by: CGAffineTransform(translationX: dx, y: dy))
        }
    }
}
