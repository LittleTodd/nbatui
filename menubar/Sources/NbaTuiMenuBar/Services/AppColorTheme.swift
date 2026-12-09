import SwiftUI

/// Centralized dual-mode Liquid Glass palette:
/// - Dark Mode: "Team-Tinted Prism Glass" (smoked graphite outer shell + luminous team-tinted cards)
/// - Light Mode: "Alpine Cobalt" (glacier-white frosted glass + deep navy-ink typography + royal cobalt & coral accents)
struct AppPalette {
    let colorScheme: ColorScheme

    var isDark: Bool { colorScheme == .dark }

    // MARK: - Core Semantic Colors

    /// Deep navy-ink in light mode (#0F172A); crisp luminous white in dark mode.
    var primaryText: Color {
        isDark
            ? Color.white.opacity(0.96)
            : Color(red: 0.059, green: 0.090, blue: 0.165)
    }

    /// Clean cool slate in light mode (#64748B); refined silver-gray in dark mode.
    var secondaryText: Color {
        isDark
            ? Color.white.opacity(0.60)
            : Color(red: 0.392, green: 0.455, blue: 0.545)
    }

    var tertiaryText: Color {
        isDark
            ? Color.white.opacity(0.45)
            : Color(red: 0.44, green: 0.50, blue: 0.60).opacity(0.85)
    }

    /// Royal cobalt blue (#2563EB) in light mode; bright icy white in dark mode.
    var cobaltAccent: Color {
        Color(red: 0.145, green: 0.388, blue: 0.922)
    }

    /// Coral-red accent (#E11D48) used for Final section header in Alpine Cobalt light mode.
    var coralAccent: Color {
        Color(red: 0.882, green: 0.114, blue: 0.282)
    }

    /// Live crimson accent.
    var liveAccent: Color {
        isDark
            ? Color(red: 1.0, green: 0.36, blue: 0.38)
            : Color(red: 0.863, green: 0.149, blue: 0.149)
    }

    /// Winning score foreground color.
    var winningScoreColor: Color {
        isDark ? Color.white : cobaltAccent
    }

    /// Emphasized (non-winning / in-progress) score foreground color.
    var standardScoreColor: Color {
        primaryText
    }

    /// Footer action icon accent (trophy / terminal).
    var actionIconColor: Color {
        isDark ? Color.white.opacity(0.92) : cobaltAccent
    }

    /// Section header color by game section kind.
    enum SectionKind {
        case live
        case scheduled
        case final
        case neutral
    }

    func sectionHeaderColor(for kind: SectionKind) -> Color {
        if isDark {
            switch kind {
            case .live: return liveAccent
            case .scheduled, .final, .neutral: return Color.white.opacity(0.84)
            }
        } else {
            switch kind {
            case .live: return liveAccent
            case .final: return coralAccent
            case .scheduled: return cobaltAccent
            case .neutral: return primaryText.opacity(0.78)
            }
        }
    }

    // MARK: - Outer Panel Backdrop

    @ViewBuilder
    var panelBackdrop: some View {
        if isDark {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.07, blue: 0.09).opacity(0.30),
                    Color(red: 0.04, green: 0.05, blue: 0.07).opacity(0.38)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            LinearGradient(
                colors: [
                    Color(red: 0.86, green: 0.93, blue: 1.0).opacity(0.28),
                    Color(red: 0.78, green: 0.89, blue: 0.99).opacity(0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    // MARK: - Neutral Card Surfaces (Detail, Settings, Standings)

    func surfaceFill(isHovered: Bool = false) -> Color {
        if isDark {
            return Color(red: 0.08, green: 0.09, blue: 0.11).opacity(isHovered ? 0.54 : 0.44)
        } else {
            return Color.white.opacity(isHovered ? 0.72 : 0.58)
        }
    }

    func lightGlacierSheen(isHovered: Bool = false) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isHovered ? 0.62 : 0.50),
                Color(red: 0.91, green: 0.96, blue: 1.0).opacity(isHovered ? 0.22 : 0.14)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    func lightGlacierRimGradient(isHovered: Bool = false) -> LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(isHovered ? 0.98 : 0.92),
                Color(red: 0.82, green: 0.90, blue: 0.99).opacity(isHovered ? 0.72 : 0.55),
                Color(red: 0.58, green: 0.70, blue: 0.86).opacity(isHovered ? 0.44 : 0.30)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var cardShadowColor: Color {
        isDark
            ? Color.black.opacity(0.28)
            : Color(red: 0.08, green: 0.20, blue: 0.40).opacity(0.09)
    }

    // MARK: - Dark Mode Team-Tinted Prism Colors

    /// Returns a vibrant, glass-friendly luminous team color for dark-mode Prism cards.
    /// Near-black team primaries (BKN, DEN, MIN, NOP, CHA, PHX, MIL, WAS, SAS) are tuned
    /// to rich luminous shades so every NBA team produces a crisp jewel-like glass glow.
    static func prismTintColor(forTricode tricode: String) -> Color {
        let code = tricode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let tunedHex = prismTunedHexByTricode[code],
           let rgb = RGBColorComponents(hex: tunedHex) {
            return rgb.swiftUIColor
        }
        if let team = NBATeams.team(forTricode: code) {
            if let primary = RGBColorComponents(hex: team.primaryHex),
               primary.relativeLuminance >= 0.045 {
                return primary.swiftUIColor
            }
            if let secondary = RGBColorComponents(hex: team.secondaryHex),
               secondary.relativeLuminance >= 0.08 {
                return secondary.swiftUIColor
            }
            return team.primaryColor
        }
        return Color(red: 0.58, green: 0.64, blue: 0.72)
    }

    private static let prismTunedHexByTricode: [String: String] = [
        "ATL": "#E03A3E", // Hawks Torch Red
        "BOS": "#10B981", // Celtics Luminous Emerald
        "BKN": "#94A3B8", // Nets Smoked Platinum
        "CHA": "#008CA8", // Hornets Teal
        "CHI": "#EF233C", // Bulls Crimson
        "CLE": "#B91C4A", // Cavaliers Wine
        "DAL": "#0284C7", // Mavericks Royal Blue
        "DEN": "#F59E0B", // Nuggets Sunshine Gold
        "DET": "#E11D48", // Pistons Red
        "GSW": "#2563EB", // Warriors Royal Blue
        "HOU": "#EF233C", // Rockets Red
        "IND": "#F5B82E", // Pacers Gold
        "LAC": "#DC2626", // Clippers Red
        "LAL": "#7C3AED", // Lakers Forum Purple
        "MEM": "#60A5FA", // Grizzlies Beale St Blue
        "MIA": "#E11D48", // Heat Flame Red
        "MIL": "#15803D", // Bucks Good Land Green
        "MIN": "#22C55E", // Timberwolves Aurora Green
        "NOP": "#D4AF6A", // Pelicans Champagne Gold
        "NYK": "#F97316", // Knicks Orange
        "OKC": "#0EA5E9", // Thunder Sky Blue
        "ORL": "#0284C7", // Magic Blue
        "PHI": "#2563EB", // 76ers Blue
        "PHX": "#F97316", // Suns Orange
        "POR": "#EF4444", // Blazers Red
        "SAC": "#8B5CF6", // Kings Purple
        "SAS": "#8DB8C4", // Spurs Fiesta Silver-Teal
        "TOR": "#E11D48", // Raptors Red
        "UTA": "#9333EA", // Jazz Mountain Purple
        "WAS": "#3B82F6"  // Wizards Cobalt Blue
    ]
}
