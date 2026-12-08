import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case en
    case zh

    static let defaultsKey = "appLanguage"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .zh: return "中文"
        }
    }

    var locale: Locale {
        switch self {
        case .en: return Locale(identifier: "en_US")
        case .zh: return Locale(identifier: "zh_Hans")
        }
    }

    static func systemDefault() -> AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
        if preferred.hasPrefix("zh") {
            return .zh
        }
        return .en
    }

    static var storedOrSystem: AppLanguage {
        if let raw = UserDefaults.standard.string(forKey: defaultsKey),
           let parsed = AppLanguage(rawValue: raw) {
            return parsed
        }
        return systemDefault()
    }
}

struct L10n: Sendable {
    let lang: AppLanguage

    init(_ lang: AppLanguage) {
        self.lang = lang
    }

    func t(_ en: String, _ zh: String) -> String {
        lang == .zh ? zh : en
    }

    func gameCount(_ count: Int) -> String {
        if lang == .zh {
            return "\(count) 场比赛"
        }
        return count == 1 ? "1 Game" : "\(count) Games"
    }

    func liveCount(_ count: Int) -> String {
        if lang == .zh {
            return "\(count) 场进行中"
        }
        return "\(count) Live"
    }

    func updatedJustNow() -> String {
        t("Updated just now", "刚刚更新")
    }

    func updatedMinutesAgo(_ minutes: Int) -> String {
        lang == .zh ? "\(minutes) 分钟前更新" : "Updated \(minutes)m ago"
    }

    func updatedHoursAgo(_ hours: Int) -> String {
        lang == .zh ? "\(hours) 小时前更新" : "Updated \(hours)h ago"
    }

    func loadingGamesForDate(_ dateLabel: String) -> String {
        lang == .zh ? "正在加载 \(dateLabel) 的比赛…" : "Loading games for \(dateLabel)…"
    }

    func noGamesForDate(_ dateLabel: String) -> String {
        lang == .zh ? "\(dateLabel) 没有 NBA 比赛。" : "No NBA games found for \(dateLabel)."
    }

    func versionMenuItem(_ version: String) -> String {
        lang == .zh ? "版本 \(version)" : "Version \(version)"
    }

    func versionAlertBody(version: String, build: String) -> String {
        lang == .zh
            ? "当前版本：v\(version) (Build \(build))"
            : "Current Version: v\(version) (Build \(build))"
    }
}
