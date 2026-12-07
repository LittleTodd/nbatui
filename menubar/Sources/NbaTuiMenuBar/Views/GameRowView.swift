import AppKit
import SwiftUI

@MainActor
private enum TeamLogoCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(forTricode tricode: String) -> NSImage? {
        let key = tricode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !key.isEmpty else { return nil }

        if let cached = cache.object(forKey: key as NSString) {
            return cached
        }

        guard let url = Bundle.module.url(forResource: key, withExtension: "svg", subdirectory: "Logos"),
              let image = NSImage(contentsOf: url) else {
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
    var onTogglePin: (() -> Void)? = nil
    var onSelect: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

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
            return Color.yellow.opacity(0.45)
        }
        if isPinned {
            return Color.accentColor.opacity(0.65)
        }
        if game.isLive {
            return Color.red.opacity(0.28)
        }
        return Color.primary.opacity(0.08)
    }

    private var borderWidth: CGFloat {
        (isFavoriteMatchup || isPinned) ? 1.5 : 1
    }

    var body: some View {
        let homeAccentColor = NBATeams.team(forTricode: game.homeTeam.teamTricode)?.primaryColor ?? .secondary
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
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
        .padding(.vertical, 9)
        .background(
            ZStack {
                cardShape
                    .fill(Color(nsColor: .controlBackgroundColor))

                LinearGradient(
                    colors: [
                        Color.clear,
                        homeAccentColor.opacity(colorScheme == .dark ? 0.12 : 0.06)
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
                            .frame(width: 82, height: 82)
                            .opacity(colorScheme == .dark ? 0.17 : 0.12)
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
                        .fill(Color.red.opacity(0.05))
                }
            }
            .clipShape(cardShape)
        )
        .overlay(
            cardShape
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .contentShape(cardShape)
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
                        .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.7))
                        .frame(width: 20, height: 16, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
                            .fill(Color.primary.opacity(0.05))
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
                Text(MenubarModel.liveStatusText(for: game))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.red.opacity(0.10))
            )
        } else {
            Text(MenubarModel.finalStatusText(for: game))
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        }
    }
}
