import AppKit
import SwiftUI

@MainActor
enum TeamLogoCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    private static var luminanceCache: [String: Double] = [:]
    private static var hasStartedPrewarm = false

    private static let resourceBundle: Bundle? = {
        let bundleName = "NbaTuiMenuBar_NbaTuiMenuBar.bundle"
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName)
        ]
        for candidate in candidates {
            if let url = candidate, let bundle = Bundle(url: url) {
                return bundle
            }
        }
        if Bundle.main.bundleURL.pathExtension.lowercased() != "app" {
            return Bundle.module
        }
        return nil
    }()

    static func image(forTricode tricode: String) -> NSImage? {
        let key = tricode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !key.isEmpty else { return nil }

        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }

        let url =
            Bundle.main.url(forResource: key, withExtension: "svg", subdirectory: "Logos")
            ?? resourceBundle?.url(forResource: key, withExtension: "svg", subdirectory: "Logos")

        guard let url, let rawImage = NSImage(contentsOf: url) else {
            return nil
        }

        if let result = rasterize(rawImage, maxPointDimension: 128, scale: 2.0) {
            cache.setObject(result.image, forKey: key as NSString)
            luminanceCache[key] = result.averageLuminance
            return result.image
        }

        cache.setObject(rawImage, forKey: key as NSString)
        return rawImage
    }

    static func averageLuminance(forTricode tricode: String) -> Double {
        let key = tricode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !key.isEmpty else { return 0.5 }
        if let cached = luminanceCache[key] {
            return cached
        }
        _ = image(forTricode: key)
        return luminanceCache[key] ?? 0.5
    }

    static func prewarmAllLogos() {
        guard !hasStartedPrewarm else { return }
        hasStartedPrewarm = true

        let tricodes = NBATeams.all.map(\.tricode)
        Task { @MainActor in
            // Rasterize incrementally on MainActor to keep AppKit/CoreSVG strictly main-thread-safe
            // without blocking UI responsiveness.
            for tricode in tricodes {
                _ = image(forTricode: tricode)
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    private static func rasterize(
        _ source: NSImage,
        maxPointDimension: CGFloat,
        scale: CGFloat
    ) -> (image: NSImage, averageLuminance: Double)? {
        let srcSize = source.size
        guard srcSize.width > 0, srcSize.height > 0 else {
            return nil
        }

        let aspect = srcSize.width / srcSize.height
        let targetPtWidth: CGFloat
        let targetPtHeight: CGFloat
        if aspect >= 1.0 {
            targetPtWidth = maxPointDimension
            targetPtHeight = max(1, maxPointDimension / aspect)
        } else {
            targetPtHeight = maxPointDimension
            targetPtWidth = max(1, maxPointDimension * aspect)
        }

        let pixelsWide = max(1, Int((targetPtWidth * scale).rounded()))
        let pixelsHigh = max(1, Int((targetPtHeight * scale).rounded()))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        let pointSize = NSSize(width: targetPtWidth, height: targetPtHeight)
        rep.size = pointSize

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }

        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            return nil
        }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        source.draw(
            in: NSRect(origin: .zero, size: pointSize),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )

        let avgLum = computeAverageLuminance(for: rep)
        let bitmapImage = NSImage(size: pointSize)
        bitmapImage.addRepresentation(rep)
        return (bitmapImage, avgLum)
    }

    private static func computeAverageLuminance(for rep: NSBitmapImageRep) -> Double {
        guard let data = rep.bitmapData else { return 0.5 }
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        let bytesPerRow = rep.bytesPerRow
        let samplesPerPixel = rep.samplesPerPixel
        guard samplesPerPixel >= 4 else { return 0.5 }

        // Sample every 4th pixel for fast, accurate luminance estimation
        let step = 4
        var weightedLuminance = 0.0
        var totalWeight = 0.0

        for y in stride(from: 0, to: height, by: step) {
            let rowPtr = data.advanced(by: y * bytesPerRow)
            for x in stride(from: 0, to: width, by: step) {
                let offset = x * samplesPerPixel
                let a = Double(rowPtr[offset + 3]) / 255.0
                if a < 0.15 { continue }

                // Un-premultiply RGB if premultiplied alpha
                let r = min(1.0, (Double(rowPtr[offset]) / 255.0) / a)
                let g = min(1.0, (Double(rowPtr[offset + 1]) / 255.0) / a)
                let b = min(1.0, (Double(rowPtr[offset + 2]) / 255.0) / a)
                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                weightedLuminance += lum * a
                totalWeight += a
            }
        }

        guard totalWeight > 0 else { return 0.5 }
        return weightedLuminance / totalWeight
    }
}

struct TeamLogoView: View {
    let tricode: String
    var size: CGFloat = 18

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let image = TeamLogoCache.image(forTricode: tricode) {
            let luminance = TeamLogoCache.averageLuminance(forTricode: tricode)
            let darkBoost: Double = (colorScheme == .dark && luminance < 0.18)
                ? min(0.24, (0.18 - luminance) * 1.6)
                : 0.0

            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .brightness(darkBoost)
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(NBATeams.team(forTricode: tricode)?.primaryColor.opacity(0.25) ?? Color.secondary.opacity(0.2))
                .frame(width: size, height: size)
        }
    }
}
