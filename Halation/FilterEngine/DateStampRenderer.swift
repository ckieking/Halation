import CoreGraphics
import Foundation

/// Renders an amber-red LED film date stamp onto the bottom-right corner of an image.
public enum DateStampRenderer {
    public static func formattedDateString(from date: Date = Date()) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = (components.year ?? 2026) % 100
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "'%02d %02d %02d", year, month, day)
    }

    public static func applyingDateStamp(
        to image: CGImage,
        date: Date = Date()
    ) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(image, in: rect)

        let shortEdge = CGFloat(min(width, height))
        let fontSize = max(14.0, shortEdge * 0.036)
        let text = formattedDateString(from: date)

        let font = CTFontCreateWithName("Courier-Bold" as CFString, fontSize, nil)
        let glowColor = CGColor(colorSpace: colorSpace, components: [1.0, 0.25, 0.05, 0.78])!
        let coreColor = CGColor(colorSpace: colorSpace, components: [1.0, 0.56, 0.16, 0.96])!

        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: coreColor,
            kCTKernAttributeName: fontSize * 0.08
        ]

        guard let attrString = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary) else {
            return context.makeImage()
        }

        let line = CTLineCreateWithAttributedString(attrString)
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)

        let marginX = shortEdge * 0.045
        let marginY = shortEdge * 0.04
        let originX = CGFloat(width) - bounds.width - marginX
        let originY = marginY

        context.saveGState()
        context.setShadow(offset: .zero, blur: fontSize * 0.35, color: glowColor)
        context.textPosition = CGPoint(x: originX, y: originY)
        CTLineDraw(line, context)
        context.restoreGState()

        return context.makeImage()
    }
}
