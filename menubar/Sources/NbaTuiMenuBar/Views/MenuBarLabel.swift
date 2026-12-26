import AppKit
import SwiftUI

struct MenuBarLabel: View {
    let model: MenubarModel

    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion

    var body: some View {
        let clutchActive = isClutchScoreboardActive
        let shouldPulse = clutchActive && !reduceMotionEnabled

        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !shouldPulse)) { context in
            let phaseStep = shouldPulse
                ? MenuBarScoreboardRenderer.clutchPhaseStep(at: context.date)
                : nil
            let image = resolvedMenuBarImage(
                clutchPulseStep: phaseStep,
                clutchStaticIndicator: clutchActive && reduceMotionEnabled
            )

            Image(nsImage: image)
                .renderingMode(image.isTemplate ? .template : .original)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabelText(clutchActive: clutchActive))
        }
    }

    private var reduceMotionEnabled: Bool {
        accessibilityReduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private var isClutchScoreboardActive: Bool {
        model.isAnyClutchLive && model.selectedTickerGame?.isLive == true
    }

    private func accessibilityLabelText(clutchActive: Bool) -> String {
        let base = model.tickerText ?? "NBA Scores"
        guard clutchActive else { return base }
        let clutch = L10n(model.appLanguage).t("Clutch time", "决胜时刻")
        return "\(base), \(clutch)"
    }

    private func resolvedMenuBarImage(
        clutchPulseStep: Int?,
        clutchStaticIndicator: Bool
    ) -> NSImage {
        if let game = model.selectedTickerGame {
            return MenuBarScoreboardRenderer.scoreboardImage(
                for: game,
                compact: model.compactTickerEnabled,
                fontTheme: model.fontTheme,
                clutchPulseStep: clutchPulseStep,
                clutchStaticIndicator: clutchStaticIndicator
            )
        }

        if model.liveGameCount > 0 {
            return MenuBarScoreboardRenderer.minimalBasketballWithLiveDot()
        }

        return LucideBasketballGlyph.minimalTemplateNSImage(size: 16, strokeWidth: 1.55)
    }
}

enum MenuBarScoreboardRenderer {
    private static let barHeight: CGFloat = 22
    private static let liveAccentColor = NSColor(srgbRed: 1.0, green: 0.353, blue: 0.212, alpha: 1.0)
    private static let clutchCycleSeconds: TimeInterval = 1.1
    private static let clutchPhaseSteps: Int = 12
    private static let liveBarRestWidth: CGFloat = 2.5
    private static let liveBarPulseWidth: CGFloat = 3.0
    @MainActor private static var cachedImages: [String: NSImage] = [:]
    @MainActor private static var cachedOrder: [String] = []

    static func clutchPhaseStep(at date: Date) -> Int {
        let elapsed = date.timeIntervalSinceReferenceDate
        let phase = elapsed.truncatingRemainder(dividingBy: clutchCycleSeconds) / clutchCycleSeconds
        let step = Int((phase * Double(clutchPhaseSteps)).rounded(.down))
        return min(max(step, 0), clutchPhaseSteps - 1)
    }

    /// Lub-dub envelope: two quick beats, then a rest, over a ~1.1s cycle.
    /// Values are tuned for 12 quantized steps so the double-beat stays distinct.
    private static let clutchHeartbeatTable: [CGFloat] = [
        1.00, 0.38, 0.12, 0.84, 0.26, 0.00,
        0.00, 0.00, 0.00, 0.00, 0.00, 0.00
    ]

    private static func clutchHeartbeatIntensity(phaseStep: Int) -> CGFloat {
        let wrapped = ((phaseStep % clutchPhaseSteps) + clutchPhaseSteps) % clutchPhaseSteps
        return clutchHeartbeatTable[wrapped]
    }

