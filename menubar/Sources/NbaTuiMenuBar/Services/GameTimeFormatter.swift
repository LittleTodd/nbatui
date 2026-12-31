import Foundation

private final class GameTimeFormatterCache: @unchecked Sendable {
    static let shared = GameTimeFormatterCache()

    private let lock = NSLock()
    private let isoFractional: ISO8601DateFormatter
    private let isoStandard: ISO8601DateFormatter
    private let localDateFormatter: DateFormatter
    private let scheduledTimeFormatter: DateFormatter
    private let etTimeRegex: NSRegularExpression?
    private let easternTimeZone: TimeZone?
    private let easternCalendar: Calendar?

    private var tipOffCache: [String: Date?] = [:]
    private var headerDateCache: [String: String] = [:]

    private init() {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.isoFractional = fractional

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        self.isoStandard = standard

        let localFmt = DateFormatter()
        localFmt.locale = Locale(identifier: "en_US_POSIX")
        localFmt.timeZone = TimeZone.current
        localFmt.dateFormat = "yyyy-MM-dd"
        self.localDateFormatter = localFmt

        let timeFmt = DateFormatter()
        timeFmt.locale = Locale.current
        timeFmt.timeZone = TimeZone.current
        timeFmt.dateStyle = .none
        timeFmt.timeStyle = .short
        self.scheduledTimeFormatter = timeFmt

        self.etTimeRegex = try? NSRegularExpression(
            pattern: #"(\d{1,2}):(\d{2})\s*(am|pm)\s*et"#,
            options: [.caseInsensitive]
        )

        if let tz = TimeZone(identifier: "America/New_York") {
            self.easternTimeZone = tz
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            self.easternCalendar = cal
        } else {
            self.easternTimeZone = nil
            self.easternCalendar = nil
        }
    }

    func parseISO8601UTC(_ utcString: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }
        if let date = isoFractional.date(from: utcString) {
            return date
        }
        return isoStandard.date(from: utcString)
    }

    func parseETTime(_ trimmedStatus: String, anchoredToDate dateString: String) -> Date? {
        lock.lock()
        defer { lock.unlock() }

        guard let regex = etTimeRegex,
              let easternTimeZone,
              let calendar = easternCalendar else {
            return nil
        }

        let nsRange = NSRange(trimmedStatus.startIndex..<trimmedStatus.endIndex, in: trimmedStatus)
        guard let match = regex.firstMatch(in: trimmedStatus, options: [], range: nsRange),
              match.numberOfRanges == 4,
              let hourRange = Range(match.range(at: 1), in: trimmedStatus),
              let minuteRange = Range(match.range(at: 2), in: trimmedStatus),
              let meridiemRange = Range(match.range(at: 3), in: trimmedStatus),
              var hour = Int(trimmedStatus[hourRange]),
              let minute = Int(trimmedStatus[minuteRange]) else {
            return nil
        }

        let isPM = trimmedStatus[meridiemRange].lowercased() == "pm"
        if isPM && hour != 12 {
            hour += 12
        } else if !isPM && hour == 12 {
            hour = 0
        }

        let dateParts = dateString.prefix(10).split(separator: "-")
        guard dateParts.count == 3,
              let year = Int(dateParts[0]),
              let month = Int(dateParts[1]),
              let day = Int(dateParts[2]) else {
            return nil
        }

        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = easternTimeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = 0

        return calendar.date(from: components)
    }

    func cachedTipOffDate(key: String, compute: () -> Date?) -> Date? {
        lock.lock()
        if let existing = tipOffCache[key] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let resolved = compute()

        lock.lock()
        if tipOffCache.count >= 512 {
            tipOffCache.removeAll(keepingCapacity: true)
        }
        tipOffCache[key] = resolved
        lock.unlock()
        return resolved
    }

    func formatScheduledTime(_ date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        let currentTZ = TimeZone.current
        if scheduledTimeFormatter.timeZone != currentTZ {
            scheduledTimeFormatter.timeZone = currentTZ
        }
        let currentLocale = Locale.current
        if scheduledTimeFormatter.locale != currentLocale {
            scheduledTimeFormatter.locale = currentLocale
        }
        return scheduledTimeFormatter.string(from: date)
    }

    func localDateString(for date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        let currentTZ = TimeZone.current
        if localDateFormatter.timeZone != currentTZ {
            localDateFormatter.timeZone = currentTZ
        }
        return localDateFormatter.string(from: date)
    }

    func headerDateLabel(for date: Date, locale: Locale = .current) -> String {
        let dayKey = "\(localDateString(for: date))|\(locale.identifier)"
        lock.lock()
        if let cached = headerDateCache[dayKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let formatted = date.formatted(
            Date.FormatStyle(locale: locale)
                .weekday(.abbreviated)
                .month(.abbreviated)
                .day()
        )

        lock.lock()
        if headerDateCache.count >= 128 {
            headerDateCache.removeAll(keepingCapacity: true)
        }
        headerDateCache[dayKey] = formatted
        lock.unlock()
        return formatted
    }
}

