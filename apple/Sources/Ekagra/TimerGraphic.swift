import EkagraCore
import SwiftUI

/// The clock centered inside the Spectral Dual-Ring Halo Circle.
struct TimerBlock: View {
    var fraction: Double
    var accent: Color
    var seconds: TimeInterval
    var clockSize: CGFloat
    var scale: CGFloat = 1
    var prefix: String?
    var subtitle: String?
    @Environment(\.theme) private var t

    var body: some View {
        let size = 192 * scale
        ZStack {
            HaloCircle(fraction: fraction, accent: accent, dark: t.dark, highContrast: t.highContrast)
                .equatable()
                .frame(width: size, height: size)
            VStack(spacing: 4) {
                ClockText(seconds: seconds, size: clockSize * 0.68, accent: accent, prefix: prefix)
                    .frame(maxWidth: size * 0.70)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(t.muted)
                        .lineLimit(1)
                        .frame(maxWidth: size * 0.66)
                }
            }
        }
    }
}

/// Spectral Dual-Ring Halo Circle — the single timer visualization across every Ekagra window.
struct HaloCircle: View, Equatable {
    var fraction: Double
    var accent: Color
    var compact = false
    var dark = false
    var highContrast = false
    @Environment(\.theme) private var t

    private var clampedFraction: Double { min(1, max(0, fraction.isFinite ? fraction : 0)) }
    private var quantizedStep: Int { Int((clampedFraction * 360).rounded()) }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.compact == rhs.compact
            && lhs.dark == rhs.dark
            && lhs.highContrast == rhs.highContrast
            && lhs.accent == rhs.accent
            && lhs.quantizedStep == rhs.quantizedStep
    }

    var body: some View {
        let f = clampedFraction
        let isBreak = accent == t.brk
        let c1 = accent
        let c2 = t.accentHi(isBreak)
        let c3 = t.accentMist(isBreak)

        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let dim = min(size.width, size.height)
            let lw: CGFloat = compact ? 3.5 : max(9.5, dim * 0.047)
            let pad: CGFloat = compact ? 4 : max(10, dim * 0.05)
            let r = max(8, dim / 2 - lw - pad)

            // Soft diffused inner aura bloom
            if !compact && t.glow > 0 {
                let auraPath = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                ctx.fill(
                    auraPath,
                    with: .radialGradient(
                        Gradient(colors: [
                            c2.opacity(t.dark ? 0.22 : 0.18),
                            c1.opacity(t.dark ? 0.08 : 0.06),
                            .clear,
                        ]),
                        center: center,
                        startRadius: 0,
                        endRadius: r
                    )
                )
            }

            // Outer translucent ring track
            let trackPath = Path { $0.addArc(center: center, radius: r, startAngle: .zero, endAngle: .degrees(360), clockwise: false) }
            ctx.stroke(trackPath, with: .color(t.track), style: StrokeStyle(lineWidth: lw))

            // Fine concentric inner hairline (Prism Bento dual-ring detail)
            if !compact && r > 22 {
                let innerR = r - 12
                let innerPath = Path { $0.addArc(center: center, radius: innerR, startAngle: .zero, endAngle: .degrees(360), clockwise: false) }
                ctx.stroke(
                    innerPath,
                    with: .color(t.dark ? Color.white.opacity(0.10) : Color.white.opacity(0.75)),
                    lineWidth: 1
                )
            }

            guard f > 0.001 else { return }

            let endAngle = Angle.degrees(-90 + 360 * f)
            let arc = Path { $0.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: endAngle, clockwise: false) }

            // Multi-stop spectral gradient arc + soft glow
            ctx.drawLayer { l in
                if t.glow > 0 {
                    l.addFilter(.shadow(color: c1.opacity(0.58), radius: compact ? 2.5 : 6))
                }
                l.stroke(
                    arc,
                    with: .linearGradient(
                        Gradient(colors: [c1, c2, c3]),
                        startPoint: CGPoint(x: center.x - r, y: center.y - r),
                        endPoint: CGPoint(x: center.x + r, y: center.y + r)
                    ),
                    style: StrokeStyle(lineWidth: lw, lineCap: .round)
                )
            }

            // Luminous pastel-mist tip orb
            let tipR: CGFloat = compact ? 2.5 : max(4.8, lw * 0.50)
            let tip = CGPoint(x: center.x + cos(endAngle.radians) * r, y: center.y + sin(endAngle.radians) * r)
            let tipRect = CGRect(x: tip.x - tipR, y: tip.y - tipR, width: tipR * 2, height: tipR * 2)
            ctx.drawLayer { l in
                if t.glow > 0 {
                    l.addFilter(.shadow(color: c1.opacity(0.72), radius: compact ? 2 : 5))
                }
                l.fill(Path(ellipseIn: tipRect), with: .color(c3))
            }
            ctx.stroke(Path(ellipseIn: tipRect), with: .color(c1), lineWidth: compact ? 0.9 : 1.2)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - History Charts (1A: Precision Nothing OS × Braun OLED Dot-Matrix)

