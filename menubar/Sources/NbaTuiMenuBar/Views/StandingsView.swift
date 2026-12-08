import SwiftUI

struct StandingsView: View {
    private enum ConferenceTab: String, CaseIterable, Identifiable {
        case east = "East"
        case west = "West"

        var id: String { rawValue }
        var title: String {
            switch self {
            case .east: return "Eastern"
            case .west: return "Western"
            }
        }
    }

    @Bindable var model: MenubarModel
    @Bindable var presentationState: StandingsPresentationState
    var maxHeight: CGFloat = 560
    var onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: ConferenceTab = .east
    @State private var isLoading: Bool = false
    @State private var didPickInitialTab: Bool = false

    private var entriesForSelectedConference: [StandingEntry] {
        model.standingsByTeamId.values
            .filter { $0.conference.caseInsensitiveCompare(selectedTab.rawValue) == .orderedSame }
            .sorted { lhs, rhs in
                if lhs.playoffRank != rhs.playoffRank {
                    return lhs.playoffRank < rhs.playoffRank
                }
                if lhs.wins != rhs.wins {
                    return lhs.wins > rhs.wins
                }
                return lhs.losses < rhs.losses
            }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                headerBar
                conferenceTabs

                if isLoading && model.standingsByTeamId.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Loading NBA standings…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                } else if entriesForSelectedConference.isEmpty {
                    VStack(spacing: 10) {
                        Text("Standings unavailable")
                            .font(.subheadline.weight(.semibold))
                        Text("Make sure the local nbatui data service is running.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Retry") {
                            Task { await refreshStandings(force: true) }
                        }
                        .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                } else {
                    standingsTable(entries: entriesForSelectedConference)
                }
            }
            .padding(14)
            .frame(width: 404, alignment: .top)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if colorScheme == .dark {
                        shape.fill(Color.black.opacity(0.18))
                    } else {
                        shape.fill(Color.white.opacity(0.18))
                    }
                }
            )
            .overlay(
                shape.strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.65),
                    lineWidth: 1
                )
            )
            .clipShape(shape)
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.16),
                radius: 12,
                x: 0,
                y: 6
            )
            .scaleEffect(
                x: presentationState.isPresented ? 1.0 : 0.96,
                y: presentationState.isPresented ? 1.0 : 0.06,
                anchor: .top
            )
            .offset(y: presentationState.isPresented ? 0 : -10)
            .opacity(presentationState.isPresented ? 1.0 : 0.0)

            Spacer(minLength: 0)
        }
        .frame(width: 404, height: maxHeight, alignment: .top)
        .task {
            await refreshStandings(force: false)
            pickInitialConferenceIfNeeded()
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)

            Text("NBA Standings")
                .font(.system(.headline, design: .rounded, weight: .bold))

            Spacer()

            Button {
                Task { await refreshStandings(force: true) }
            } label: {
                Group {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
                .frame(width: 26, height: 26)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
            )
            .disabled(isLoading)
            .help("Refresh standings")

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 26, height: 26)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
            )
            .help("Close standings")
        }
    }

    private var conferenceTabs: some View {
        HStack(spacing: 4) {
            ForEach(ConferenceTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        selectedTab = tab
                    }
                } label: {
                    Text(tab.title)
                        .font(.system(.caption, design: .rounded, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    isSelected
                                        ? (colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.85))
                                        : Color.clear
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.26) : Color.primary.opacity(0.07))
        )
    }

    private func standingsTable(entries: [StandingEntry]) -> some View {
        let leader = entries.first

        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                Text("#")
                    .frame(width: 18, alignment: .center)
                Text("TEAM")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("W")
                    .frame(width: 24, alignment: .trailing)
                Text("L")
                    .frame(width: 24, alignment: .trailing)
                Text("PCT")
                    .frame(width: 34, alignment: .trailing)
                Text("GB")
                    .frame(width: 28, alignment: .trailing)
                Text("L10")
                    .frame(width: 32, alignment: .trailing)
                Text("STRK")
                    .frame(width: 32, alignment: .trailing)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()
                .opacity(colorScheme == .dark ? 0.35 : 0.6)

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    standingRow(entry: entry, leader: leader, index: index)

                    if entry.playoffRank == 6 {
                        cutoffDivider(label: "Play-In Cutoff")
                    } else if entry.playoffRank == 10 {
                        cutoffDivider(label: "Lottery Cutoff")
                    }
                }
            }
            .padding(.vertical, 3)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.65),
                    lineWidth: 1
                )
        )
    }

    private func standingRow(entry: StandingEntry, leader: StandingEntry?, index: Int) -> some View {
        let tricode = resolvedTricode(for: entry)
        let isFavorite = !model.favoriteTeamTricode.isEmpty
            && tricode.caseInsensitiveCompare(model.favoriteTeamTricode) == .orderedSame
        let isPlayoffSeed = entry.playoffRank >= 1 && entry.playoffRank <= 6
        let isPlayInSeed = entry.playoffRank >= 7 && entry.playoffRank <= 10
        let streakText = entry.currentStreak.trimmingCharacters(in: .whitespacesAndNewlines)
        let isWinStreak = streakText.uppercased().hasPrefix("W")
        let isLossStreak = streakText.uppercased().hasPrefix("L")

        return HStack(spacing: 5) {
            Text("\(entry.playoffRank)")
                .font(.system(.caption2, design: .rounded, weight: isPlayoffSeed ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(
                    isPlayoffSeed
                        ? Color.primary
                        : (isPlayInSeed ? Color.orange : Color.secondary)
                )
                .frame(width: 18, alignment: .center)

            HStack(spacing: 6) {
                TeamLogoView(tricode: tricode, size: 16)
                Text(displayName(for: entry))
                    .font(.system(.caption, design: .rounded, weight: isFavorite ? .bold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.yellow)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(entry.wins)")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .frame(width: 24, alignment: .trailing)

            Text("\(entry.losses)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)

            Text(formattedWinPct(wins: entry.wins, losses: entry.losses))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)

            Text(formattedGamesBack(entry: entry, leader: leader))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .trailing)

            Text(entry.l10.isEmpty ? "–" : entry.l10)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .trailing)

            Text(streakText.isEmpty ? "–" : streakText)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(
                    isWinStreak ? Color.green : (isLossStreak ? Color.red : Color.secondary)
                )
                .frame(width: 32, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isFavorite
                        ? Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.12)
                        : (index.isMultiple(of: 2)
                            ? Color.clear
                            : Color.primary.opacity(colorScheme == .dark ? 0.03 : 0.025))
                )
                .padding(.horizontal, 4)
        )
    }

    private func cutoffDivider(label: String) -> some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.14))
                .frame(height: 0.75)

            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)

            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.14))
                .frame(height: 0.75)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2.5)
    }

    private func resolvedTricode(for entry: StandingEntry) -> String {
        let raw = entry.teamAbbreviation.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty { return raw }
        return NBATeams.team(forId: entry.teamId)?.tricode ?? ""
    }

    private func displayName(for entry: StandingEntry) -> String {
        if !entry.teamName.isEmpty { return entry.teamName }
        if !entry.teamCity.isEmpty { return entry.teamCity }
        return resolvedTricode(for: entry)
    }

    private func formattedWinPct(wins: Int, losses: Int) -> String {
        let total = wins + losses
        guard total > 0 else { return ".000" }
        let pct = Double(wins) / Double(total)
        if pct >= 1.0 { return "1.000" }
        return String(format: ".%03d", Int((pct * 1000.0).rounded()))
    }

    private func formattedGamesBack(entry: StandingEntry, leader: StandingEntry?) -> String {
        guard let leader, entry.id != leader.id else { return "–" }
        let gb = Double((leader.wins - entry.wins) + (entry.losses - leader.losses)) / 2.0
        if gb <= 0.01 { return "–" }
        if abs(gb - gb.rounded()) < 0.05 {
            return String(format: "%.0f", gb)
        }
        return String(format: "%.1f", gb)
    }

    private func refreshStandings(force: Bool) async {
        isLoading = true
        defer { isLoading = false }
        await model.loadStandingsIfNeeded(force: force)
    }

    private func pickInitialConferenceIfNeeded() {
        guard !didPickInitialTab else { return }
        didPickInitialTab = true
        guard !model.favoriteTeamTricode.isEmpty,
              let favTeam = NBATeams.team(forTricode: model.favoriteTeamTricode),
              let entry = model.standingsByTeamId[favTeam.id] else {
            return
        }
        if entry.conference.caseInsensitiveCompare("West") == .orderedSame {
            selectedTab = .west
        } else if entry.conference.caseInsensitiveCompare("East") == .orderedSame {
            selectedTab = .east
        }
    }
}
