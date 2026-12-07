import AppKit
import SwiftUI

@MainActor
enum TeamLogoCache {
    private static let cache = NSCache<NSString, NSImage>()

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

        guard let url, let image = NSImage(contentsOf: url) else {
            return nil
        }

        cache.setObject(image, forKey: key as NSString)
        return image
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