/// Flat-luminous precision OLED LED renderer shared by every History instrument chart.
private enum DotMatrixOLED {
    /// Clean recessed matte socket for unlit matrix slots.
    static func drawSocket(ctx: GraphicsContext, center: CGPoint, radius: CGFloat, theme t: Theme, opacityScale: Double = 1) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let color = t.highContrast
            ? t.track.opacity(opacityScale)
            : (t.dark ? Color.white.opacity(0.075 * opacityScale) : Color(hex: 0x141A24, 0.085 * opacityScale))
        ctx.fill(Path(ellipseIn: rect), with: .color(color))
    }

    /// Flat precision OLED LED dot with soft radial phosphor bloom and optional outer Halo ring (zero glossy marble shine).
    static func drawLED(
        ctx: GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        fill: Color,
        ringColor: Color,
        isPeak: Bool = false,
        haloRing: Bool = false,
        opacity: Double = 1.0,
        theme t: Theme
    ) {
        let alpha = min(1, max(0.25, opacity))
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        // Soft phosphor glow halo in dark mode (matte-luminous hardware OLED look)
        if !t.highContrast && t.dark && t.glow > 0 {
            let bloomR = radius * (haloRing ? 2.15 : 1.90)
            let bloomRect = CGRect(x: center.x - bloomR, y: center.y - bloomR, width: bloomR * 2, height: bloomR * 2)
            ctx.fill(
                Path(ellipseIn: bloomRect),
                with: .radialGradient(
                    Gradient(colors: [
                        fill.opacity((isPeak || haloRing ? 0.28 : 0.16) * alpha),
                        fill.opacity(0.04 * alpha),
                        .clear,
                    ]),
                    center: center,
                    startRadius: radius * 0.35,
                    endRadius: bloomR
                )
            )
        }

        // Crisp flat circular LED body
        ctx.fill(Path(ellipseIn: rect), with: .color(fill.opacity(alpha)))

        // Delicate outer Halo ring on Today / current / hovered peak dot
        if haloRing {
            let ringR = radius + (radius >= 6 ? 2.6 : 2.1)
            let ringRect = CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)
            ctx.stroke(
                Path(ellipseIn: ringRect),
                with: .color(t.highContrast ? t.fg : ringColor.opacity((t.dark ? 0.68 : 0.76) * alpha)),
                lineWidth: radius >= 6 ? 1.15 : 0.95
            )
        }
    }

    /// Crisp frosted glass spotlight column behind the currently hovered column.
    static func drawHoverPillar(ctx: GraphicsContext, rect: CGRect, theme t: Theme) {
        let shape = Path(roundedRect: rect, cornerRadius: min(13, rect.width / 2))
        if t.highContrast {
            ctx.stroke(shape, with: .color(t.fg), lineWidth: 1.5)
            return
        }
        ctx.fill(
            shape,
            with: .color(t.dark ? Color.white.opacity(0.055) : Color.white.opacity(0.52))
        )
        ctx.stroke(
            shape,
            with: .color(t.dark ? Color.white.opacity(0.13) : Color.white.opacity(0.88)),
            lineWidth: 0.9
        )
    }

    /// Whisper-thin dashed horizontal rhythm guide with optional tiny right-aligned tag ("avg", "30m").
    static func drawGuideLine(ctx: GraphicsContext, y: CGFloat, width: CGFloat, label: String?, theme t: Theme) {
        var p = Path()
        p.move(to: CGPoint(x: 6, y: y))
        p.addLine(to: CGPoint(x: width - 6, y: y))
        let color = t.highContrast
            ? t.fg.opacity(0.45)
            : (t.dark ? Color.white.opacity(0.14) : Color(hex: 0x141A24, 0.13))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 4.5]))

        if let label {
            let txt = Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(t.muted.opacity(0.75))
            ctx.draw(ctx.resolve(txt), at: CGPoint(x: width - 6, y: y - 4), anchor: .bottomTrailing)
        }
    }

    /// Vertical luminance ramp matching 1A OLED mockup (coral -> peach -> mist, or emerald -> mint -> mist).
    static func ledColor(row: Int, lit: Int, emerald: Bool, theme t: Theme) -> (fill: Color, ring: Color) {
        let frac = lit <= 1 ? 1.0 : Double(row) / Double(lit - 1)
        if emerald {
            let fill: Color = frac > 0.82
                ? (t.dark ? t.brkMist : Color(hex: 0x2FA56F))
                : (frac > 0.45 ? (t.dark ? Color(hex: 0x7AD7AC) : Color(hex: 0x3FB17E)) : t.brk)
            let ring = t.dark ? t.brkMist : Color(hex: 0x258B5D)
            return (fill, ring)
        } else {
            let fill: Color = frac > 0.82
                ? (t.dark ? t.focusMist : Color(hex: 0xDE5D49))
                : (frac > 0.45 ? (t.dark ? t.focusHi : Color(hex: 0xE56B58)) : t.focus)
            let ring = t.dark ? t.focusMist : Color(hex: 0xD45642)
            return (fill, ring)
        }
    }
}

