import SwiftUI

/// The story's first three chapters, one continuous move: January 1 as a single square, out to the
/// calendar and down it to your biggest month, out again to the whole year and its total, then your
/// longest streak lit up, lifted out of the year and stood on end as an uptime chart.
struct YearCalendarScene: View {
    let review: YearInReview
    let stage: YearStage
    let timeline: YearStoryTimeline
    let time: Double

    /// Seconds into each chapter.
    private var days: Double { timeline.local(.days, at: time) }
    private var total: Double { timeline.local(.total, at: time) }
    private var streak: Double { timeline.local(.streak, at: time) }

    /// When the streak leaves the calendar, seconds into its chapter.
    private static let lift = 1.5

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in draw(&context) }
                .frame(width: stage.size.width, height: stage.size.height)
            words.offset(x: stage.origin.x, y: stage.origin.y)
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
        .background(Color.ink)
    }

    // MARK: Words

    @ViewBuilder private var words: some View {
        ZStack(alignment: .topLeading) {
            if total < Self.lift + 20, streak < Self.lift + 0.3 {
                YearBrand(stage: stage, trailing: String(review.year))
                    .at(24, 24, stage)
                    .leaves(streak, at: Self.lift - 0.02)
            }
            if days < 2.5 {
                YearHeadline(stage: stage, lines: opening, size: 56)
                    .at(24, 82, stage)
                    .leaves(days, at: 2.15)
                firstDay
                    .opacity(1 - Ease.part(days, 2.05, 2.25))
            }
            if days > 2.5, total < 0.3 {
                rollingMonth.leaves(total, at: 0)
                biggestMonth.leaves(total, at: 0)
            }
            if total > 0, streak < Self.lift + 0.3 {
                yearTotal.leaves(streak, at: Self.lift - 0.02)
            }
            if let run = review.streak, streak > 0 {
                if streak < Self.lift + 0.3 {
                    streakLabel(run).leaves(streak, at: Self.lift - 0.02)
                }
                if streak > Self.lift { uptime(run) }
            }
        }
    }

    private var opening: [YearHeadline.Line] {
        review.days.first ?? 0 > 0
            ? [.init(text: "It started with"), .init(text: "one ", tail: "square.")]
            : [.init(text: "It started with"), .init(text: "a ", tail: "day off.")]
    }

    private var firstDay: some View {
        let level = review.levels.first ?? 0
        let ink = level >= 3 ? Color.ink : .white
        let count = review.days.first ?? 0
        let p = days < 1 ? Ease.mix(0.8, 1, Ease.spring(Ease.part(days, 0, 0.8))) : 1
        return ZStack(alignment: .topLeading) {
            Text(review.firstDayText)
                .font(stage.label(13))
                .textCase(.uppercase)
                .foregroundStyle(level >= 3 ? Color.onLime : .soft)
                .at(46, 289, stage)
            Text(count.formatted())
                .font(stage.display(104))
                .tracking(-3.2 * stage.unit)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: 226 * stage.unit, height: 110 * stage.unit, alignment: .bottomLeading)
                .foregroundStyle(ink)
                .at(42, 386, stage)
            Text(count == 1 ? "contribution" : "contributions")
                .font(stage.text(20, .semibold))
                .tracking(-0.5 * stage.unit)
                .foregroundStyle(ink)
                .at(46, 497, stage)
        }
        .scaleEffect(p, anchor: UnitPoint(x: 0.4, y: 0.6))
        .arrives(days, at: 0, over: 0.12, blur: 0)
    }

    /// The month under the header while the calendar scrolls, ending on your biggest.
    @ViewBuilder private var rollingMonth: some View {
        Text(CalendarYear.monthName(Self.month(atRow: row, in: review)))
            .font(stage.display(60))
            .tracking(-2 * stage.unit)
            .foregroundStyle(Color.lime)
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.identity)
            .at(22, 73, stage)
            .opacity(Ease.part(days, 2.75, 2.9))
    }

    private var biggestMonth: some View {
        ZStack(alignment: .topLeading) {
            YearHeadline(stage: stage, lines: [.init(text: review.monthVerdict.joined(separator: " "))], size: 60,
                         time: days, start: 5)
                .at(24, 140, stage)
            if let month = review.bestMonth {
                let count = Int(Double(month.total) * Ease.out(Ease.part(days, 5.05, 5.7)))
                Text("\(count.formatted()) contributions in one month.")
                    .font(stage.text(18))
                    .monospacedDigit()
                    .foregroundStyle(Color.soft)
                    .fixedSize()
                    .at(24, 210, stage)
                    .opacity(Ease.part(days, 5.05, 5.2))
                if let text = review.topDayText {
                    HStack(spacing: 9 * stage.unit) {
                        RoundedRectangle(cornerRadius: 4 * stage.unit)
                            .strokeBorder(.white, lineWidth: 2.5 * stage.unit)
                            .frame(width: 15 * stage.unit, height: 15 * stage.unit)
                        Text(text).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(stage.text(17))
                    .foregroundStyle(.white)
                    .frame(width: 336 * stage.unit, alignment: .leading)
                    .at(24, monthBottom + 18, stage)
                    .arrives(days, at: 5.75)
                }
            }
        }
    }

    private var yearTotal: some View {
        let start = Double(review.bestMonth?.total ?? 0)
        let count = Int(Ease.mix(start, Double(review.total), Ease.inOut(Ease.part(total, 0.2, 1.8))).rounded())
        return ZStack(alignment: .topLeading) {
            Text(count.formatted())
                .font(stage.display(90))
                .tracking(-3.2 * stage.unit)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .foregroundStyle(Color.lime)
                .frame(width: 338 * stage.unit, height: 92 * stage.unit, alignment: .leading)
                .at(21, 92, stage)
            Text("contributions in \(String(review.year))")
                .font(stage.text(20, .semibold))
                .tracking(-0.4 * stage.unit)
                .foregroundStyle(.white)
                .fixedSize()
                .at(24, 188, stage)
            ForEach(0..<12, id: \.self) { month in
                let origin = YearGrid.origin(ofMonth: month)
                Text(CalendarYear.monthName(month).prefix(3))
                    .font(stage.label(10.5))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.muted)
                    .at(origin.x, origin.y - 17, stage)
                    .opacity(Ease.part(total, 1.1 + Double(month) * 0.03, 1.26 + Double(month) * 0.03))
            }
        }
        .arrives(total, at: 0.12, over: 0.2)
    }

    private func streakLabel(_ run: YearInReview.Streak) -> some View {
        let count = max(1, Int((Double(run.length) * Ease.part(streak, 0.1, 1)).rounded()))
        let beat = Ease.part(streak, 1, 1.12) * (1 - Ease.part(streak, 1.12, 1.42))
        return HStack(spacing: 8 * stage.unit) {
            YearFlame().fill(Color.lime, style: FillStyle(eoFill: true))
                .frame(width: 32 * stage.unit, height: 32 * stage.unit)
                .scaleEffect(1 + 0.3 * beat)
            Text("\(count)-day streak")
                .font(stage.display(34))
                .tracking(-1 * stage.unit)
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .fixedSize()
        .at(23, 528, stage)
        .opacity(Ease.out(Ease.part(streak, 0, 0.35)))
    }

    private func uptime(_ run: YearInReview.Streak) -> some View {
        let at = Self.lift
        return ZStack(alignment: .topLeading) {
            YearMeta(stage: stage, leading: "Uptime", trailing: String(review.year))
                .at(24, 24, stage)
                .opacity(Ease.part(streak, at + 0.3, at + 0.5))
            Text("\(Text("\(run.length)").font(stage.display(112)).foregroundStyle(Color.lime))\(Text(" days").font(stage.display(68)).foregroundStyle(.white))")
                .tracking(-3.2 * stage.unit)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: 338 * stage.unit, height: 118 * stage.unit, alignment: .leading)
                .at(20, 68, stage)
                .arrives(streak, at: at + 0.32)
            YearHeadline(stage: stage, lines: [.init(text: "in a row.")], size: 50, time: streak, start: at + 0.5)
                .at(24, 190, stage)
            Text("Your longest streak. No outages.")
                .font(stage.text(20, .medium))
                .foregroundStyle(Color.soft)
                .fixedSize()
                .at(24, 250, stage)
                .opacity(Ease.part(streak, at + 0.75, at + 0.95))
            HStack {
                Text(review.calendar.shortDate(run.first))
                Spacer()
                Text(review.calendar.shortDate(run.last))
            }
            .font(stage.label(13))
            .textCase(.uppercase)
            .foregroundStyle(Color.muted)
            .frame(width: 336 * stage.unit)
            .at(24, 544, stage)
            .opacity(Ease.part(streak, at + 0.9, at + 1.1))
        }
    }

    // MARK: Squares

    /// Empty squares before January 1 in the calendar's first week.
    private var lead: Int { review.calendar.firstWeekday }

    /// The calendar's row the scroll stops at: your biggest month's first week.
    static func targetRow(in review: YearInReview) -> Double {
        guard let month = review.bestMonth?.month else { return 0 }
        return Double((review.calendar.monthStarts[month] + review.calendar.firstWeekday) / 7)
    }

    /// The month to name with `row` at the top, no later than your biggest. It's the month of the
    /// row's last square: a month can begin on any day of its first week, even the last.
    static func month(atRow row: Double, in review: YearInReview) -> Int {
        let last = Int((row * 7).rounded()) + 6 - review.calendar.firstWeekday
        let month = review.calendar.month(of: min(max(last, 0), review.calendar.dayCount - 1))
        return min(month, review.bestMonth?.month ?? 0)
    }

    private var targetRow: Double { Self.targetRow(in: review) }

    private var row: Double { targetRow * Ease.inOut(Ease.part(days, 3.2, 5)) }

    private static let near = (pitch: 280.0, cell: 262.0)
    private static let far = (pitch: 48.9, cell: 42.6)
    private static let calendarTop = 284.0

    /// Just under your biggest month's last week, in the design.
    private var monthBottom: CGFloat {
        guard let month = review.bestMonth?.month else { return 544 }
        let last = review.calendar.days(inMonth: month).upperBound - 1
        let rows = Double((last + lead) / 7) - targetRow + 1
        return Self.calendarTop + rows * Self.far.pitch
    }

    private func draw(_ context: inout GraphicsContext) {
        context.enter(stage)
        let bounds = stage.bounds
        let (near, far) = (Self.near, Self.far)
        let zoom = Ease.inOut(Ease.part(days, 2, 3.3))
        let pitch = exp(Ease.mix(log(near.pitch), log(far.pitch), zoom))
        let cell = pitch * Ease.mix(near.cell / near.pitch, far.cell / far.pitch, zoom)
        let closeness = (pitch - far.pitch) / (near.pitch - far.pitch)
        let x0 = Ease.mix(24 + Double(lead) * far.pitch, 24, closeness)
        let y0 = Ease.mix(Self.calendarTop, 268, closeness)
        let row = row
        let month = review.bestMonth.map { review.calendar.days(inMonth: $0.month) }
        let best = review.bestMonth?.month ?? 0
        let focus = Ease.part(days, 4.75, 5.15)
        let dimmed = Ease.inOut(Ease.part(streak, 0, 0.3))
        let gone = 1 - Ease.part(streak, Self.lift - 0.05, Self.lift + 0.2)
        let run = review.streak
        let squares = Color.contributionSquares

        for day in review.days.indices {
            let inRun = run.map { ($0.first...$0.last).contains(day) } ?? false
            if !inRun, gone <= 0 { continue }
            let index = day + lead
            let column = Double(index % 7)
            var x = x0 + (column - Double(lead)) * pitch
            var y = y0 + (Double(index / 7) - row) * pitch
            var size = cell
            var alpha = month.map { $0.contains(day) } ?? true ? 1 : Ease.mix(1, 0.24, focus)
            if total > 0 {
                let target = YearGrid.position(of: day, in: review.calendar)
                let delay = 0.1 + Double(abs(review.calendar.month(of: day) - best)) * 0.045 + column * 0.012
                let p = Ease.inOut(Ease.part(total, delay, delay + 0.95))
                let from = min(max(y, Double(bounds.minY) - 60), Double(bounds.maxY) + 60)
                x = Ease.mix(x, target.x, p)
                y = Ease.mix(from, target.y, p) - sin(p * .pi) * 18
                size = Ease.mix(cell, YearGrid.cell, p)
                alpha = Ease.mix(alpha, 1, p)
            }
            if !inRun { alpha *= Ease.mix(1, 0.22, dimmed) * gone }
            if day == 0, days < 1 {
                let p = Ease.mix(0.8, 1, Ease.spring(Ease.part(days, 0, 0.8)))
                x += (1 - p) * size / 2
                y += (1 - p) * size / 2
                size *= p
            } else if days < 1.2, index < 14 {
                alpha *= Ease.out(Ease.part(days, 0.35 + 0.08 * column, 0.8 + 0.08 * column))
            }
            guard y < bounds.maxY + 2, y + size > bounds.minY - 2, x < bounds.maxX + 2 else { continue }
            let color = squares[review.levels[day]]
            guard inRun, let run, streak > 0 else {
                context.square(x, y, size, color, opacity: alpha)
                continue
            }
            // The streak lights up day by day, lifts out of the year and becomes the chart.
            let j = Double(day - run.first)
            let spread = j / Double(run.length)
            let lit = Ease.part(streak, 0.1 + spread * 0.82, 0.22 + spread * 0.82)
            let p = Ease.inOut(Ease.part(streak, Self.lift + spread * 0.33, Self.lift + 0.62 + spread * 0.33))
            let barPitch = 336 / Double(run.length)
            let barWidth = min(barPitch * 0.72, 14)
            let width = Ease.mix(size, barWidth, p)
            let base = 528.0
            let barX = Ease.mix(x, 24 + j * barPitch, p)
            let bottom = Ease.mix(y + size, base, p) - sin(p * .pi) * 34
            let grown = Ease.out(Ease.part(streak, Self.lift + 0.64 + spread * 0.33, Self.lift + 1.1 + spread * 0.33))
            let height = p < 1 ? Ease.mix(size, barWidth, p) : Ease.mix(barWidth, 160, grown)
            context.square(barX, bottom - height, width, color, opacity: 1 - lit)
            context.opacity = lit
            context.fill(Path(roundedRect: CGRect(x: barX, y: bottom - height, width: width, height: height),
                              cornerRadius: min(width * 0.45, Ease.mix(1.2, 2.8, p))), with: .color(.lime))
        }

        // The calendar slides under the header, and fades out below your biggest month.
        let header = Ease.inOut(Ease.part(days, 2.5, 3.2)) * (1 - Ease.part(streak, Self.lift, Self.lift + 0.1))
        if header > 0 {
            let height = Ease.mix(286, 232, Ease.inOut(Ease.part(total, 0, 0.8)))
            let area = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: height - bounds.minY)
            context.opacity = header * (1 - Ease.part(total, 1.1, 1.3))
            context.fill(Path(area), with: .linearGradient(
                Gradient(stops: [.init(color: .ink, location: 0), .init(color: .ink, location: 0.9), .init(color: .ink.opacity(0), location: 1)]),
                startPoint: CGPoint(x: 0, y: area.minY), endPoint: CGPoint(x: 0, y: area.maxY)
            ))
            fade(&context, from: monthBottom - 18, opacity: header * focus * (1 - Ease.part(total, 0, 0.3)))
        }
        // Around your biggest day, when it's in this month or the month's own.
        let ring = Ease.out(Ease.part(days, 5.6, 5.95)) * (1 - Ease.part(total, -0.15, 0.05))
        if ring > 0, let top = review.bestMonth?.topDay {
            let index = top.day + lead
            let out = 4 + (1 - ring) * 16
            let rect = CGRect(x: 24 + Double(index % 7) * far.pitch, y: Self.calendarTop + (Double(index / 7) - targetRow) * far.pitch,
                              width: far.cell, height: far.cell).insetBy(dx: -out, dy: -out)
            context.opacity = ring
            context.stroke(Path(roundedRect: rect, cornerRadius: 11), with: .color(.white), lineWidth: 2.5)
        }
        // The first week waits in the dark below January 1.
        if days < 2.6 { fade(&context, from: 540, opacity: 1 - Ease.part(days, 2, 2.5)) }
    }

    private func fade(_ context: inout GraphicsContext, from y: CGFloat, opacity: Double) {
        guard opacity > 0 else { return }
        let bounds = stage.bounds
        context.opacity = opacity
        context.fill(Path(CGRect(x: bounds.minX, y: y, width: bounds.width, height: max(0, bounds.maxY - y))),
                     with: .linearGradient(Gradient(colors: [.ink.opacity(0), .ink]), startPoint: CGPoint(x: 0, y: y),
                                           endPoint: CGPoint(x: 0, y: y + 36)))
    }
}
