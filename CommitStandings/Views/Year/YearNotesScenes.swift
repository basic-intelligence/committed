import SwiftUI

/// Your quietest weekday, as a known issue: every week of the year as a column of squares, filled
/// for the days you showed up.
struct YearQuietDayScene: View {
    let review: YearInReview
    let stage: YearStage
    /// Seconds into the chapter.
    let time: Double

    private static let columnPitch: CGFloat = 48.8

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in draw(&context) }
                .frame(width: stage.size.width, height: stage.size.height)
            ZStack(alignment: .topLeading) {
                YearMeta(stage: stage, leading: "Known issues", trailing: String(review.year), onLime: true)
                    .at(24, 24, stage)
                YearHeadline(stage: stage, lines: [.init(text: review.quietDayTitle ?? "")], size: 84, color: .ink)
                    .at(22, 70, stage)
                Text(review.quietDayDetail ?? "")
                    .font(stage.text(21, .semibold))
                    .tracking(-0.4 * stage.unit)
                    .foregroundStyle(Color.ink)
                    .fixedSize()
                    .at(24, 158, stage)
                    .opacity(Ease.part(time, 1.05, 1.25))
                stamp.at(24, 206, stage)
                ForEach(0..<7, id: \.self) { weekday in
                    VStack(alignment: .leading, spacing: 2 * stage.unit) {
                        Text(CalendarYear.weekdayNames[weekday].prefix(3))
                            .font(stage.label(12.5))
                            .foregroundStyle(Color.onLime)
                        Text("\(review.activeByWeekday[weekday])")
                            .font(stage.display(21))
                            .tracking(-0.8 * stage.unit)
                            .foregroundStyle(Color.ink)
                            .opacity(Ease.part(time, filled(weekday), filled(weekday) + 0.12))
                    }
                    .fixedSize()
                    .at(24 + CGFloat(weekday) * Self.columnPitch, 556, stage)
                }
            }
            .offset(x: stage.origin.x, y: stage.origin.y)
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
        .background(Color.lime)
    }

    private var stamp: some View {
        let p = pow(Ease.part(time, 1.6, 1.86), 3)
        return HStack(spacing: 8 * stage.unit) {
            Image(systemName: "checkmark").font(stage.text(14, .heavy)).foregroundStyle(Color.lime)
            Text("Closed as won’t fix").font(stage.text(16, .semibold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 14 * stage.unit)
        .frame(height: 40 * stage.unit)
        .background(Color.ink, in: Capsule())
        .fixedSize()
        .scaleEffect(1.7 - 0.7 * p, anchor: .leading)
        .rotationEffect(.degrees(-7 * (1 - p)))
        .opacity(time > 1.6 ? min(1, p * 2 + 0.2) : 0)
    }

    private func begins(_ weekday: Int) -> Double { 0.4 + Double(weekday) * 0.13 }
    private func filled(_ weekday: Int) -> Double { begins(weekday) + Double(review.activeByWeekday[weekday]) * 0.01 }

    private func draw(_ context: inout GraphicsContext) {
        context.enter(stage)
        for weekday in 0..<7 {
            let x = 24 + CGFloat(weekday) * Self.columnPitch
            let weeks = (0..<review.calendar.dayCount).count { review.calendar.weekday(of: $0) == weekday }
            for week in 0..<weeks {
                let spot = CGPoint(x: x + CGFloat(week % 4) * 11, y: 532 - CGFloat(week / 4) * 17.2)
                context.square(spot.x, spot.y, 9.8, .limeDeep, opacity: 0.6)
                guard week < review.activeByWeekday[weekday] else { continue }
                let start = begins(weekday) + Double(week) * 0.01
                let p = Ease.out(Ease.part(time, start, start + 0.22))
                if p > 0 { context.square(spot.x, spot.y - 30 * (1 - p), 9.8, .ink, opacity: min(1, p * 1.4)) }
            }
        }
    }
}

/// The year as release notes: "ari-linden v2026", then New, Uptime, Improved, Changed, Known. Also
/// the Notes share image, with `time` left out.
struct YearNotesPage: View {
    let review: YearInReview
    let stage: YearStage
    /// Seconds into the chapter; nil for the image.
    var time: Double?
    /// Where the page starts in the design.
    var top: CGFloat = 24
    /// Fades the trophy while the story grows it over the screen.
    var trophyOpacity: Double = 1

    var body: some View {
        ZStack(alignment: .topLeading) {
            YearBrand(stage: stage, trailing: "Dec 31, \(String(review.year))", trophyOpacity: trophyOpacity)
                .at(24, top, stage)
            YearHeadline(stage: stage, lines: [.init(text: review.login), .init(text: "v\(String(review.year))", lime: true)],
                         size: 56)
                .at(22, top + 38, stage)
            VStack(spacing: 0) {
                ForEach(Array(review.notes.enumerated()), id: \.element.id) { index, note in
                    let start = 0.32 + Double(index) * 0.09
                    let p = time.map { Ease.expo(Ease.part($0, start, start + 0.4)) } ?? 1
                    row(note)
                        .opacity(p)
                        .offset(y: 18 * stage.unit * (1 - p))
                }
            }
            .frame(width: 336 * stage.unit)
            .at(24, top + 164, stage)
        }
    }

    private func row(_ note: YearInReview.Note) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(.white.opacity(0.14)).frame(height: max(1, stage.unit))
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(note.label)
                    .font(stage.label())
                    .textCase(.uppercase)
                    .foregroundStyle(Color.lime)
                    .frame(width: 92 * stage.unit, alignment: .leading)
                VStack(alignment: .leading, spacing: 1 * stage.unit) {
                    Text(note.title)
                        .font(stage.text(19, .semibold))
                        .tracking(-0.5 * stage.unit)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.6)
                    Text(note.detail)
                        .font(stage.text(15.5, .regular))
                        .foregroundStyle(Color.muted)
                        .minimumScaleFactor(0.7)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 10 * stage.unit)
            .padding(.bottom, 12 * stage.unit)
        }
    }
}

/// The release notes in the story; before your trophy, the small one grows until the screen is lime.
struct YearNotesScene: View {
    let review: YearInReview
    let stage: YearStage
    let time: Double
    /// When the trophy starts growing; nil when the story ends here.
    let fill: Double?

    var body: some View {
        let p = fill.map { Ease.part(time, $0, $0 + 0.57) } ?? 0
        ZStack(alignment: .topLeading) {
            Color.ink
            YearNotesPage(review: review, stage: stage, time: time, trophyOpacity: p > 0 ? 0 : 1)
                .offset(x: stage.origin.x, y: stage.origin.y)
            if p > 0 {
                Canvas { context, _ in
                    if p > 0.97 {
                        context.fill(Path(CGRect(origin: .zero, size: stage.size)), with: .color(.lime))
                        return
                    }
                    context.enter(stage)
                    let size = 20 * pow(4_000 / 20, pow(p, 1.7))
                    let x = Ease.mix(34, 192, Ease.inOut(p))
                    let y = Ease.mix(35, 341, Ease.inOut(p))
                    // The glyph's own middle is solid, so it covers the screen as it grows.
                    let rect = CGRect(x: x - size / 2, y: y - size * 0.35, width: size, height: size)
                    context.fill(TrophyGlyph().path(in: rect), with: .color(.lime), style: FillStyle(eoFill: true))
                }
            }
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
    }
}
