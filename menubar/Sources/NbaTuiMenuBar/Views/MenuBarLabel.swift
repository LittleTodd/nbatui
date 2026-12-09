import AppKit
import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    var body: some View {
        Group {
            if let game = model.selectedTickerGame {
                scoreboardView(for: game)
            } else {
                minimalIconView
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.tickerText ?? "NBA Scores")
    }

    @ViewBuilder
    private func scoreboardView(for game: Game) -> some View {
        let templateImage = MenuBarScoreboardRenderer.templateScoreboardImage(
            for: game,
            compact: model.compactTickerEnabled,
            fontTheme: model.fontTheme
        )

        if game.isLive {
            HStack(spacing: 4) {
                Image(nsImage: MenuBarScoreboardRenderer.liveAccentBarImage())
                    .renderingMode(.original)
                    .accessibilityHidden(true)

                Image(nsImage: templateImage)
                    .accessibilityHidden(true)
            }
        } else {
            Image(nsImage: templateImage)
                .accessibilityHidden(true)
        }
    }

    private var minimalIconView: some View {
        let icon = LucideBasketballGlyph.minimalTemplateNSImage(size: 16, strokeWidth: 1.55)
        let hasLive = model.liveGameCount > 0

        return ZStack(alignment: .topTrailing) {
            Image(nsImage: icon)
                .accessibilityHidden(true)

            if hasLive {
                Image(nsImage: MenuBarScoreboardRenderer.liveDotImage())
                    .renderingMode(.original)
                    .offset(x: 2, y: -1)
                    .accessibilityHidden(true)
            }
        }
    }
}

enum MenuBarScoreboardRenderer {
    private static let barHeight: CGFloat = 22
    private static let liveAccentColor = NSColor(srgbRed: 1.0, green: 0.353, blue: 0.212, alpha: 1.0)
    @MainActor private static var cachedImages: [String: NSImage] = [:]
    @MainActor private static var cachedOrder: [String] = []
    @MainActor private static var cachedLiveBar: NSImage?
    @MainActor private static var cachedLiveDot: NSImage?

    @MainActor
    static func liveAccentBarImage() -> NSImage {
        if let cachedLiveBar {
            return cachedLiveBar
        }
        let color = liveAccentColor
        let size = NSSize(width: 2.5, height: 15)
        let image = NSImage(size: size, flipped: true) { rect in
            let path = NSBezierPath(roundedRect: rect, xRadius: 1.25, yRadius: 1.25)
            color.setFill()
            path.fill()
            return true
        }
        image.isTemplate = false
        cachedLiveBar = image
        return image
    }

    @MainActor
    static func liveDotImage() -> NSImage {
        if let cachedLiveDot {
            return cachedLiveDot
        }
        let color = liveAccentColor
        let size = NSSize(width: 5, height: 5)
        let image = NSImage(size: size, flipped: true) { rect in
            let path = NSBezierPath(ovalIn: rect)
            color.setFill()
            path.fill()
            return true
        }
        image.isTemplate = false
        cachedLiveDot = image
        return image
    }

    @MainActor
    static func templateScoreboardImage(
        for game: Game,
        compact: Bool,
        fontTheme: AppFontTheme
    ) -> NSImage {
        let awayCode = game.awayTeam.teamTricode
        let homeCode = game.homeTeam.teamTricode

        let statusLines: [String]
        if game.isLive {
            statusLines = compact ? [] : liveStatusLines(for: game)
        } else if game.isFinal {
            statusLines = compact ? [] : [shortFinalLabel(for: game)]
        } else {
            let tipOff = GameTimeFormatter.formattedScheduledTime(for: game)
            statusLines = tipOff.isEmpty ? [] : [tipOff]
        }

        let cacheKey = [
            "\(game.gameStatus)",
            awayCode,
            "\(game.awayTeam.score)",
            homeCode,
            "\(game.homeTeam.score)",
            statusLines.joined(separator: "|"),
            compact ? "1" : "0",
            fontTheme.rawValue
        ].joined(separator: ":")

        if let cached = cachedImages[cacheKey] {
            return cached
        }

        let image: NSImage
        if game.isScheduled {
            image = renderScheduledImage(
                awayCode: awayCode,
                homeCode: homeCode,
                tipOffText: statusLines.first
            )
        } else {
            image = renderScoreImage(
                awayCode: awayCode,
                awayScore: game.awayTeam.score,
                homeCode: homeCode,
                homeScore: game.homeTeam.score,
                isLive: game.isLive,
                statusLines: statusLines,
                fontTheme: fontTheme
            )
        }

        cacheImage(image, forKey: cacheKey)
        return image
    }

    // MARK: - Live & Final Two-Row Micro-Stack

