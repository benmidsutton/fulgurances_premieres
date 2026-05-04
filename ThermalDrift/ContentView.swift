import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var showControls = false
    @State private var paletteIndex = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ThermalCameraView(camera: camera)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation { showControls.toggle() }
                }

            if showControls {
                VStack {
                    Spacer()
                    HStack(spacing: 16) {
                        ForEach(ThermalPalette.allCases.indices, id: \.self) { i in
                            Button {
                                paletteIndex = i
                                camera.palette = ThermalPalette.allCases[i]
                            } label: {
                                Text(ThermalPalette.allCases[i].name)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule().fill(paletteIndex == i ? .white.opacity(0.25) : .white.opacity(0.08))
                                    )
                                    .foregroundStyle(.white)
                            }
                        }
                        Button {
                            camera.flipCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera")
                                .font(.system(size: 16, weight: .semibold))
                                .padding(10)
                                .background(Circle().fill(.white.opacity(0.12)))
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.bottom, 40)
                }
                .transition(.opacity)
            }
        }
        .task { await camera.start() }
    }
}
