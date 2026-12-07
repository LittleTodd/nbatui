import AppKit
import SwiftUI

@MainActor
private enum TeamLogoCache {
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

struct GameRowView: View {
    let game: Game
    let favoriteTricode: String
    var isPinned: Bool = false
    var isCompact: Bool = false
    var onTogglePin: (() -> Void)? = nil
    var onSelect: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false
    @State private var isLivePulsing: Bool = false

    private var isFavoriteMatchup: Bool {
        game.involves(tricode: favoriteTricode)
    }

    private var awayWon: Bool {
        game.isFinal && game.awayTeam.score > game.homeTeam.score
    }

    private var homeWon: Bool {
        game.isFinal && game.homeTeam.score > game.awayTeam.score
    }

    private var borderColor: Color {
        if isFavoriteMatchup {
            return Color.yellow.opacity(isHovered ? 0.65 : 0.45)
        }
        if isPinned {
            return Color.accentColor.opacity(isHovered ? 0.8 : 0.65)
        }
        if game.isLive {
            return Color.red.opacity(isHovered ? 0.42 : 0.28)
        }
        return Color.primary.opacity(isHovered ? 0.18 : 0.08)
    }

    private var borderWidth: CGFloat {
        (isFavoriteMatchup || isPinned) ? 1.5 : 1
    }

    var body: some View {
        let homeAccentColor = NBATeams.team(forTricode: game.homeTeam.teamTricode)?.primaryColor ?? .secondary
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: isCompact ? 3 : 5) {
                teamLine(
                    team: game.awayTeam,
                    isHome: false,
                    isEmphasized: !game.isFinal || awayWon,
                    score: game.isScheduled ? nil : game.awayTeam.score
                )
                teamLine(
                    team: game.homeTeam,
                    isHome: true,
                    isEmphasized: !game.isFinal || homeWon,
                    score: game.isScheduled ? nil : game.homeTeam.score
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            rightStatusView
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isCompact ? 6 : 9)
        .background(
            ZStack {
                cardShape
                    .fill(.thinMaterial)

                cardShape
                    .fill(Color.white.opacity(colorScheme == .dark ? (isHovered ? 0.06 : 0.03) : (isHovered ? 0.55 : 0.42)))

                LinearGradient(
                    colors: [
                        Color.clear,
                        homeAccentColor.opacity(colorScheme == .dark ? 0.14 : 0.07)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                if let homeLogo = TeamLogoCache.image(forTricode: game.homeTeam.teamTricode) {
                    HStack {
                        Spacer()
                        Image(nsImage: homeLogo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: isCompact ? 70 : 82, height: isCompact ? 70 : 82)
                            .opacity(colorScheme == .dark ? 0.18 : 0.13)
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .black.opacity(0.6), location: 0.4),
                                        .init(color: .black, location: 1.0)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .offset(x: -36, y: 2)
                    }
                    .allowsHitTesting(false)
                }

                if game.isLive {
                    cardShape
                        .fill(Color.red.opacity(0.06))
                }
            }
            .clipShape(cardShape)
        )
        .overlay(
            cardShape
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .contentShape(cardShape)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            onSelect?()
        }
    }

    private func isFavoriteTeam(_ team: GameTeam) -> Bool {
        !favoriteTricode.isEmpty
            && team.teamTricode.caseInsensitiveCompare(favoriteTricode) == .orderedSame
    }

    private func displayName(for team: GameTeam) -> String {
        if !team.teamName.isEmpty {
            return team.teamName
        }
        if !team.teamCity.isEmpty {
            return team.teamCity
        }
        return team.teamTricode
    }

    private func teamLine(
        team: GameTeam,
        isHome: Bool,
        isEmphasized: Bool,
        score: Int?
    ) -> some View {
        HStack(spacing: 6) {
            Text(isHome ? "@" : "")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(width: 12, alignment: .center)

            Text(displayName(for: team))
                .font(.system(.subheadline, design: .rounded, weight: isEmphasized ? .semibold : .medium))
                .foregroundStyle(isEmphasized ? .primary : .secondary)
                .lineLimit(1)

            if isFavoriteTeam(team) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.yellow)
            }

            Spacer(minLength: 4)

            if let score {
                Text("\(score)")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isEmphasized ? .primary : .secondary)
                    .frame(minWidth: 28, alignment: .trailing)
            }
        }
    }

    private var rightStatusView: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if let onTogglePin {
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.8))
                        .frame(width: 20, height: 16, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(isPinned || isHovered ? 1 : 0)
                .allowsHitTesting(isPinned || isHovered)
                .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
            }

            statusBadge
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if game.isScheduled {
            VStack(alignment: .trailing, spacing: 2) {
                Text(GameTimeFormatter.formattedScheduledTime(for: game))
                    .font(.system(.caption2, design: .default, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )

                if let countdown = GameTimeFormatter.tipOffCountdown(for: game) {
                    Text(countdown)
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
            }
        } else if game.isLive {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 5, height: 5)
                    .opacity(isLivePulsing ? 0.35 : 1.0)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                            isLivePulsing = true
                        }
                    }
                Text(MenubarModel.liveStatusText(for: game))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.red.opacity(0.12))
            )
        } else {
            let finalText = MenubarModel.finalStatusText(for: game)
            if finalText.caseInsensitiveCompare("Final") != .orderedSame {
                Text(finalText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
        }
    }
}
