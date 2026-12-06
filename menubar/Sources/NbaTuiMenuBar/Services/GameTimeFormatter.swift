import Foundation

enum GameTimeFormatter {
    /// Resolves the tip-off instant for a game using `gameTimeUTC` (ignoring placeholder
    /// midnight timestamps like `T00:00:00`) or by parsing `"h:mm a ET"` from `gameStatusText`
    /// in `America/New_York` anchored to `localDate` (or the `gameTimeUTC` date prefix).
    static func tipOffDate(for game: Game) -> Date? {
        if let utcString = game.gameTimeUTC?.trimmingCharacters(in: .whitespacesAndNewlines),
           !utcString.isEmpty,
           !isMidnightDatePlaceholder(utcString),
           let parsedUTC = parseISO8601UTC(utcString) {
            return parsedUTC
        }

        let anchorDate: String? = {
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

    /// Formats a scheduled game's tip-off time in `TimeZone.current`, falling back to raw `gameStatusText`.
    static func formattedScheduledTime(for game: Game) -> String {
        if let date = tipOffDate(for: game) {
            let formatter = DateFormatter()
            formatter.locale = Locale.current
            formatter.timeZone = TimeZone.current
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }

        let raw = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? "TBD" : raw
    }

    static func parseETTime(_ statusText: String, anchoredToDate dateString: String) -> Date? {
        let trimmedStatus = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedStatus.isEmpty, dateString.count >= 10 else { return nil }

        let pattern = #"(\d{1,2}):(\d{2})\s*(am|pm)\s*et"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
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

        let dateParts = String(dateString.prefix(10)).split(separator: "-")
        guard dateParts.count == 3,
              let year = Int(dateParts[0]),
              let month = Int(dateParts[1]),
              let day = Int(dateParts[2]),
              let easternTimeZone = TimeZone(identifier: "America/New_York") else {
            return nil
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = easternTimeZone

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

    private static func isMidnightDatePlaceholder(_ utcString: String) -> Bool {
        utcString.hasSuffix("T00:00:00") || utcString.hasSuffix("T00:00:00Z")
    }

    private static func parseISO8601UTC(_ utcString: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: utcString) {
            return date
        }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: utcString)
    }
}