enum GameTimeFormatter {
    // Live clock text changes frequently. Keep only text that can affect
    // the fallback parser or the midnight-placeholder decision.
    static func tipOffStatusCacheKey(for game: Game) -> String {
        let status = game.gameStatusText
        if game.isScheduled || status.range(of: "et", options: .caseInsensitive) != nil {
            return "text:" + status
        }
        let utc = (game.gameTimeUTC ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = status.trimmingCharacters(in: .whitespacesAndNewlines)
        if utc.hasSuffix("T00:00:00Z"),
           trimmed.isEmpty || trimmed.localizedCaseInsensitiveContains("tbd") {
            return "placeholder"
        }
        return "clock-independent"
    }

    /// Resolves the tip-off instant for a game using `gameTimeUTC` (only skipping unzoned
    /// midnight date placeholders or TBD placeholders) or by parsing `"h:mm a ET"` from
    /// `gameStatusText` in `America/New_York` anchored to `gameDateET` (falling back to
    /// `localDate` or the `gameTimeUTC` date prefix).
    static func tipOffDate(for game: Game) -> Date? {
        let statusKey = tipOffStatusCacheKey(for: game)
        let key = "\(game.gameTimeUTC ?? "")|\(game.gameDateET ?? "")|\(game.localDate ?? "")|\(statusKey)"
        return GameTimeFormatterCache.shared.cachedTipOffDate(key: key) {
            if let utcString = game.gameTimeUTC?.trimmingCharacters(in: .whitespacesAndNewlines),
               !utcString.isEmpty,
               !isMidnightDatePlaceholder(utcString, statusText: game.gameStatusText),
               let parsedUTC = parseISO8601UTC(utcString) {
                return parsedUTC
            }

            let anchorDate: String? = {
                if let etDate = game.gameDateET?.trimmingCharacters(in: .whitespacesAndNewlines),
                   etDate.count >= 10 {
                    return String(etDate.prefix(10))
                }
                if let local = game.localDate?.trimmingCharacters(in: .whitespacesAndNewlines),
                   local.count >= 10 {
                    return String(local.prefix(10))
                }
                if let utc = game.gameTimeUTC?.trimmingCharacters(in: .whitespacesAndNewlines),
                   utc.count >= 10 {
                    return String(utc.prefix(10))
                }
                return nil
            }()

            guard let anchorDate else { return nil }
            return parseETTime(game.gameStatusText, anchoredToDate: anchorDate)
        }
    }

    /// Formats a scheduled game's tip-off time in `TimeZone.current`, falling back to raw `gameStatusText`.
    static func formattedScheduledTime(for game: Game) -> String {
        if let date = tipOffDate(for: game) {
            return GameTimeFormatterCache.shared.formatScheduledTime(date)
        }

        let raw = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "TBD" : raw
    }

    static func parseETTime(_ statusText: String, anchoredToDate dateString: String) -> Date? {
        let trimmedStatus = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedStatus.isEmpty, dateString.count >= 10 else { return nil }
        return GameTimeFormatterCache.shared.parseETTime(trimmedStatus, anchoredToDate: dateString)
    }

    private static func isMidnightDatePlaceholder(_ utcString: String, statusText: String) -> Bool {
        // Bare midnight without a timezone suffix (e.g. "2026-12-10T00:00:00") is a date-only placeholder.
        if utcString.hasSuffix("T00:00:00") {
            return true
        }
        // Note: "T00:00:00Z" is a valid 7:00 PM EST tip-off (9:00 AM JST / 8:00 AM CST).
        // Only treat it as a placeholder when the status text indicates the time is TBD/unset.
        if utcString.hasSuffix("T00:00:00Z") {
            let trimmed = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty || trimmed.localizedCaseInsensitiveContains("tbd")
        }
        return false
    }

    private static func parseISO8601UTC(_ utcString: String) -> Date? {
        GameTimeFormatterCache.shared.parseISO8601UTC(utcString)
    }

    // MARK: - Multi-Day Date Helpers (P2-1)

    static func localDateString(for date: Date = Date()) -> String {
        GameTimeFormatterCache.shared.localDateString(for: date)
    }

    static func addingDays(_ days: Int, to date: Date) -> Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: days, to: start) ?? start
    }

    static func headerDateLabel(for date: Date, locale: Locale = .current) -> String {
        GameTimeFormatterCache.shared.headerDateLabel(for: date, locale: locale)
    }

    // MARK: - Clock & Tip-Off Countdown Helpers (P2-3, P2-4)

    static func remainingClockSeconds(from clock: String) -> Double? {
        let trimmed = clock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Handle "m:ss" / "mm:ss" (normalized by backend for /games/today and /games/date)
        let colonParts = trimmed.split(separator: ":")
        if colonParts.count == 2,
           let minutes = Double(colonParts[0]),
           let seconds = Double(colonParts[1]) {
            return max(0, minutes * 60.0 + seconds)
        }

        // Handle ISO duration "PTxxMxx.xxS" / "PTxx.xxS" (raw boxscore clock)
        if trimmed.hasPrefix("PT") {
            let body = trimmed.dropFirst(2)
            if let mIndex = body.firstIndex(of: "M") {
                let mins = Double(body[..<mIndex]) ?? 0
                let secSlice = body[body.index(after: mIndex)...].replacingOccurrences(of: "S", with: "")
                let secs = Double(secSlice) ?? 0
                return max(0, mins * 60.0 + secs)
            } else if body.hasSuffix("S") {
                let secs = Double(body.dropLast()) ?? 0
                return max(0, secs)
            }
        }

        return nil
    }

    static func formattedClock(from rawClock: String) -> String {
        let trimmed = rawClock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.hasPrefix("PT"), let total = remainingClockSeconds(from: trimmed) {
            let mins = Int(total) / 60
            let secs = Int(total) % 60
            return String(format: "%d:%02d", mins, secs)
        }
        return trimmed
    }

    static func tipOffCountdown(for game: Game, now: Date = Date()) -> String? {
        guard game.isScheduled, let tipOff = tipOffDate(for: game) else {
            return nil
        }
        let remaining = tipOff.timeIntervalSince(now)
        guard remaining > 0 && remaining < 7200 else {
            return nil
        }
        let totalMinutes = max(1, Int(ceil(remaining / 60.0)))
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return mins == 0 ? "in \(hours)h" : "in \(hours)h \(mins)m"
        }
        return "in \(totalMinutes)m"
    }

    static func isWithinTipOffWindow(
        for game: Game,
        windowSeconds: TimeInterval = 300,
        now: Date = Date()
    ) -> Bool {
        guard game.isScheduled, let tipOff = tipOffDate(for: game) else {
            return false
        }
        let remaining = tipOff.timeIntervalSince(now)
        return remaining > 0 && remaining <= windowSeconds
    }

    static func isHalftime(for game: Game) -> Bool {
        game.isLive && game.gameStatusText.localizedCaseInsensitiveContains("half")
    }
}
