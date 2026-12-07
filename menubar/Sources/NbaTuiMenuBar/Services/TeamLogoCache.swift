import AppKit
import SwiftUI

private final class TeamLogoStore: @unchecked Sendable {
    static let shared = TeamLogoStore()

    private let cache = NSCache<NSString, NSImage>()
    private let resourceBundle: Bundle?
    private let lock = NSLock()
    private var hasStartedPrewarm = false

    private init() {
        cache.countLimit = 64

        let bundleName = "NbaTuiMenuBar_NbaTuiMenuBar.bundle"
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName)
        ]
        var foundBundle: Bundle?
        for candidate in candidates {
            if let url = candidate, let bundle = Bundle(url: url) {
                foundBundle = bundle
                break
            }
        }
        if foundBundle == nil, Bundle.main.bundleURL.pathExtension.lowercased() != "app" {
            foundBundle = Bundle.module
        }
        self.resourceBundle = foundBundle
    }

    func image(forTricode tricode: String) -> NSImage? {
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

        let rasterized = Self.rasterize(rawImage, maxPointDimension: 64, scale: 2.0) ?? rawImage
        cache.setObject(rasterized, forKey: key as NSString)
        return rasterized
    }

    func prewarmAllLogos() {
        lock.lock()
        guard !hasStartedPrewarm else {
            lock.unlock()
            return
        }
        hasStartedPrewarm = true
        lock.unlock()

        let tricodes = NBATeams.all.map(\.tricode)
        Task.detached(priority: .utility) {
            for tricode in tricodes {
                _ = TeamLogoStore.shared.image(forTricode: tricode)
            }
        }
    }

    private static func rasterize(_ source: NSImage, maxPointDimension: CGFloat, scale: CGFloat) -> NSImage? {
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

        let bitmapImage = NSImage(size: pointSize)
        bitmapImage.addRepresentation(rep)
        return bitmapImage
    }
}

@MainActor
enum TeamLogoCache {
    static func image(forTricode tricode: String) -> NSImage? {
        TeamLogoStore.shared.image(forTricode: tricode)
    }

    static func prewarmAllLogos() {
        TeamLogoStore.shared.prewarmAllLogos()
    }
}

struct TeamLogoView: View {
    let tricode: String
    var size: CGFloat = 18

    var body: some View {
        if let image = TeamLogoCache.image(forTricode: tricode) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(NBATeams.team(forTricode: tricode)?.primaryColor.opacity(0.25) ?? Color.secondary.opacity(0.2))
                .frame(width: size, height: size)
        }
    }
}