/// Keep the guide and unaffected columns stable as the pointer moves across a chart.
private enum ChartPeriod {
    case hourly, weekly, monthly

    var rows: Int { self == .hourly ? TodayHourlyChart.rowCount : WeekChart.rowCount }
    var bottom: CGFloat { self == .hourly ? 14 : 9 }

    func rowSpacing(_ height: CGFloat) -> CGFloat {
        max(20, height - bottom - (self == .hourly ? 10 : 11)) / CGFloat(rows - 1)
    }

    func radius(width: CGFloat, spacing: CGFloat) -> CGFloat {
        switch self {
        case .hourly: return min(4.2, max(2.8, min(width * 0.30, spacing * 0.33)))
        case .weekly: return min(4.6, max(3.5, min(width * 0.125, spacing * 0.34)))
        case .monthly: return min(4.7, max(3.6, min(width * 0.125, spacing * 0.34)))
        }
    }
}

private struct ChartGuide: View, Equatable {
    let period: ChartPeriod
    let level: Double
    let theme: Theme

    var body: some View {
        Canvas { ctx, size in
            let y = size.height - period.bottom - CGFloat(level) * period.rowSpacing(size.height)
            DotMatrixOLED.drawGuideLine(ctx: ctx, y: y, width: size.width,
                                       label: period == .hourly ? "30m" : "avg", theme: theme)
        }
    }
}

private struct DotColumn: View, Equatable {
    let period: ChartPeriod
    let lit: Int
    let current: Bool
    let peak: Bool
    let hot: Bool
    let dim: Bool
    let theme: Theme

    var body: some View {
        Canvas { ctx, size in
            let hourly = period == .hourly
            let cx = size.width / 2
            let spacing = period.rowSpacing(size.height)
            let radius = period.radius(width: size.width, spacing: spacing)
            if hot {
                let width = hourly ? max(14, min(20, size.width * 0.92))
                    : min(size.width - 6, max(period == .weekly ? 24 : 26, radius * 5.8))
                let rect = CGRect(x: cx - width / 2, y: 2, width: width, height: size.height - (hourly ? 6 : 4))
                DotMatrixOLED.drawHoverPillar(ctx: ctx, rect: rect, theme: theme)
            }
            for row in 0..<period.rows {
                let center = CGPoint(x: cx, y: size.height - period.bottom - CGFloat(row) * spacing)
                if row < lit {
                    let colors = DotMatrixOLED.ledColor(row: row, lit: lit, emerald: current, theme: theme)
                    let top = row == lit - 1
                    DotMatrixOLED.drawLED(ctx: ctx, center: center,
                                          radius: hot ? radius * (hourly ? 1.09 : 1.07) : radius,
                                          fill: colors.fill, ringColor: colors.ring, isPeak: top,
                                          haloRing: top && (hot || current || peak),
                                          opacity: dim ? (hourly ? 0.58 : 0.62) : 1, theme: theme)
                } else {
                    DotMatrixOLED.drawSocket(ctx: ctx, center: center, radius: radius * (hourly ? 0.55 : 0.58),
                                             theme: theme, opacityScale: dim ? (hourly ? 0.50 : 0.55) : 1)
                }
            }
            if hourly && current {
                let rect = CGRect(x: cx - 2.1, y: size.height - 6.6, width: 4.2, height: 4.2)
                ctx.fill(Path(ellipseIn: rect), with: .color(theme.dark ? theme.brkHi : Color(hex: 0x1F8456)))
            }
        }
    }
}