    @MainActor
    static func minimalBasketballWithLiveDot() -> NSImage {
        let cacheKey = "minimal-live"
        if let cached = cachedImages[cacheKey] {
            return cached
        }

        let iconSize: CGFloat = 16
        let canvasSize = NSSize(width: 19, height: 18)
        let dotColor = liveAccentColor

        let image = NSImage(size: canvasSize, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else {
                return false
            }

            let isDarkBar = isDarkDrawingAppearance()
            let strokeColor = (isDarkBar ? NSColor.white : NSColor.black).withAlphaComponent(0.92).cgColor

            let iconRect = CGRect(x: 0.5, y: 1.5, width: iconSize, height: iconSize)
            let scale = iconSize / LucideBasketballGlyph.viewBoxSize
            let fullPath = LucideBasketballGlyph.makeCGPath(in: iconRect)

            context.saveGState()
            context.addPath(fullPath)
            context.setStrokeColor(strokeColor)
            context.setLineWidth(1.55 * scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            context.restoreGState()

            let dotRect = NSRect(x: 13.5, y: 1.0, width: 5.0, height: 5.0)
            let dotPath = NSBezierPath(ovalIn: dotRect)
            dotColor.setFill()
            dotPath.fill()

            return true
        }
        image.isTemplate = false
        cacheImage(image, forKey: cacheKey)
        return image
    }

    @MainActor
    static func scoreboardImage(
        for game: Game,
        compact: Bool,
        fontTheme: AppFontTheme,
        clutchPulseStep: Int? = nil,
        clutchStaticIndicator: Bool = false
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

        let appearanceKey = isDarkDrawingAppearance() ? "dark" : "light"
        let clutchKey: String
        if game.isLive, clutchStaticIndicator {
            clutchKey = "clutch-static"
        } else if game.isLive, let clutchPulseStep {
            clutchKey = "clutch-\(clutchPulseStep)"
        } else {
            clutchKey = "clutch-off"
        }

        let cacheKey = [
            "\(game.gameStatus)",
            awayCode,
            "\(game.awayTeam.score)",
            homeCode,
            "\(game.homeTeam.score)",
            statusLines.joined(separator: "|"),
            compact ? "1" : "0",
            fontTheme.rawValue,
            appearanceKey,
            clutchKey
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
                fontTheme: fontTheme,
                clutchPulseStep: game.isLive ? clutchPulseStep : nil,
                clutchStaticIndicator: game.isLive && clutchStaticIndicator
            )
        }

        cacheImage(image, forKey: cacheKey)
        return image
    }

    // MARK: - Live & Final Two-Row Micro-Stack (Single Composite NSImage)

