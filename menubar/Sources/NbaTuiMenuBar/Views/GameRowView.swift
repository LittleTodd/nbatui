import AppKit
import SwiftUI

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
            return Color.yellow.opacity(0.65)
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
        let barColors = NBATeams.resolvedBarColors(
            awayTricode: game.awayTeam.teamTricode,
            homeTricode: game.homeTeam.teamTricode,
            colorScheme: colorScheme
        )

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                teamLine(
                    team: game.awayTeam,
                    isHome: false,
                    isEmphasized: !game.isFinal || awayWon,
                    barColor: barColors.away,
                    score: game.isScheduled ? nil : game.awayTeam.score
                )
                teamLine(
                    team: game.homeTeam,
                    isHome: true,
                    isEmphasized: !game.isFinal || homeWon,
                    barColor: barColors.home,
                    score: game.isScheduled ? nil : game.homeTeam.score
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            rightStatusView
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(game.isLive ? Color.red.opacity(0.05) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            onSelect?()
        }
    }

    private func isFavoriteTeam(_ team: GameTeam) -> Bool {
        !favoriteTricode.isEmpty
            && team.teamTricode.caseInsensitiveCompare(favoriteTricode) == .orderedSame
    }

    private func teamLine(
        team: GameTeam,
        isHome: Bool,
        isEmphasized: Bool,
        barColor: Color,
        score: Int?
    ) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(barColor)
                .frame(width: 3, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                )

            if isHome {
                Text("@")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Text(team.teamTricode)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(isEmphasized ? .primary : .secondary)
                .frame(width: 34, alignment: .leading)

            Text(team.teamName.isEmpty ? team.teamCity : team.teamName)
                .font(.caption)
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