private struct DotColumns: View {
    let period: ChartPeriod
    let minutes: [Int]
    let step: Int
    let current: Int?
    var peak: Int? = nil
    let hovered: Int?
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            if period == .hourly {
                ChartGuide(period: period, level: 2.5, theme: theme).equatable()
            } else if let level = averageLevel {
                ChartGuide(period: period, level: level, theme: theme).equatable()
            }
            HStack(spacing: 0) {
                ForEach(minutes.indices, id: \.self) { i in
                    DotColumn(period: period,
                              lit: HistoryMath.dotCount(minutes: minutes[i], stepMinutes: step, maxRows: period.rows),
                              current: current == i, peak: peak == i, hot: hovered == i,
                              dim: hovered != nil && hovered != i, theme: theme)
                        .equatable()
                }
            }
        }
        .contentShape(Rectangle())
    }

    private var averageLevel: Double? {
        let active = minutes.filter { $0 > 0 }
        guard !active.isEmpty else { return nil }
        let average = active.reduce(0, +) / active.count
        return min(Double(period.rows) - 0.6, max(0.3, Double(average) / Double(step) - 0.5))
    }
}

/// 7-day Precision OLED Dot-Matrix instrument for History -> Week.
struct WeekChart: View {
    var days: [DayStat]
    @Binding var hoveredIndex: Int?

    static let rowCount = 10
    static let stepCandidates = [15, 20, 30, 45, 60, 90, 120]

    init(days: [DayStat], hoveredIndex: Binding<Int?> = .constant(nil)) {
        self.days = days
        _hoveredIndex = hoveredIndex
    }

    static func stepMinutes(for days: [DayStat]) -> Int {
        HistoryMath.dotStepMinutes(
            maxMinutes: max(120, days.map(\.minutes).max() ?? 0),
            rows: rowCount,
            candidates: stepCandidates
        )
    }