    private static func renderScoreImage(
        awayCode: String,
        awayScore: Int,
        homeCode: String,
        homeScore: Int,
        isLive: Bool,
        statusLines: [String],
        fontTheme: AppFontTheme,
        clutchPulseStep: Int?,
        clutchStaticIndicator: Bool
    ) -> NSImage {
        let awayLeads = awayScore > homeScore
        let homeLeads = homeScore > awayScore
        let isTied = awayScore == homeScore

        let awayTeamFont = teamFont(isLeading: awayLeads || isTied)
        let homeTeamFont = teamFont(isLeading: homeLeads || isTied)
        let awayScoreFont = scoreFont(isLeading: awayLeads || isTied, theme: fontTheme)
        let homeScoreFont = scoreFont(isLeading: homeLeads || isTied, theme: fontTheme)

        let awayTeamAlpha: CGFloat = (awayLeads || isTied) ? 0.90 : (isLive ? 0.56 : 0.45)
        let homeTeamAlpha: CGFloat = (homeLeads || isTied) ? 0.90 : (isLive ? 0.56 : 0.45)
        let awayScoreAlpha: CGFloat = (awayLeads || isTied) ? 1.0 : (isLive ? 0.62 : 0.48)
        let homeScoreAlpha: CGFloat = (homeLeads || isTied) ? 1.0 : (isLive ? 0.62 : 0.48)

        let awayScoreText = "\(awayScore)"
        let homeScoreText = "\(homeScore)"

        // Measure layout widths using neutral color
        let teamWidth = ceil(max(
            makeAttributed(awayCode, font: awayTeamFont, color: .black, kern: 0.35).size().width,
            makeAttributed(homeCode, font: homeTeamFont, color: .black, kern: 0.35).size().width
        ))
        let scoreWidth = ceil(max(
            makeAttributed(awayScoreText, font: awayScoreFont, color: .black).size().width,
            makeAttributed(homeScoreText, font: homeScoreFont, color: .black).size().width
        ))

        let statusFonts: [NSFont] = statusLines.enumerated().map { idx, _ in
            if statusLines.count == 2 {
                return idx == 0
                    ? NSFont.systemFont(ofSize: 8.0, weight: .semibold)
                    : NSFont.monospacedDigitSystemFont(ofSize: 8.0, weight: .medium)
            }
            return NSFont.systemFont(ofSize: 8.5, weight: .semibold)
        }
        let statusAlphas: [CGFloat] = statusLines.enumerated().map { idx, _ in
            if statusLines.count == 2 {
                return idx == 0 ? 0.86 : 0.58
            }
            return isLive ? 0.76 : 0.52
        }

        let hasStatus = !statusLines.isEmpty
        let statusWidth: CGFloat = hasStatus
            ? ceil(zip(statusLines, statusFonts).map { text, font in
                makeAttributed(text, font: font, color: .black).size().width
            }.max() ?? 0)
            : 0

        // Keep the text origin independent of the animated bar width so scores stay steady.
        let restBarWidth: CGFloat = isLive ? liveBarRestWidth : 2.0
        let leftBarInset: CGFloat = restBarWidth + 4.5
        let teamScoreGap: CGFloat = 5.0
        let dividerGap: CGFloat = 5.0
        let dividerWidth: CGFloat = 1.0

        let totalWidth = leftBarInset
            + teamWidth
            + teamScoreGap
            + scoreWidth
            + (hasStatus ? dividerGap + dividerWidth + dividerGap + statusWidth : 0)

        let accentColor = liveAccentColor
        let imageSize = NSSize(width: ceil(totalWidth), height: barHeight)

        let image = NSImage(size: imageSize, flipped: true) { _ in
            let baseInk: NSColor
            if isLive {
                baseInk = isDarkDrawingAppearance() ? .white : .black
            } else {
                baseInk = .black
            }

            if isLive {
                drawLiveAccentBar(
                    accentColor: accentColor,
                    clutchPulseStep: clutchPulseStep,
                    clutchStaticIndicator: clutchStaticIndicator
                )
            } else {
                let barRect = NSRect(x: 0, y: 4.0, width: restBarWidth, height: 14.0)
                let barPath = NSBezierPath(roundedRect: barRect, xRadius: restBarWidth / 2, yRadius: restBarWidth / 2)
                baseInk.withAlphaComponent(0.25).setFill()
                barPath.fill()
            }

            let awayTeamAttr = makeAttributed(
                awayCode,
                font: awayTeamFont,
                color: baseInk.withAlphaComponent(awayTeamAlpha),
                kern: 0.35
            )
            let homeTeamAttr = makeAttributed(
                homeCode,
                font: homeTeamFont,
                color: baseInk.withAlphaComponent(homeTeamAlpha),
                kern: 0.35
            )
            let awayScoreAttr = makeAttributed(
                awayScoreText,
                font: awayScoreFont,
                color: baseInk.withAlphaComponent(awayScoreAlpha)
            )
            let homeScoreAttr = makeAttributed(
                homeScoreText,
                font: homeScoreFont,
                color: baseInk.withAlphaComponent(homeScoreAlpha)
            )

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
                baseInk.withAlphaComponent(0.22).setFill()
                dividerRect.fill()

                let statusOriginX = dividerX + dividerWidth + dividerGap
                if statusLines.count == 2 {
                    let topAttr = makeAttributed(
                        statusLines[0],
                        font: statusFonts[0],
                        color: baseInk.withAlphaComponent(statusAlphas[0])
                    )
                    let botAttr = makeAttributed(
                        statusLines[1],
                        font: statusFonts[1],
                        color: baseInk.withAlphaComponent(statusAlphas[1])
                    )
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
                } else if let text = statusLines.first, let font = statusFonts.first, let alpha = statusAlphas.first {
                    let single = makeAttributed(text, font: font, color: baseInk.withAlphaComponent(alpha))
                    drawCenteredVertically(
                        single,
                        x: statusOriginX + (statusWidth - single.size().width) / 2,
                        centerY: barHeight / 2
                    )
                }
            }

            return true
        }
        image.isTemplate = !isLive
        return image
    }

    // MARK: - Scheduled Two-Row Matchup (Template NSImage)

    private static func renderScheduledImage(
        awayCode: String,
        homeCode: String,
        tipOffText: String?
    ) -> NSImage {
        let awayAttr = makeAttributed(
            awayCode,
            font: teamFont(isLeading: true),
            color: NSColor(white: 0, alpha: 0.86),
            kern: 0.35
        )
        let homeAttr = makeAttributed(
            homeCode,
            font: teamFont(isLeading: true),
            color: NSColor(white: 0, alpha: 0.86),
            kern: 0.35
        )

        let tipOffAttr: NSAttributedString? = tipOffText.map {
            makeAttributed(
                $0,
                font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium),
                color: NSColor(white: 0, alpha: 0.78)
            )
        }

        let leftBarInset: CGFloat = 6.5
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

    // MARK: - Appearance & Typography Helpers

    private static func drawLiveAccentBar(
        accentColor: NSColor,
        clutchPulseStep: Int?,
        clutchStaticIndicator: Bool
    ) {
        let barWidth: CGFloat
        let barAlpha: CGFloat
        let glowAlpha: CGFloat

        if clutchStaticIndicator {
            barWidth = liveBarPulseWidth
            barAlpha = 1.0
            glowAlpha = 0
        } else if let clutchPulseStep {
            let intensity = clutchHeartbeatIntensity(phaseStep: clutchPulseStep)
            barWidth = liveBarRestWidth + (liveBarPulseWidth - liveBarRestWidth) * intensity
            barAlpha = 0.55 + 0.45 * intensity
            glowAlpha = 0.35 * intensity
        } else {
            barWidth = liveBarRestWidth
            barAlpha = 1.0
            glowAlpha = 0
        }

        // Nudge the bar inward during clutch so the 2 pt glow is not clipped.
        let barX: CGFloat = (clutchPulseStep != nil || clutchStaticIndicator) ? 1.0 : 0
        let barRect = NSRect(x: barX, y: 3.5, width: barWidth, height: 15.0)
        let barPath = NSBezierPath(roundedRect: barRect, xRadius: barWidth / 2, yRadius: barWidth / 2)

        if glowAlpha > 0.01, let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.setShadow(
                offset: .zero,
                blur: 2.0,
                color: accentColor.withAlphaComponent(glowAlpha).cgColor
            )
            accentColor.withAlphaComponent(barAlpha).setFill()
            barPath.fill()
            context.restoreGState()
        } else {
            accentColor.withAlphaComponent(barAlpha).setFill()
            barPath.fill()
        }

        if clutchStaticIndicator {
            let dotSize: CGFloat = 3.0
            let dotRect = NSRect(
                x: barX + (barWidth - dotSize) / 2,
                y: 1.0,
                width: dotSize,
                height: dotSize
            )
            accentColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
        }
    }

    private static func isDarkDrawingAppearance() -> Bool {
        let match = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua
    }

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
        color: NSColor,
        kern: CGFloat = 0
    ) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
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
        let maxEntries = 64
        while cachedOrder.count > maxEntries {
            let evicted = cachedOrder.removeFirst()
            cachedImages.removeValue(forKey: evicted)
        }
    }
}
