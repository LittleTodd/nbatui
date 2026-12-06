import AppKit
import SwiftUI

struct GameRowView: View {
    let game: Game
    let favoriteTricode: String

    private var isFavoriteMatchup: Bool {
        game.involves(tricode: favoriteTricode)
    }

    private var awayWon: Bool {
        game.isFinal && game.awayTeam.score > game.homeTeam.score
    }

    private var homeWon: Bool {
        game.isFinal && game.homeTeam.score > game.awayTeam.score
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                teamLine(
                    team: game.awayTeam,
                    prefix: "@",
                    isHighlighted: awayWon || (!game.isFinal && isFavoriteTeam(game.awayTeam))
                )
                teamLine(
                    team: game.homeTeam,
                    prefix: "vs",
                    isHighlighted: homeWon || (!game.isFinal && isFavoriteTeam(game.homeTeam))
                )
            }

            Spacer(minLength: 8)

            rightStatusView
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isFavoriteMatchup ? Color.primary.opacity(0.24) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
    }

    private func isFavoriteTeam(_ team: GameTeam) -> Bool {
        !favoriteTricode.isEmpty
            && team.teamTricode.caseInsensitiveCompare(favoriteTricode) == .orderedSame
    }

    private func teamLine(team: GameTeam, prefix: String, isHighlighted: Bool) -> some View {
        HStack(spacing: 6) {
            Text(team.teamTricode)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(isHighlighted || !game.isFinal ? .primary : .secondary)
                .frame(width: 34, alignment: .leading)

            Text(team.teamName.isEmpty ? team.teamCity : team.teamName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if isFavoriteTeam(team) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }

            if game.isScheduled && prefix == "@" {
                Text("@")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var rightStatusView: some View {
        if game.isScheduled {
            Text(GameTimeFormatter.formattedScheduledTime(for: game))
                .font(.system(.caption, design: .default, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Text("\(game.awayTeam.score)")
                        .foregroundStyle(awayWon || game.isLive ? .primary : .secondary)
                    Text("–")
                        .foregroundStyle(.tertiary)
                    Text("\(game.homeTeam.score)")
                        .foregroundStyle(homeWon || game.isLive ? .primary : .secondary)
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )

                if game.isLive {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 6, height: 6)
                        Text(MenubarModel.liveStatusText(for: game))
                            .font(.caption2.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                } else {
                    let finalLabel = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
                    Text(finalLabel.isEmpty ? "Final" : finalLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