    var body: some View {
        GeometryReader { geo in
            DotColumns(period: .weekly, minutes: days.map(\.minutes), step: Self.stepMinutes(for: days),
                       current: days.indices.last, hovered: hoveredIndex)
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard !days.isEmpty, geo.size.width > 0 else { return }
                    let idx = min(days.count - 1, max(0, Int(loc.x / (geo.size.width / CGFloat(days.count)))))
                    if hoveredIndex != idx { hoveredIndex = idx }
                case .ended:
                    if hoveredIndex != nil { hoveredIndex = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(days.map { "\($0.day.formatted(.dateTime.weekday(.wide))): \($0.minutes) minutes" }.joined(separator: ", "))
    }
}

/// Precision OLED Hourly Dot-Pulse instrument for History -> Today (1 dot = 10 min, 6 dots = 60 min).
/// Displays 6 AM – 11 PM (18 crisp columns) by default, expanding automatically to 24h if early-morning focus exists.
struct TodayHourlyChart: View {
    var hours: [HourStat]
    var currentHour: Int
    @Binding var hoveredHour: Int?

    static let rowCount = 6
    static let stepMinutes = 10

    static func visibleRange(for hours: [HourStat], currentHour: Int) -> Range<Int> {
        let hasEarly = hours.prefix(6).contains { $0.minutes > 0 } || currentHour < 6
        return hasEarly ? 0..<24 : 6..<24
    }

    var body: some View {
        let range = Self.visibleRange(for: hours, currentHour: currentHour)
        let visible = hours.count == 24 ? Array(hours[range]) : hours
        let peak = HistoryMath.peakHour(hours: hours)?.hour
        GeometryReader { geo in
            DotColumns(period: .hourly, minutes: visible.map(\.minutes), step: Self.stepMinutes,
                       current: visible.firstIndex { $0.hour == currentHour },
                       peak: visible.firstIndex { $0.hour == peak },
                       hovered: visible.firstIndex { $0.hour == hoveredHour })
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard !visible.isEmpty, geo.size.width > 0 else { return }
                    let pos = min(visible.count - 1, max(0, Int(loc.x / (geo.size.width / CGFloat(visible.count)))))
                    let hr = visible[pos].hour
                    if hoveredHour != hr { hoveredHour = hr }
                case .ended:
                    if hoveredHour != nil { hoveredHour = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Today's focus activity by hour")
    }
}


private struct StreakThread: View, Equatable {
    let days: [DayStat]
    let streakSet: Set<Date>
    let blanks: Int
    let rowCount: Int
    let t: Theme

    var body: some View {
        Canvas { ctx, size in
            guard !days.isEmpty else { return }
            let colW = size.width / 7
            let rowH = (size.height - 4) / CGFloat(rowCount)
            func centerForSlot(_ slot: Int) -> CGPoint {
                CGPoint(x: (CGFloat(slot % 7) + 0.5) * colW, y: 2 + (CGFloat(slot / 7) + 0.5) * rowH)
            }
            // Subtle luminous emerald streak thread connecting consecutive streak days on the same row
            for i in 0..<(days.count - 1) {
                let d0 = days[i].day
                let d1 = days[i + 1].day
                guard streakSet.contains(d0), streakSet.contains(d1) else { continue }
                let s0 = blanks + i
                let s1 = blanks + i + 1
                guard s0 / 7 == s1 / 7 else { continue }
                let p0 = centerForSlot(s0)
                let p1 = centerForSlot(s1)
                var line = Path()
                line.move(to: p0)
                line.addLine(to: p1)
                if !t.highContrast && t.dark && t.glow > 0 {
                    ctx.stroke(line, with: .color(t.brk.opacity(0.18)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                }
                ctx.stroke(
                    line,
                    with: .color(t.brk.opacity(t.dark ? 0.62 : 0.55)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )
            }
        }
    }
}

private struct MonthDot: View, Equatable {
    let d: DayStat
    let maxMins: Int
    let isToday: Bool
    let isHovered: Bool
    let inStreak: Bool
    let t: Theme

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxR = min(10.2, min(size.width, size.height) * 0.34)
            let minLitR: CGFloat = 4
            let emptyR: CGFloat = 2.5
            if isHovered && !t.highContrast {
                let padR = maxR + 3.8
                let padRect = CGRect(x: center.x - padR, y: center.y - padR, width: padR * 2, height: padR * 2)
                ctx.fill(Path(ellipseIn: padRect), with: .color(t.dark ? Color.white.opacity(0.055) : Color.white.opacity(0.52)))
                ctx.stroke(Path(ellipseIn: padRect), with: .color(t.dark ? Color.white.opacity(0.13) : Color.white.opacity(0.88)), lineWidth: 0.8)
            }

            if d.minutes > 0 {
                let f = min(1.0, max(0.0, Double(d.minutes) / Double(maxMins)))
                let r = (minLitR + CGFloat(f) * (maxR - minLitR)) * (isHovered ? 1.07 : 1.0)
                let emerald = inStreak || isToday
                let fill: Color = emerald
                    ? (f > 0.65 ? (t.dark ? t.brkHi : Color(hex: 0x2FA56F)) : t.brk)
                    : (f > 0.70 ? (t.dark ? t.focusHi : Color(hex: 0xDE5D49)) : t.focus)
                let ring = emerald
                    ? (t.dark ? t.brkMist : Color(hex: 0x258B5D))
                    : (t.dark ? t.focusMist : Color(hex: 0xD45642))
                DotMatrixOLED.drawLED(
                    ctx: ctx,
                    center: center,
                    radius: r,
                    fill: fill,
                    ringColor: ring,
                    isPeak: f > 0.65,
                    haloRing: isToday || isHovered,
                    opacity: 0.64 + 0.36 * f,
                    theme: t
                )
            } else {
                DotMatrixOLED.drawSocket(ctx: ctx, center: center, radius: isHovered ? emptyR * 1.2 : emptyR, theme: t)
                if isToday || isHovered {
                    let ringR = emptyR + 3.0
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                        with: .color(isToday ? (t.dark ? t.brkHi : Color(hex: 0x1F8456)) : t.fg.opacity(0.6)),
                        lineWidth: 1.0
                    )
                }
            }
        }
    }
}

/// 30-day Precision OLED Dot Constellation for History -> Month (dot size = depth, emerald thread = active streak).
struct MonthHeatmap: View {
    var days: [DayStat]
    @Binding var hoveredDay: DayStat?
    @Environment(\.theme) private var t

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f
    }()

    var body: some View {
        let headers = ["M", "T", "W", "T", "F", "S", "S"]
        let cal = Calendar.current
        let maxMins = max(60, days.map(\.minutes).max() ?? 0)
        let blanks: Int = {
            guard let first = days.first?.day else { return 0 }
            return (cal.component(.weekday, from: first) + 5) % 7
        }()
        let totalSlots = blanks + days.count
        let rowCount = max(1, (totalSlots + 6) / 7)
        let streakSet = HistoryMath.currentStreakDays(days: days, calendar: cal)
        let streakCount = streakSet.count
        let rowHeight: CGFloat = 30
        let canvasHeight = CGFloat(rowCount) * rowHeight + 4

        VStack(spacing: 5) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(headers[i])
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(t.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            GeometryReader { geo in
                let width = geo.size.width / 7
                ZStack(alignment: .topLeading) {
                    StreakThread(days: days, streakSet: streakSet, blanks: blanks, rowCount: rowCount, t: t)
                        .equatable()
                    ForEach(days.indices, id: \.self) { i in
                        let day = days[i]
                        let slot = blanks + i
                        MonthDot(d: day, maxMins: maxMins, isToday: i == days.count - 1,
                                 isHovered: hoveredDay?.day == day.day, inStreak: streakSet.contains(day.day), t: t)
                            .equatable()
                            .frame(width: width, height: rowHeight)
                            .position(x: (CGFloat(slot % 7) + 0.5) * width, y: 2 + (CGFloat(slot / 7) + 0.5) * rowHeight)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        guard geo.size.width > 0, geo.size.height > 4 else { return }
                        let col = min(6, max(0, Int(loc.x / (geo.size.width / 7.0))))
                        let row = min(rowCount - 1, max(0, Int((loc.y - 2) / ((geo.size.height - 4) / CGFloat(rowCount)))))
                        let slot = row * 7 + col
                        let dayIdx = slot - blanks
                        if dayIdx >= 0, dayIdx < days.count {
                            let target = days[dayIdx]
                            if hoveredDay?.day != target.day { hoveredDay = target }
                        } else if hoveredDay != nil {
                            hoveredDay = nil
                        }
                    case .ended:
                        if hoveredDay != nil { hoveredDay = nil }
                    }
                }
            }
            .frame(height: canvasHeight)

            // Clean flat-dot constellation legend
            HStack(spacing: 6) {
                if streakCount > 0 {
                    HStack(spacing: 5) {
                        Circle().fill(t.dark ? t.brkHi : Color(hex: 0x1F8456)).frame(width: 6, height: 6)
                        Text("\(streakCount)-day streak").font(.system(size: 10)).foregroundStyle(t.muted)
                    }
                }
                Spacer()
                Text("Less").font(.system(size: 10)).foregroundStyle(t.muted)
                HStack(spacing: 5) {
                    Circle().fill(t.dark ? Color.white.opacity(0.08) : Color(hex: 0x141A24, 0.10)).frame(width: 4.5, height: 4.5)
                    Circle().fill(t.focus.opacity(0.68)).frame(width: 6.5, height: 6.5)
                    Circle().fill(t.focus.opacity(0.86)).frame(width: 8.5, height: 8.5)
                    Circle().fill(t.dark ? t.focusHi : Color(hex: 0xDE5D49)).frame(width: 10.5, height: 10.5)
                }
                Text("More").font(.system(size: 10)).foregroundStyle(t.muted)
            }
            .padding(.top, 2)
        }
        .accessibilityElement()
        .accessibilityLabel(days.map { "\(Self.dayFormatter.string(from: $0.day)): \($0.minutes) minutes" }.joined(separator: ", "))
    }
}

/// 6-month Precision OLED Dot-Matrix instrument for History -> All.
struct SixMonthChart: View {
    var months: [MonthStat]
    @Binding var hoveredIndex: Int?

    static let rowCount = 10
    static let stepCandidates = [60, 120, 180, 240, 300, 360, 480, 600, 720, 900, 1200]

    static func stepMinutes(for months: [MonthStat]) -> Int {
        HistoryMath.dotStepMinutes(
            maxMinutes: max(300, months.map(\.minutes).max() ?? 0),
            rows: rowCount,
            candidates: stepCandidates
        )
    }

    var body: some View {
        GeometryReader { geo in
            DotColumns(period: .monthly, minutes: months.map(\.minutes), step: Self.stepMinutes(for: months),
                       current: months.indices.last, hovered: hoveredIndex)
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard !months.isEmpty, geo.size.width > 0 else { return }
                    let idx = min(months.count - 1, max(0, Int(loc.x / (geo.size.width / CGFloat(months.count)))))
                    if hoveredIndex != idx { hoveredIndex = idx }
                case .ended:
                    if hoveredIndex != nil { hoveredIndex = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(months.map { "\($0.month.formatted(.dateTime.month(.wide))): \($0.minutes) minutes" }.joined(separator: ", "))
    }
}
