import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum ThermalPalette: CaseIterable {
    case ironbow, rainbow, whiteHot, arctic

    var name: String {
        switch self {
        case .ironbow:   return "IRONBOW"
        case .rainbow:   return "RAINBOW"
        case .whiteHot:  return "WHITE"
        case .arctic:    return "ARCTIC"
        }
    }

    /// 256-pixel wide, 1-pixel tall gradient image used as a CIColorMap LUT.
    func gradientImage() -> CIImage {
        let stops: [(CGFloat, UIColor)]
        switch self {
        case .ironbow:
            stops = [
                (0.00, UIColor(red: 0.00, green: 0.00, blue: 0.05, alpha: 1)),
                (0.20, UIColor(red: 0.20, green: 0.00, blue: 0.45, alpha: 1)),
                (0.45, UIColor(red: 0.85, green: 0.10, blue: 0.30, alpha: 1)),
                (0.70, UIColor(red: 1.00, green: 0.55, blue: 0.05, alpha: 1)),
                (0.90, UIColor(red: 1.00, green: 0.95, blue: 0.40, alpha: 1)),
                (1.00, UIColor.white)
            ]
        case .rainbow:
            stops = [
                (0.00, .black),
                (0.15, UIColor(red: 0.10, green: 0.00, blue: 0.50, alpha: 1)),
                (0.35, UIColor(red: 0.00, green: 0.40, blue: 0.90, alpha: 1)),
                (0.55, UIColor(red: 0.00, green: 0.90, blue: 0.50, alpha: 1)),
                (0.75, UIColor(red: 1.00, green: 0.85, blue: 0.10, alpha: 1)),
                (1.00, UIColor(red: 1.00, green: 0.10, blue: 0.05, alpha: 1))
            ]
        case .whiteHot:
            stops = [(0, .black), (1, .white)]
        case .arctic:
            stops = [
                (0.00, .black),
                (0.30, UIColor(red: 0.00, green: 0.10, blue: 0.35, alpha: 1)),
                (0.60, UIColor(red: 0.10, green: 0.55, blue: 0.85, alpha: 1)),
                (0.85, UIColor(red: 0.70, green: 0.95, blue: 1.00, alpha: 1)),
                (1.00, .white)
            ]
        }
        return Self.makeLUT(stops: stops)
    }

    private static func makeLUT(stops: [(CGFloat, UIColor)]) -> CIImage {
        let width = 256
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow)

        for x in 0..<width {
            let t = CGFloat(x) / CGFloat(width - 1)
            let (r, g, b) = interpolate(stops: stops, at: t)
            pixels[x * 4 + 0] = UInt8(clamping: Int(r * 255))
            pixels[x * 4 + 1] = UInt8(clamping: Int(g * 255))
            pixels[x * 4 + 2] = UInt8(clamping: Int(b * 255))
            pixels[x * 4 + 3] = 255
        }
        let data = Data(pixels)
        return CIImage(bitmapData: data,
                       bytesPerRow: bytesPerRow,
                       size: CGSize(width: width, height: 1),
                       format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
    }

    private static func interpolate(stops: [(CGFloat, UIColor)], at t: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
        guard let first = stops.first, let last = stops.last else { return (0, 0, 0) }
        if t <= first.0 { return rgb(first.1) }
        if t >= last.0  { return rgb(last.1) }
        for i in 0..<(stops.count - 1) {
            let a = stops[i], b = stops[i + 1]
            if t >= a.0 && t <= b.0 {
                let f = (t - a.0) / (b.0 - a.0)
                let (ar, ag, ab) = rgb(a.1)
                let (br, bg, bb) = rgb(b.1)
                return (ar + (br - ar) * f, ag + (bg - ag) * f, ab + (bb - ab) * f)
            }
        }
        return rgb(last.1)
    }

    private static func rgb(_ c: UIColor) -> (CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b)
    }
}

enum ThermalRenderer {
    /// Convert source camera frame to a thermal-style image.
    /// - Luminance drives the LUT lookup (brighter areas = hotter).
    /// - When a person mask is available, foreground bodies are biased hotter
    ///   and the background is darkened so people pop like in a thermal cam.
    static func render(source: CIImage, mask: CIImage?, palette: ThermalPalette) -> CIImage {
        let extent = source.extent

        // 1. Desaturate to luminance.
        let mono = source
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.0,
                kCIInputContrastKey: 1.15,
                kCIInputBrightnessKey: -0.05
            ])

        // 2. If we have a person mask, use it to push foreground brighter,
        //    background darker — mimicking warm bodies vs cool room.
        var luminance = mono
        if let mask {
            let scaledMask = mask
                .transformed(by: CGAffineTransform(
                    scaleX: extent.width / mask.extent.width,
                    y: extent.height / mask.extent.height))
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 6.0])
                .cropped(to: extent)

            let warm = mono.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: 0.35,
                kCIInputContrastKey: 1.25
            ])
            let cool = mono.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: -0.45,
                kCIInputContrastKey: 0.7
            ])
            luminance = warm.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: cool,
                kCIInputMaskImageKey: scaledMask
            ])
        }

        // 3. Apply the thermal LUT via CIColorMap.
        let lut = palette.gradientImage()
        let colored = luminance.applyingFilter("CIColorMap", parameters: [
            "inputGradientImage": lut
        ])

        // 4. Subtle bloom for that "thermal glow" feel.
        let bloomed = colored.applyingFilter("CIBloom", parameters: [
            kCIInputRadiusKey: 8.0,
            kCIInputIntensityKey: 0.4
        ]).cropped(to: extent)

        return bloomed
    }
}
