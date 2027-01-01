import SwiftUI

/// "And the trophy goes to…": the trophy rises into lime, then opens onto you.
struct YearTrophyScene: View {
    let review: YearInReview
    let stage: YearStage
    /// Seconds into the chapter. It runs on into the next one while the trophy opens.
    let time: Double

    /// The trophy opens as the chapter ends.
    static let opens = 2.0
    static let gone = 2.65

    var body: some View {
        let rise = Ease.expo(Ease.part(time, 0.06, 0.61))
        let open = pow(Ease.part(time, Self.opens + 0.1, Self.gone), 3)
        ZStack(alignment: .topLeading) {
            Color.lime.opacity(1 - Ease.part(time, Self.gone - 0.14, Self.gone))
            ZStack(alignment: .topLeading) {
                Group {
                    YearMeta(stage: stage, leading: "The Committed Awards", trailing: String(review.year), onLime: true)
                        .at(24, 24, stage)
                    YearHeadline(stage: stage, lines: [.init(text: "And the"), .init(text: "trophy goes"), .init(text: "to…")],
                                 size: 62, color: .ink, time: time, start: 0.04, stagger: 0.14)
                        .at(24, 66, stage)
                }
                .opacity(1 - Ease.part(time, Self.opens + 0.1, Self.opens + 0.3))
                TrophyGlyph()
                    .fill(Color.ink, style: FillStyle(eoFill: true))
                    .frame(width: 352 * stage.unit, height: 352 * stage.unit)
                    .scaleEffect(Ease.mix(0.72, 1, rise) * (1 + 10 * open), anchor: UnitPoint(x: 0.5, y: 0.36))
                    .rotationEffect(.degrees(sway), anchor: UnitPoint(x: 0.5, y: 0.36))
                    .opacity(rise)
                    .at(16, 318 + 120 * (1 - rise), stage)
            }
            .frame(width: YearStage.design.width * stage.unit, height: YearStage.design.height * stage.unit, alignment: .topLeading)
            .offset(x: stage.origin.x, y: stage.origin.y)
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
    }

    /// A shake before it opens.
    private var sway: Double {
        let p = Ease.part(time, 1.3, 1.9)
        return p > 0 && p < 1 ? sin(p * .pi * 4) * 3.2 * (1 - p) : 0
    }
}

/// Your trophy: what it could be for runs past under your face and stops on yours, then the year fills
/// in with the days that won it. Also the Trophy share image, with `time` left out.
struct YearAwardPage: View {
    let review: YearInReview
    let award: YearInReview.Award
    let stage: YearStage
    /// Seconds into the chapter; nil for the image.
    var time: Double?
    var top: CGFloat = 24

    private static let drawStarts = 0.9
    static let won = 2.5
    private static let columns = 30
    private static let cellPitch = 11.25
    private static let gridTop: CGFloat = 388

    private var clock: Double { time ?? 100 }

    /// The trophies as they pass, yours last.
    private var wheel: [YearInReview.AwardKind] {
        let others = YearInReview.AwardKind.allCases.filter { $0 != award.kind }
        return (0..<19).map { others[$0 % others.count] } + [award.kind]
    }

    var body: some View {
        let won = Self.won
        ZStack(alignment: .topLeading) {
            glow
            Canvas { context, _ in
                context.scaleBy(x: stage.unit, y: stage.unit)
                drawYear(&context)
            }
            .frame(width: YearStage.design.width * stage.unit, height: YearStage.design.height * stage.unit)
            YearMeta(stage: stage, leading: "The Committed Awards", trailing: String(review.year))
                .at(24, top, stage)
                .opacity(Ease.part(clock, 0.7, 0.9))
            face.at(24, top + 60, stage)
            TrophyGlyph()
                .fill(Color.lime, style: FillStyle(eoFill: true))
                .frame(width: 104 * stage.unit, height: 104 * stage.unit)
                .scaleEffect(clock > won + 0.05 ? max(0, Ease.back(Ease.part(clock, won + 0.05, won + 0.6))) : 0)
                .rotationEffect(.degrees(-30 * (1 - Ease.expo(Ease.part(clock, won + 0.05, won + 0.6)))))
                .at(256, top + 63, stage)
            title.at(22, top + 190, stage)
            YearHeadline(stage: stage, lines: [.init(text: headline.number, lime: true, tail: headline.rest)], size: 32)
                .at(24, top + 311, stage)
                .opacity(Ease.part(clock, won + 0.35, won + 0.5))
            Text(review.detail(award))
                .font(stage.text(18))
                .foregroundStyle(Color.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 336 * stage.unit, alignment: .leading)
                .at(24, top + 347, stage)
                .opacity(Ease.part(clock, won + 1.9, won + 2.1))
        }
        .frame(width: YearStage.design.width * stage.unit, height: YearStage.design.height * stage.unit, alignment: .topLeading)
    }

