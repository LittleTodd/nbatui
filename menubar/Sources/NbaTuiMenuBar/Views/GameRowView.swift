import AppKit
import SwiftUI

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

    private var awayWon: Bool {
        game.isFinal && game.awayTeam.score > game.homeTeam.score
    }

    private var homeWon: Bool {
        game.isFinal && game.homeTeam.score > game.awayTeam.score
    }

    private var hasStatusBadge: Bool {
        if game.isScheduled || game.isLive {
            return true
        }
        return MenubarModel.finalStatusText(for: game).caseInsensitiveCompare("Final") != .orderedSame
    }

    private var showsPinButton: Bool {
        onTogglePin != nil && (isPinned || isHovered)
    }

    private var showsRightColumn: Bool {
        hasStatusBadge || showsPinButton
    }

    private var borderColor: Color {
        if isPinned {
            return Color.accentColor.opacity(isHovered ? 0.75 : 0.55)
        }
        if game.isLive {
            return Color.red.opacity(isHovered ? 0.42 : 0.25)
        }
        return Color.primary.opacity(isHovered ? 0.18 : 0.08)
    }

    private var borderWidth: CGFloat {
        isPinned ? 1.5 : 1
    }

    private var cardSurfaceColor: Color {
        if colorScheme == .dark {
            return Color.white.opacity(isHovered ? 0.11 : 0.07)
        }
        return Color.white.opacity(isHovered ? 0.90 : 0.78)
    }

    var body: some View {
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

            if showsRightColumn {
                rightStatusView
                    .transition(.opacity)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, isCompact ? 6 : 9)
        .background(
            cardShape
                .fill(cardSurfaceColor)
                .overlay {
                    if let homeLogo = TeamLogoCache.image(forTricode: game.homeTeam.teamTricode) {
                        Image(nsImage: homeLogo)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: isCompact ? 38 : 44, height: isCompact ? 38 : 44)
                            .opacity(colorScheme == .dark ? 0.14 : 0.10)
                            .mask(
                                LinearGradient(
                                    stops: [
                                        .init(color: .clear, location: 0.0),
                                        .init(color: .black.opacity(0.75), location: 0.22),
                                        .init(color: .black, location: 0.78),
                                        .init(color: .clear, location: 1.0)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.trailing, hasStatusBadge ? 98 : 62)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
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
        HStack(spacing: 5) {
            Text(isHome ? "@" : "")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(width: 10, alignment: .center)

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
            if let onTogglePin, showsPinButton {
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isPinned ? Color.accentColor : Color.secondary.opacity(0.85))
                        .frame(width: 18, height: 16, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isPinned ? "Unpin from menu bar" : "Pin to menu bar")
            }

            if hasStatusBadge {
                statusBadge
            }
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
                    .onDisappear {
                        isLivePulsing = false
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
