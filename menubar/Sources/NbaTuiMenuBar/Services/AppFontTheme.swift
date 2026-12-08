import AppKit
import CoreText
import Foundation
import SwiftUI

enum AppFontTheme: String, CaseIterable, Identifiable, Sendable {
    case system
    case broadcast
    case minimal

    static let defaultsKey = "appFontTheme"

    var id: String { rawValue }

    func displayName(_ l10n: L10n) -> String {
        switch self {
        case .system:
            return l10n.t("System", "系统默认")
        case .broadcast:
            return l10n.t("Broadcast", "体育转播")
        case .minimal:
            return l10n.t("Minimal", "现代极简")
        }
    }

    func subtitle(_ l10n: L10n) -> String {
        switch self {
        case .system:
            return l10n.t("SF Pro Rounded · PingFang SC", "SF Pro Rounded · 苹方")
        case .broadcast:
            return l10n.t("Barlow + Condensed · LXGW Neo XiHei", "Barlow + Condensed · 霞鹜新晰黑")
        case .minimal:
            return l10n.t("Inter · Noto Sans SC", "Inter · 思源黑体")
        }
    }

    static var storedOrDefault: AppFontTheme {
        if let raw = UserDefaults.standard.string(forKey: defaultsKey),
           let parsed = AppFontTheme(rawValue: raw) {
            return parsed
        }
        return .broadcast
    }
}

@MainActor
enum AppFontRegistry {
    private static var hasRegistered = false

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

    static func registerBundledFonts() {
        guard !hasRegistered else { return }
        hasRegistered = true

        let candidateDirs: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
            resourceBundle?.url(forResource: "Fonts", withExtension: nil)
        ]

        var registeredURLs = Set<URL>()
        for dir in candidateDirs {
            guard let dir,
                  let items = try? FileManager.default.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: nil
                  ) else {
                continue
            }
            for url in items {
                let ext = url.pathExtension.lowercased()
                guard ext == "ttf" || ext == "otf" else { continue }
                guard registeredURLs.insert(url).inserted else { continue }
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    static func variableFont(postScriptName: String, size: CGFloat, weightValue: Double) -> Font {
        // 'wght' OpenType variation axis tag = 0x77676874
        let wghtTag = NSNumber(value: 0x77676874 as UInt32)
        let variation: [NSNumber: NSNumber] = [wghtTag: NSNumber(value: weightValue)]
        let attributes: [CFString: Any] = [
            kCTFontNameAttribute: postScriptName,
            kCTFontVariationAttribute: variation
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        let ctFont = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        return Font(ctFont as NSFont)
    }
}

struct AppTypography {
    let theme: AppFontTheme
    let language: AppLanguage

    @MainActor
    func ui(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch theme {
        case .system:
            return .system(size: size, weight: weight, design: .rounded)
        case .broadcast:
            if language == .zh {
                return Font.custom("LXGWNeoXiHei", size: size).weight(weight)
            }
            return barlowFont(size: size, weight: weight)
        case .minimal:
            if language == .zh {
                return AppFontRegistry.variableFont(
                    postScriptName: "NotoSansSC-Thin",
                    size: size,
                    weightValue: numericWeight(for: weight)
                )
            }
            return AppFontRegistry.variableFont(
                postScriptName: "Inter-Regular",
                size: size,
                weightValue: numericWeight(for: weight)
            )
        }
    }

    @MainActor
    func teamName(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        switch theme {
        case .system:
            return .system(size: size, weight: weight, design: .rounded)
        case .broadcast:
            return barlowFont(size: size, weight: weight)
        case .minimal:
            return AppFontRegistry.variableFont(
                postScriptName: "Inter-Regular",
                size: size,
                weightValue: numericWeight(for: weight)
            )
        }
    }

    @MainActor
    func score(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        switch theme {
        case .system:
            return .system(size: size, weight: weight, design: .rounded)
        case .broadcast:
            let psName = (weight == .bold || weight == .heavy || weight == .black)
                ? "BarlowCondensed-Bold"
                : "BarlowCondensed-SemiBold"
            return Font.custom(psName, size: size * 1.14)
        case .minimal:
            return AppFontRegistry.variableFont(
                postScriptName: "Inter-Regular",
                size: size,
                weightValue: numericWeight(for: weight)
            )
        }
    }

    private func barlowFont(size: CGFloat, weight: Font.Weight) -> Font {
        let psName: String
        switch weight {
        case .bold, .heavy, .black:
            psName = "Barlow-Bold"
        case .semibold:
            psName = "Barlow-SemiBold"
        default:
            psName = "Barlow-Medium"
        }
        return Font.custom(psName, size: size)
    }

    private func numericWeight(for weight: Font.Weight) -> Double {
        switch weight {
        case .ultraLight: return 200
        case .thin: return 300
        case .light: return 350
        case .regular: return 400
        case .medium: return 500
        case .semibold: return 600
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 500
        }
    }
}