    /// The number counts up as its days fill in.
    private var headline: (number: String, rest: String) {
        let value = max(1, Int((Double(award.value) * counted).rounded()))
        return review.headline(.init(kind: award.kind, value: value, days: award.days))
    }

    private var counted: Double { Ease.inOut(Ease.part(clock, Self.won + 0.45, Self.won + 2)) }

    private var glow: some View {
        RadialGradient(colors: [Palette.squares[3].color.opacity(0.36), Palette.squares[1].color.opacity(0.3), .clear],
                       center: .center, startRadius: 0, endRadius: 250 * stage.unit)
            .frame(width: 504 * stage.unit, height: 420 * stage.unit)
            .at(-60, top - 14, stage)
            .opacity(Ease.part(clock, Self.won - 0.05, Self.won + 0.45))
    }

    private var face: some View {
        let arrives = Ease.expo(Ease.part(clock, 0.68, 1.03))
        let ring = Ease.expo(Ease.part(clock, Self.won, Self.won + 0.4))
        return YearFace(login: review.login, size: 112 * stage.unit)
            .overlay {
                Circle()
                    .strokeBorder(Color.lime, lineWidth: 3.5 * stage.unit)
                    .padding(-7 * stage.unit)
                    .scaleEffect(1.5 - 0.5 * ring)
                    .opacity(ring)
            }
            .opacity(arrives)
            .scaleEffect(0.8 + 0.2 * arrives)
    }

    @ViewBuilder private var title: some View {
        if clock >= Self.won {
            words(award.kind, color: .white, start: Self.won)
        } else if clock >= Self.drawStarts {
            // Quick at first, slowing onto the last one.
            let p = Ease.part(clock, Self.drawStarts, Self.won)
            let logical = Double(wheel.count - 1) * (1 - pow(1 - p, 3.2))
            words(wheel[min(wheel.count - 2, Int(logical.rounded()))], color: .muted, start: nil)
        }
    }

    private func words(_ kind: YearInReview.AwardKind, color: Color, start: Double?) -> some View {
        YearHeadline(stage: stage, lines: kind.words.map { .init(text: $0) }, size: 60, color: color,
                     time: start == nil ? nil : clock, start: start ?? 0, stagger: 0.08)
    }

    private func drawYear(_ context: inout GraphicsContext) {
        let chosen = Set(award.days)
        let order = Dictionary(uniqueKeysWithValues: award.days.enumerated().map { ($0.element, $0.offset) })
        let size = Self.cellPitch - 2
        for day in review.levels.indices {
            let x = 24 + Double(day % Self.columns) * Self.cellPitch
            let y = Double(top + Self.gridTop) + Double(day / Self.columns) * Self.cellPitch
            let waiting = Ease.part(clock, 0.75, 1.05)
            let level = review.levels[day]
            let isChosen = chosen.isEmpty || chosen.contains(day)
            context.square(x, y, size, .raised, opacity: waiting)
            let place = chosen.isEmpty ? Double(day) / Double(review.levels.count)
                : Double(order[day] ?? day) / Double(max(1, isChosen ? chosen.count : review.levels.count))
            let p = Ease.part(counted, place * 0.94, place * 0.94 + 0.06)
            guard p > 0, level > 0 else { continue }
            let grow = 1 + 0.35 * (1 - p)
            let color = Color.contributionSquares[isChosen ? max(2, level) : level]
            context.square(x - size * (grow - 1) / 2, y - size * (grow - 1) / 2, size * grow, color,
                           opacity: isChosen ? p : p * 0.32)
        }
        // One winning day in a whole year needs pointing at.
        if award.kind == .bigDay, let day = award.days.first {
            let p = Ease.out(Ease.part(clock, Self.won + 1.9, Self.won + 2.3))
            let x = 24 + Double(day % Self.columns) * Self.cellPitch
            let y = Double(top + Self.gridTop) + Double(day / Self.columns) * Self.cellPitch
            let out = 3 + (1 - p) * 12
            context.opacity = p
            context.stroke(Path(roundedRect: CGRect(x: x - out, y: y - out, width: size + 2 * out, height: size + 2 * out),
                                cornerRadius: 4), with: .color(.white), lineWidth: 2)
        }
    }
}
