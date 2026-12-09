import AppKit
import SwiftUI

enum LucideBasketballGlyph {
    static let viewBoxSize: CGFloat = 24
    static let strokeWidth: CGFloat = 2

    @MainActor
    private static var cachedTemplateImages: [String: NSImage] = [:]

    static func makeCircleCGPath(in rect: CGRect) -> CGPath {
        let side = min(rect.width, rect.height)
        guard side > 0 else {
            return CGMutablePath()
        }

        let scale = side / viewBoxSize
        let offsetX = rect.minX + (rect.width - side) / 2
        let offsetY = rect.minY + (rect.height - side) / 2

        let path = CGMutablePath()
        // <circle cx="12" cy="12" r="10"/>
        path.addEllipse(in: CGRect(
            x: offsetX + 2 * scale,
            y: offsetY + 2 * scale,
            width: 20 * scale,
            height: 20 * scale
        ))
        return path.copy() ?? path
    }

    static func makeSeamsCGPath(in rect: CGRect) -> CGPath {
        let side = min(rect.width, rect.height)
        guard side > 0 else {
            return CGMutablePath()
        }

        let scale = side / viewBoxSize
        let offsetX = rect.minX + (rect.width - side) / 2
        let offsetY = rect.minY + (rect.height - side) / 2

        let path = CGMutablePath()

        // M2.1 13.4 A10.1 10.1 0 0 0 13.4 2.1
        addCircularSVGArc(
            to: path,
            from: CGPoint(x: 2.1, y: 13.4),
            to: CGPoint(x: 13.4, y: 2.1),
            radius: 10.1,
            largeArc: false,
            sweep: false,
            scale: scale,
            offsetX: offsetX,
            offsetY: offsetY
        )

        // M5 4.9 l14 14.2 -> (5.0, 4.9) to (19.0, 19.1)
        path.move(to: CGPoint(x: offsetX + 5.0 * scale, y: offsetY + 4.9 * scale))
        path.addLine(to: CGPoint(x: offsetX + 19.0 * scale, y: offsetY + 19.1 * scale))

        // m2.9-8.5 a10.1 10.1 0 0 0-11.3 11.3 -> (21.9, 10.6) to (10.6, 21.9)
        addCircularSVGArc(
            to: path,
            from: CGPoint(x: 21.9, y: 10.6),
            to: CGPoint(x: 10.6, y: 21.9),
            radius: 10.1,
            largeArc: false,
            sweep: false,
            scale: scale,
            offsetX: offsetX,
            offsetY: offsetY
        )

        return path.copy() ?? path
    }

    static func makeCGPath(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.addPath(makeCircleCGPath(in: rect))
        path.addPath(makeSeamsCGPath(in: rect))
        return path.copy() ?? path
    }

    @MainActor
    static func templateNSImage(size: CGFloat = 18, fillProgress: Double = 0.0) -> NSImage {
        let clamped = min(1.0, max(0.0, fillProgress.isFinite ? fillProgress : 0.0))
        let step = Int((clamped * 20.0).rounded())
        let quantized = Double(step) / 20.0
        let cacheKey = "\(Int((size * 10).rounded())):\(step)"

        if let cached = cachedTemplateImages[cacheKey] {
            return cached
        }

        let imageSize = NSSize(width: size, height: size)
        let image = NSImage(size: imageSize, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }
            let side = min(rect.width, rect.height)
            guard side > 0 else {
                return false
            }
            let scale = side / viewBoxSize
            let circlePath = makeCircleCGPath(in: rect)
            let seamsPath = makeSeamsCGPath(in: rect)
            let fullPath = makeCGPath(in: rect)

            // Draw base outline (circle + seams) for the unfilled region
            context.saveGState()
            context.addPath(fullPath)
            context.setStrokeColor(CGColor(gray: 0, alpha: 1))
            context.setLineWidth(strokeWidth * scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            context.restoreGState()

            if quantized > 0 {
                let fillHeight = rect.height * CGFloat(quantized)
                let fillRect = CGRect(
                    x: rect.minX,
                    y: rect.maxY - fillHeight,
                    width: rect.width,
                    height: fillHeight
                )

                context.saveGState()
                context.addPath(circlePath)
                context.clip()
                context.clip(to: fillRect)

                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(fillRect)

                // Punch out crisp transparent basketball seams inside the filled area
                context.setBlendMode(.clear)
                context.addPath(seamsPath)
                context.setStrokeColor(CGColor(gray: 0, alpha: 1))
                context.setLineWidth(strokeWidth * scale * 1.15)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.strokePath()
                context.restoreGState()

                // Re-stroke only the outer circle rim so edges stay crisp without covering seams
                context.saveGState()
                context.addPath(circlePath)
                context.setStrokeColor(CGColor(gray: 0, alpha: 1))
                context.setLineWidth(strokeWidth * scale)
                context.strokePath()
                context.restoreGState()
            }
            return true
        }
        image.isTemplate = true
        cachedTemplateImages[cacheKey] = image
        return image
    }

    @MainActor
    static func minimalTemplateNSImage(size: CGFloat = 16, strokeWidth: CGFloat = 1.55) -> NSImage {
        let cacheKey = "minimal:\(Int((size * 10).rounded())):\(Int((strokeWidth * 100).rounded()))"
        if let cached = cachedTemplateImages[cacheKey] {
            return cached
        }

        let imageSize = NSSize(width: size, height: size)
        let image = NSImage(size: imageSize, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }
            let side = min(rect.width, rect.height)
            guard side > 0 else {
                return false
            }
            let scale = side / viewBoxSize
            let fullPath = makeCGPath(in: rect)

            context.saveGState()
            context.addPath(fullPath)
            context.setStrokeColor(CGColor(gray: 0, alpha: 0.92))
            context.setLineWidth(strokeWidth * scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            context.restoreGState()
            return true
        }
        image.isTemplate = true
        cachedTemplateImages[cacheKey] = image
        return image
    }

    private static func addCircularSVGArc(
        to path: CGMutablePath,
        from start: CGPoint,
        to end: CGPoint,
        radius: CGFloat,
        largeArc: Bool,
        sweep: Bool,
        scale: CGFloat,
        offsetX: CGFloat,
        offsetY: CGFloat
    ) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let distance = hypot(dx, dy)
        guard distance > 0, radius > 0 else { return }

        let effectiveRadius = max(radius, distance / 2)
        let halfChord = distance / 2
        let offset = sqrt(max(0, effectiveRadius * effectiveRadius - halfChord * halfChord))

        let midX = (start.x + end.x) / 2
        let midY = (start.y + end.y) / 2
        let normalX = -dy / distance
        let normalY = dx / distance
        let sign: CGFloat = (largeArc != sweep) ? 1 : -1

        let centerX = midX + sign * offset * normalX
        let centerY = midY + sign * offset * normalY

        let startAngle = atan2(start.y - centerY, start.x - centerX)
        let endAngle = atan2(end.y - centerY, end.x - centerX)

        let scaledCenter = CGPoint(
            x: offsetX + centerX * scale,
            y: offsetY + centerY * scale
        )
        let scaledRadius = effectiveRadius * scale
        let arcStart = CGPoint(
            x: scaledCenter.x + scaledRadius * cos(startAngle),
            y: scaledCenter.y + scaledRadius * sin(startAngle)
        )

        path.move(to: arcStart)
        path.addArc(
            center: scaledCenter,
            radius: scaledRadius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: !sweep
        )
    }
}

struct LucideBasketballIcon: Shape {
    func path(in rect: CGRect) -> Path {
        Path(LucideBasketballGlyph.makeCGPath(in: rect))
    }
}