    private static func renderScoreImage(
        awayCode: String,
        awayScore: Int,
        homeCode: String,
        homeScore: Int,
        isLive: Bool,
        statusLines: [String],
        fontTheme: AppFontTheme
    ) -> NSImage {
        let awayLeads = awayScore > homeScore
        let homeLeads = homeScore > awayScore
        let isTied = awayScore == homeScore

        let awayTeamAlpha: CGFloat = (awayLeads || isTied) ? 0.88 : (isLive ? 0.52 : 0.45)
        let homeTeamAlpha: CGFloat = (homeLeads || isTied) ? 0.88 : (isLive ? 0.52 : 0.45)
        let awayScoreAlpha: CGFloat = (awayLeads || isTied) ? 1.0 : (isLive ? 0.58 : 0.48)
        let homeScoreAlpha: CGFloat = (homeLeads || isTied) ? 1.0 : (isLive ? 0.58 : 0.48)

        let awayTeamAttr = makeAttributed(
            awayCode,
            font: teamFont(isLeading: awayLeads || isTied),
            alpha: awayTeamAlpha,
            kern: 0.35
        )
        let homeTeamAttr = makeAttributed(
            homeCode,
            font: teamFont(isLeading: homeLeads || isTied),
            alpha: homeTeamAlpha,
            kern: 0.35
        )
        let awayScoreAttr = makeAttributed(
            "\(awayScore)",
            font: scoreFont(isLeading: awayLeads || isTied, theme: fontTheme),
            alpha: awayScoreAlpha
        )
        let homeScoreAttr = makeAttributed(
            "\(homeScore)",
            font: scoreFont(isLeading: homeLeads || isTied, theme: fontTheme),
            alpha: homeScoreAlpha
        )

        let statusAttrs: [NSAttributedString] = statusLines.enumerated().map { idx, text in
            if statusLines.count == 2 {
                let isTop = idx == 0
                return makeAttributed(
                    text,
                    font: isTop
                        ? NSFont.systemFont(ofSize: 8.0, weight: .semibold)
                        : NSFont.monospacedDigitSystemFont(ofSize: 8.0, weight: .medium),
                    alpha: isTop ? 0.84 : 0.54
                )
            } else {
                return makeAttributed(
                    text,
                    font: NSFont.systemFont(ofSize: 8.5, weight: .semibold),
                    alpha: isLive ? 0.72 : 0.52
                )
            }
        }

        let leftBarInset: CGFloat = isLive ? 0 : 6.0 // 2pt muted bar + 4pt gap for Final
        let teamWidth = ceil(max(awayTeamAttr.size().width, homeTeamAttr.size().width))
        let teamScoreGap: CGFloat = 5.0
        let scoreWidth = ceil(max(awayScoreAttr.size().width, homeScoreAttr.size().width))

        let hasStatus = !statusAttrs.isEmpty
        let dividerGap: CGFloat = 5.0
        let dividerWidth: CGFloat = 1.0
        let statusWidth = hasStatus
            ? ceil(statusAttrs.map { $0.size().width }.max() ?? 0)
            : 0

        let totalWidth = leftBarInset
            + teamWidth
            + teamScoreGap
            + scoreWidth
            + (hasStatus ? dividerGap + dividerWidth + dividerGap + statusWidth : 0)

        let imageSize = NSSize(width: ceil(totalWidth), height: barHeight)
        let image = NSImage(size: imageSize, flipped: true) { _ in
            if !isLive {
                let barRect = NSRect(x: 0, y: 4.0, width: 2.0, height: 14.0)
                let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.0, yRadius: 1.0)
                NSColor(white: 0, alpha: 0.25).setFill()
                barPath.fill()
            }

            let topCenterY: CGFloat = 6.2
            let bottomCenterY: CGFloat = 15.8

            drawCenteredVertically(awayTeamAttr, x: leftBarInset, centerY: topCenterY)
            drawCenteredVertically(homeTeamAttr, x: leftBarInset, centerY: bottomCenterY)

            let scoreRightX = leftBarInset + teamWidth + teamScoreGap + scoreWidth
            drawCenteredVertically(
                awayScoreAttr,
                x: scoreRightX - awayScoreAttr.size().width,
                centerY: topCenterY
            )
            drawCenteredVertically(
                homeScoreAttr,
                x: scoreRightX - homeScoreAttr.size().width,
                centerY: bottomCenterY
            )

            if hasStatus {
                let dividerX = scoreRightX + dividerGap
                let dividerRect = NSRect(x: dividerX, y: 4.5, width: dividerWidth, height: 13.0)
                NSColor(white: 0, alpha: 0.22).setFill()
                dividerRect.fill()

                let statusOriginX = dividerX + dividerWidth + dividerGap
                if statusAttrs.count == 2 {
                    let topAttr = statusAttrs[0]
                    let botAttr = statusAttrs[1]
                    drawCenteredVertically(
                        topAttr,
                        x: statusOriginX + (statusWidth - topAttr.size().width) / 2,
                        centerY: topCenterY
                    )
                    drawCenteredVertically(
                        botAttr,
                        x: statusOriginX + (statusWidth - botAttr.size().width) / 2,
                        centerY: bottomCenterY
                    )
                } else if let single = statusAttrs.first {
                    drawCenteredVertically(
                        single,
                        x: statusOriginX + (statusWidth - single.size().width) / 2,
                        centerY: barHeight / 2
                    )
                }
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Scheduled Two-Row Matchup

    private static func renderScheduledImage(
        awayCode: String,
        homeCode: String,
        tipOffText: String?
    ) -> NSImage {
        let awayAttr = makeAttributed(awayCode, font: teamFont(isLeading: true), alpha: 0.86, kern: 0.35)
        let homeAttr = makeAttributed(homeCode, font: teamFont(isLeading: true), alpha: 0.86, kern: 0.35)

        let tipOffAttr: NSAttributedString? = tipOffText.map {
            makeAttributed(
                $0,
                font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
                alpha: 0.78
            )
        }

        let leftBarInset: CGFloat = 6.0
        let teamWidth = ceil(max(awayAttr.size().width, homeAttr.size().width))
        let dividerGap: CGFloat = 5.0
        let dividerWidth: CGFloat = 1.0
        let timeWidth = tipOffAttr.map { ceil($0.size().width) } ?? 0

        let totalWidth = leftBarInset
            + teamWidth
            + (tipOffAttr != nil ? dividerGap + dividerWidth + dividerGap + timeWidth : 0)

        let imageSize = NSSize(width: ceil(totalWidth), height: barHeight)
        let image = NSImage(size: imageSize, flipped: true) { _ in
            let barRect = NSRect(x: 0, y: 4.0, width: 2.0, height: 14.0)
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.0, yRadius: 1.0)
            NSColor(white: 0, alpha: 0.22).setFill()
            barPath.fill()

            drawCenteredVertically(awayAttr, x: leftBarInset, centerY: 6.2)
            drawCenteredVertically(homeAttr, x: leftBarInset, centerY: 15.8)

            if let tipOffAttr {
                let dividerX = leftBarInset + teamWidth + dividerGap
                let dividerRect = NSRect(x: dividerX, y: 4.5, width: dividerWidth, height: 13.0)
                NSColor(white: 0, alpha: 0.22).setFill()
                dividerRect.fill()

                drawCenteredVertically(
                    tipOffAttr,
                    x: dividerX + dividerWidth + dividerGap,
                    centerY: barHeight / 2
                )
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Formatting & Typography Helpers

    private static func liveStatusLines(for game: Game) -> [String] {
        let clock = game.gameClock.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawStatus = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)

        if rawStatus.localizedCaseInsensitiveContains("half") {
            return ["HALF"]
        }

        if game.period > 0 {
            let periodLabel: String
            if game.period <= 4 {
                periodLabel = "Q\(game.period)"
            } else if game.period == 5 {
                periodLabel = "OT"
            } else {
                periodLabel = "OT\(game.period - 4)"
            }

            let isZeroOrEmpty = clock.isEmpty || clock == "0:00" || clock == "00:00"
            if isZeroOrEmpty {
                if rawStatus.localizedCaseInsensitiveContains("end") {
                    return ["END", periodLabel]
                }
                return [periodLabel]
            }
            return [periodLabel, clock]
        }

        return [rawStatus.isEmpty ? "LIVE" : rawStatus]
    }

    private static func shortFinalLabel(for game: Game) -> String {
        if game.period > 4 {
            let otCount = game.period - 4
            return otCount == 1 ? "F/OT" : "F/\(otCount)OT"
        }
        let raw = game.gameStatusText.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.localizedCaseInsensitiveContains("OT") {
            return raw.replacingOccurrences(of: "Final", with: "F", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespaces)
        }
        return "F"
    }

    private static func teamFont(isLeading: Bool) -> NSFont {
        NSFont.systemFont(ofSize: 8.5, weight: isLeading ? .semibold : .medium)
    }

    private static func scoreFont(isLeading: Bool, theme: AppFontTheme) -> NSFont {
        if theme == .broadcast {
            let psName = isLeading ? "BarlowCondensed-Bold" : "BarlowCondensed-SemiBold"
            if let custom = NSFont(name: psName, size: 11.5) {
                return custom
            }
        }
        return NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: isLeading ? .bold : .medium)
    }

    private static func makeAttributed(
        _ string: String,
        font: NSFont,
        alpha: CGFloat,
        kern: CGFloat = 0
    ) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(white: 0, alpha: alpha)
        ]
        if kern != 0 {
            attrs[.kern] = kern
        }
        return NSAttributedString(string: string, attributes: attrs)
    }

    private static func drawCenteredVertically(
        _ attr: NSAttributedString,
        x: CGFloat,
        centerY: CGFloat
    ) {
        let size = attr.size()
        let y = (centerY - size.height / 2).rounded(.toNearestOrAwayFromZero)
        attr.draw(at: NSPoint(x: x, y: y))
    }

    @MainActor
    private static func cacheImage(_ image: NSImage, forKey key: String) {
        cachedImages[key] = image
        cachedOrder.append(key)
        let maxEntries = 32
        while cachedOrder.count > maxEntries {
            let evicted = cachedOrder.removeFirst()
            cachedImages.removeValue(forKey: evicted)
        }
    }
}
