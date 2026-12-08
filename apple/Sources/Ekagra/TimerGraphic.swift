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
            VStack(spacing: 3) {
                ClockText(seconds: seconds, size: clockSize * 0.68, accent: accent, prefix: prefix)
                    .frame(maxWidth: size * 0.62)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(t.muted)
                        .lineLimit(1)
                        .frame(maxWidth: size * 0.64)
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
            let lw: CGFloat = compact ? 3.5 : 9.5
            let pad: CGFloat = compact ? 4 : 10
            let r = max(8, min(size.width, size.height) / 2 - lw - pad)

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
            let tipR: CGFloat = compact ? 2.5 : 4.8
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

// MARK: - History Charts (Prism Bento capsule bars & pastel tomato heatmap)

/// 7-day breakdown chart for History -> Week.
struct WeekChart: View {
    var days: [DayStat]
    @Binding var hoveredIndex: Int?
    @Environment(\.theme) private var t

    init(days: [DayStat], hoveredIndex: Binding<Int?> = .constant(nil)) {
        self.days = days
        _hoveredIndex = hoveredIndex
    }

    var body: some View {
        let t = self.t
        let hovered = hoveredIndex
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !days.isEmpty else { return }
                let gw = size.width / CGFloat(days.count)
                let maxMinutes = max(120, days.map(\.minutes).max() ?? 0)
                for (i, d) in days.enumerated() {
                    let isToday = i == days.count - 1
                    let isHot = hovered == i
                    let bw = min(18, gw * 0.42)
                    let x = CGFloat(i) * gw + (gw - bw) / 2
                    let maxH = size.height - 8
                    let bh = max(d.minutes > 0 ? 8 : 4, maxH * CGFloat(d.minutes) / CGFloat(maxMinutes))
                    let track = CGRect(x: x, y: 4, width: bw, height: maxH)
                    ctx.fill(Path(roundedRect: track, cornerRadius: bw / 2), with: .color(t.track))

                    if d.minutes > 0 {
                        let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                        let topColor = (isToday || isHot) ? t.brkHi : t.focusHi
                        let botColor = t.focus
                        ctx.drawLayer { l in
                            if (isToday || isHot) && t.glow > 0 {
                                l.addFilter(.shadow(color: t.focus.opacity(0.45), radius: 6))
                            }
                            l.fill(
                                Path(roundedRect: r, cornerRadius: bw / 2),
                                with: .linearGradient(
                                    Gradient(colors: [topColor, botColor]),
                                    startPoint: CGPoint(x: x, y: r.minY),
                                    endPoint: CGPoint(x: x, y: r.maxY)
                                )
                            )
                        }
                    }
                }
            }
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

/// 24-hour activity chart for History -> Today.
struct TodayHourlyChart: View {
    var hours: [HourStat]
    var currentHour: Int
    @Binding var hoveredHour: Int?
    @Environment(\.theme) private var t

    var body: some View {
        let t = self.t
        let hovered = hoveredHour
        GeometryReader { geo in
            Canvas { ctx, size in
                guard hours.count == 24 else { return }
                let gw = size.width / 24
                let maxMins = max(30, hours.map(\.minutes).max() ?? 0)
                for h in hours {
                    let isNow = h.hour == currentHour
                    let isHot = hovered == h.hour
                    let active = isNow || isHot
                    let cx = (CGFloat(h.hour) + 0.5) * gw
                    let bw = max(4, min(9, gw * 0.52))
                    let x = cx - bw / 2
                    let maxH = size.height - 8
                    let bh = h.minutes > 0 ? max(6, maxH * CGFloat(h.minutes) / CGFloat(maxMins)) : (isNow ? 5 : 4)
                    let track = CGRect(x: x, y: 4, width: bw, height: maxH)
                    ctx.fill(Path(roundedRect: track, cornerRadius: bw / 2), with: .color(t.track))

                    if h.minutes > 0 || isNow {
                        let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                        let colors = h.minutes > 0
                            ? [active ? t.brkHi : t.focusHi, t.focus]
                            : [t.focusHi.opacity(0.45), t.focus.opacity(0.45)]
                        ctx.fill(
                            Path(roundedRect: r, cornerRadius: bw / 2),
                            with: .linearGradient(
                                Gradient(colors: colors),
                                startPoint: CGPoint(x: x, y: r.minY),
                                endPoint: CGPoint(x: x, y: r.maxY)
                            )
                        )
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    guard geo.size.width > 0 else { return }
                    let idx = min(23, max(0, Int(loc.x / (geo.size.width / 24))))
                    if hoveredHour != idx { hoveredHour = idx }
                case .ended:
                    if hoveredHour != nil { hoveredHour = nil }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Today's focus activity by hour")
    }
}

/// 30-day calendar heatmap for History -> Month.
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
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(headers[i])
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(t.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(0..<totalSlots, id: \.self) { slot in
                    if slot < blanks {
                        Color.clear.frame(height: 24)
                    } else {
                        let d = days[slot - blanks]
                        let isToday = slot == totalSlots - 1
                        let isHovered = hoveredDay?.day == d.day
                        let dayNum = cal.component(.day, from: d.day)
                        cell(for: d, dayNum: dayNum, maxMinutes: maxMins, isToday: isToday, isHovered: isHovered)
                            .onHover { inside in
                                if inside { hoveredDay = d } else if hoveredDay?.day == d.day { hoveredDay = nil }
                            }
                    }
                }
            }
            HStack(spacing: 4) {
                Spacer()
                Text("Less").font(.system(size: 10)).foregroundStyle(t.muted)
                ForEach([0.0, 0.25, 0.55, 0.8, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(cellFill(intensity: level))
                        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(t.highContrast ? t.fg : t.rim2.opacity(0.55), lineWidth: t.highContrast ? 1 : 0.6))
                        .frame(width: 10, height: 10)
                }
                Text("More").font(.system(size: 10)).foregroundStyle(t.muted)
            }
            .padding(.top, 2)
        }
    }

    private func intensity(for minutes: Int, maxMinutes: Int) -> Double {
        guard minutes > 0 else { return 0 }
        let ratio = Double(minutes) / Double(maxMinutes)
        if ratio < 0.25 { return 0.3 }
        if ratio < 0.55 { return 0.55 }
        if ratio < 0.80 { return 0.78 }
        return 1.0
    }

    private func cellFill(intensity: Double) -> Color {
        guard intensity > 0 else { return t.track.opacity(0.85) }
        return t.focus.opacity(0.18 + 0.60 * intensity)
    }

    private func cell(for d: DayStat, dayNum: Int, maxMinutes: Int, isToday: Bool, isHovered: Bool) -> some View {
        let level = intensity(for: d.minutes, maxMinutes: maxMinutes)
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return ZStack {
            shape.fill(cellFill(intensity: level))
                .overlay(
                    shape.strokeBorder(
                        isHovered || isToday
                            ? t.fg.opacity(isHovered ? 0.90 : 0.72)
                            : (level > 0 ? t.focus.opacity(0.28 + 0.25 * level) : t.rim2.opacity(0.4)),
                        lineWidth: isHovered || isToday ? 1.5 : 0.85
                    )
                )
                .shadow(color: t.glow > 0 && level > 0.5 ? t.focus.opacity(0.28 * level) : .clear, radius: 4)
            Text("\(dayNum)")
                .font(.system(size: 10, weight: isToday || level >= 0.75 ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(level > 0 ? t.fg : t.muted)
        }
        .frame(height: 24)
        .accessibilityLabel("\(Self.dayFormatter.string(from: d.day)): \(d.minutes) minutes, \(d.focusCount) focus")
    }
}

/// 6-month trend chart for History -> All.
struct SixMonthChart: View {
    var months: [MonthStat]
    @Binding var hoveredIndex: Int?
    @Environment(\.theme) private var t

    var body: some View {
        let t = self.t
        let hovered = hoveredIndex
        GeometryReader { geo in
            Canvas { ctx, size in
                guard !months.isEmpty else { return }
                let gw = size.width / CGFloat(months.count)
                let maxMins = max(300, months.map(\.minutes).max() ?? 0)
                for (i, m) in months.enumerated() {
                    let isCurrent = i == months.count - 1
                    let isHot = hovered == i
                    let active = isCurrent || isHot
                    let bw = min(22, gw * 0.42)
                    let x = CGFloat(i) * gw + (gw - bw) / 2
                    let maxH = size.height - 8
                    let bh = max(m.minutes > 0 ? 8 : 4, maxH * CGFloat(m.minutes) / CGFloat(maxMins))
                    let track = CGRect(x: x, y: 4, width: bw, height: maxH)
                    ctx.fill(Path(roundedRect: track, cornerRadius: bw / 2), with: .color(t.track))

                    if m.minutes > 0 {
                        let r = CGRect(x: x, y: size.height - 4 - bh, width: bw, height: bh)
                        ctx.fill(
                            Path(roundedRect: r, cornerRadius: bw / 2),
                            with: .linearGradient(
                                Gradient(colors: [active ? t.brkHi : t.focusHi, t.focus]),
                                startPoint: CGPoint(x: x, y: r.minY),
                                endPoint: CGPoint(x: x, y: r.maxY)
                            )
                        )
                    }
                }
            }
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
