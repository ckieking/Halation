import CoreGraphics
import Foundation

/// Wraps a rendered photo in a classic instant-film white paper frame with a wider bottom chin.
public enum PolaroidFrameRenderer {
    public static func applyingClassicFrame(to image: CGImage) -> CGImage? {
        let imgW = image.width
        let imgH = image.height
        guard imgW > 0, imgH > 0 else { return nil }

        let shortEdge = Double(min(imgW, imgH))
        let sideBorder = max(12, Int((shortEdge * 0.065).rounded()))
        let topBorder = sideBorder
        let bottomBorder = max(36, Int((shortEdge * 0.24).rounded()))

        let canvasW = imgW + sideBorder * 2
        let canvasH = imgH + topBorder + bottomBorder

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: canvasW,
            height: canvasH,
            bitsPerComponent: 8,
            bytesPerRow: canvasW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // Warm off-white instant film paper stock.
        let paperColor = CGColor(srgbRed: 0.965, green: 0.957, blue: 0.935, alpha: 1.0)
        context.setFillColor(paperColor)
        context.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

        let photoRect = CGRect(x: sideBorder, y: bottomBorder, width: imgW, height: imgH)
        context.draw(image, in: photoRect)

        // Subtle inner paper bevel around the print window.
        let innerBorder = CGColor(srgbRed: 0.80, green: 0.78, blue: 0.75, alpha: 0.85)
        context.setStrokeColor(innerBorder)
        context.setLineWidth(max(1.0, CGFloat(imgW) * 0.003))
        context.stroke(photoRect)

        return context.makeImage()
    }
}
