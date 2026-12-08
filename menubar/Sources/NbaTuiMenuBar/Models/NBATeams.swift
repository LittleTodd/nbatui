import Foundation
import SwiftUI

struct RGBColorComponents: Sendable, Equatable {
    let r: Double
    let g: Double
    let b: Double

    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        self.r = Double((value >> 16) & 0xFF)
        self.g = Double((value >> 8) & 0xFF)
        self.b = Double(value & 0xFF)
    }

    var swiftUIColor: Color {
        Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    var relativeLuminance: Double {
        func linearize(_ channel: Double) -> Double {
            let c = channel / 255.0
            return c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    func distance(to other: RGBColorComponents) -> Double {
        let dr = r - other.r
        let dg = g - other.g
        let db = b - other.b
        return sqrt(dr * dr + dg * dg + db * db)
    }

    func contrastRatio(against other: RGBColorComponents) -> Double {
        let l1 = relativeLuminance
        let l2 = other.relativeLuminance
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

struct NBATeam: Identifiable, Hashable, Sendable {
    let id: Int
    let tricode: String
    let city: String
    let name: String
    let primaryHex: String
    let secondaryHex: String

    var fullName: String { "\(city) \(name)" }

    var primaryColor: Color {
        RGBColorComponents(hex: primaryHex)?.swiftUIColor ?? .secondary
    }
}

enum NBATeams {
    static let collisionDistanceThreshold: Double = 80.0

    private static let lightCardSurface = RGBColorComponents(hex: "#FFFFFF")!
    private static let darkCardSurface = RGBColorComponents(hex: "#232325")!

    static let all: [NBATeam] = [
        NBATeam(id: 1610612737, tricode: "ATL", city: "Atlanta", name: "Hawks", primaryHex: "#C1D32F", secondaryHex: "#FFCD00"),
        NBATeam(id: 1610612738, tricode: "BOS", city: "Boston", name: "Celtics", primaryHex: "#007A33", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612751, tricode: "BKN", city: "Brooklyn", name: "Nets", primaryHex: "#000000", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612766, tricode: "CHA", city: "Charlotte", name: "Hornets", primaryHex: "#1D1160", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612741, tricode: "CHI", city: "Chicago", name: "Bulls", primaryHex: "#CE1141", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612739, tricode: "CLE", city: "Cleveland", name: "Cavaliers", primaryHex: "#860038", secondaryHex: "#FDB927"),
        NBATeam(id: 1610612742, tricode: "DAL", city: "Dallas", name: "Mavericks", primaryHex: "#00538C", secondaryHex: "#B8C4CA"),
        NBATeam(id: 1610612743, tricode: "DEN", city: "Denver", name: "Nuggets", primaryHex: "#0E2240", secondaryHex: "#FEC524"),
        NBATeam(id: 1610612765, tricode: "DET", city: "Detroit", name: "Pistons", primaryHex: "#C8102E", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612744, tricode: "GSW", city: "Golden State", name: "Warriors", primaryHex: "#1D428A", secondaryHex: "#FFC72C"),
        NBATeam(id: 1610612745, tricode: "HOU", city: "Houston", name: "Rockets", primaryHex: "#CE1141", secondaryHex: "#FDB927"),
        NBATeam(id: 1610612754, tricode: "IND", city: "Indiana", name: "Pacers", primaryHex: "#FDBB30", secondaryHex: "#FDBB30"),
        NBATeam(id: 1610612746, tricode: "LAC", city: "LA", name: "Clippers", primaryHex: "#C8102E", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612747, tricode: "LAL", city: "Los Angeles", name: "Lakers", primaryHex: "#552583", secondaryHex: "#FDB927"),
        NBATeam(id: 1610612763, tricode: "MEM", city: "Memphis", name: "Grizzlies", primaryHex: "#5D76A9", secondaryHex: "#93B3E6"),
        NBATeam(id: 1610612748, tricode: "MIA", city: "Miami", name: "Heat", primaryHex: "#98002E", secondaryHex: "#F9A01B"),
        NBATeam(id: 1610612749, tricode: "MIL", city: "Milwaukee", name: "Bucks", primaryHex: "#00471B", secondaryHex: "#F0EBD2"),
        NBATeam(id: 1610612750, tricode: "MIN", city: "Minnesota", name: "Timberwolves", primaryHex: "#0C2340", secondaryHex: "#78BE20"),
        NBATeam(id: 1610612740, tricode: "NOP", city: "New Orleans", name: "Pelicans", primaryHex: "#0C2340", secondaryHex: "#E5C38C"),
        NBATeam(id: 1610612752, tricode: "NYK", city: "New York", name: "Knicks", primaryHex: "#F58426", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612760, tricode: "OKC", city: "Oklahoma City", name: "Thunder", primaryHex: "#007AC1", secondaryHex: "#FFB81C"),
        NBATeam(id: 1610612753, tricode: "ORL", city: "Orlando", name: "Magic", primaryHex: "#0077C0", secondaryHex: "#C4CED4"),
        NBATeam(id: 1610612755, tricode: "PHI", city: "Philadelphia", name: "76ers", primaryHex: "#006BB6", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612756, tricode: "PHX", city: "Phoenix", name: "Suns", primaryHex: "#1D1160", secondaryHex: "#E56020"),
        NBATeam(id: 1610612757, tricode: "POR", city: "Portland", name: "Trail Blazers", primaryHex: "#E03A3E", secondaryHex: "#E03A3E"),
        NBATeam(id: 1610612758, tricode: "SAC", city: "Sacramento", name: "Kings", primaryHex: "#5A2D81", secondaryHex: "#D4DCE3"),
        NBATeam(id: 1610612759, tricode: "SAS", city: "San Antonio", name: "Spurs", primaryHex: "#C4CED4", secondaryHex: "#EFEFEF"),
        NBATeam(id: 1610612761, tricode: "TOR", city: "Toronto", name: "Raptors", primaryHex: "#CE1141", secondaryHex: "#FFFFFF"),
        NBATeam(id: 1610612762, tricode: "UTA", city: "Utah", name: "Jazz", primaryHex: "#753BBD", secondaryHex: "#A478E0"),
        NBATeam(id: 1610612764, tricode: "WAS", city: "Washington", name: "Wizards", primaryHex: "#002B5C", secondaryHex: "#FF6B6B")
    ]

    static func team(forTricode tricode: String) -> NBATeam? {
        let trimmed = tricode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return all.first { $0.tricode.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    static func team(forId id: Int) -> NBATeam? {
        all.first { $0.id == id }
    }

    static func resolvedBarColors(
        awayTricode: String,
        homeTricode: String,
        colorScheme: ColorScheme
    ) -> (away: Color, home: Color) {
        let neutralFallback = Color.secondary.opacity(0.45)

        guard let awayTeam = team(forTricode: awayTricode),
              let homeTeam = team(forTricode: homeTricode),
              let awayPrimary = RGBColorComponents(hex: awayTeam.primaryHex),
              let homePrimary = RGBColorComponents(hex: homeTeam.primaryHex) else {
            let awayColor = team(forTricode: awayTricode)?.primaryColor ?? neutralFallback
            let homeColor = team(forTricode: homeTricode)?.primaryColor ?? neutralFallback
            return (awayColor, homeColor)
        }

        if awayPrimary.distance(to: homePrimary) >= collisionDistanceThreshold {
            return (awayPrimary.swiftUIColor, homePrimary.swiftUIColor)
        }

        let cardSurface = colorScheme == .dark ? darkCardSurface : lightCardSurface

        if let awaySecondary = RGBColorComponents(hex: awayTeam.secondaryHex),
           awaySecondary.contrastRatio(against: cardSurface) >= 1.45,
           awaySecondary.distance(to: homePrimary) >= collisionDistanceThreshold {
            return (awaySecondary.swiftUIColor, homePrimary.swiftUIColor)
        }

        if let homeSecondary = RGBColorComponents(hex: homeTeam.secondaryHex),
           homeSecondary.contrastRatio(against: cardSurface) >= 1.45,
           awayPrimary.distance(to: homeSecondary) >= collisionDistanceThreshold {
            return (awayPrimary.swiftUIColor, homeSecondary.swiftUIColor)
        }

        return (neutralFallback, homePrimary.swiftUIColor)
    }
}
