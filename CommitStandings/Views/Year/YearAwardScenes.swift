import SwiftUI

/// "And the trophy goes to…": the trophy rises into lime over everyone in the running, then opens
/// onto the winner.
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
                    HStack(spacing: -11 * stage.unit) {
                        ForEach(Array(review.draw.enumerated()), id: \.element) { index, login in
                            let p = Ease.part(time, 0.4 + Double(index) * 0.08, 0.85 + Double(index) * 0.08)
                            YearFace(login: login, size: 42 * stage.unit)
                                .padding(3 * stage.unit)
                                .background(Color.lime, in: Circle())
                                .scaleEffect(p > 0 ? Ease.back(p) : 0)
                        }
                    }
                    .at(21, 252, stage)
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

/// The award itself: the draw runs through the faces and stops on the winner, then their year
/// fills in with the days that won it.
struct YearAwardPage: View {
    let review: YearInReview
    let award: YearInReview.Award
    let stage: YearStage
    /// Seconds into the chapter; nil for the image.
    var time: Double?
    var top: CGFloat = 24

    private static let drawStarts = 0.9
    static let won = 2.5
    private static let columns = 28
    private static let cellPitch = 12.05

    private var clock: Double { time ?? 100 }

    /// The faces as they pass, the winner last.
    private var wheel: [String] {
        let people = review.draw.filter { $0 != award.winner }
        guard !people.isEmpty else { return [award.winner] }
        return (0..<19).map { people[($0 * 5 + 3) % people.count] } + [award.winner]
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
            YearMeta(stage: stage, leading: award.kind.title,
                     trailing: time == nil ? String(review.year) : "1 of \(review.awards.count)")
                .at(24, top, stage)
                .opacity(Ease.part(clock, 0.7, 0.9))
            faces.at(24, top + 60, stage)
            TrophyGlyph()
                .fill(Color.lime, style: FillStyle(eoFill: true))
                .frame(width: 104 * stage.unit, height: 104 * stage.unit)
                .scaleEffect(clock > won + 0.05 ? max(0, Ease.back(Ease.part(clock, won + 0.05, won + 0.6))) : 0)
                .rotationEffect(.degrees(-30 * (1 - Ease.expo(Ease.part(clock, won + 0.05, won + 0.6)))))
                .at(256, top + 63, stage)
            name
            YearHeadline(stage: stage, lines: [.init(text: headline.number, lime: true, tail: headline.rest)], size: 34)
                .at(24, top + 282, stage)
                .opacity(Ease.part(clock, won + 0.35, won + 0.5))
            Text(review.detail(award))
                .font(stage.text(18))
                .foregroundStyle(Color.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 336 * stage.unit, alignment: .leading)
                .at(24, top + 322, stage)
                .opacity(Ease.part(clock, won + 1.9, won + 2.1))
        }
        .frame(width: YearStage.design.width * stage.unit, height: YearStage.design.height * stage.unit, alignment: .topLeading)
    }

    private var headline: (number: String, rest: String) {
        guard award.kind == .longestStreak else { return review.headline(award) }
        // A streak counts up as its days fill in.
        let days = Int((Double(award.value) * counted).rounded())
        return ("\(max(1, days)) days", " in a row.")
    }

    private var counted: Double { Ease.inOut(Ease.part(clock, Self.won + 0.45, Self.won + 2)) }

    private var glow: some View {
        RadialGradient(colors: [Palette.squares[3].color.opacity(0.36), Palette.squares[1].color.opacity(0.3), .clear],
                       center: .center, startRadius: 0, endRadius: 250 * stage.unit)
            .frame(width: 504 * stage.unit, height: 420 * stage.unit)
            .at(-60, top - 14, stage)
            .opacity(Ease.part(clock, Self.won - 0.05, Self.won + 0.45))
    }

    private var faces: some View {
        let side = 112 * stage.unit
        let logins = wheel
        let last = Double(logins.count - 1)
        let p = Ease.part(clock, Self.drawStarts, Self.won)
        let position = last * (1 - pow(1 - p, 3.2))
        let base = Int(position)
        let arrives = Ease.expo(Ease.part(clock, 0.68, 1.03))
        let ring = Ease.expo(Ease.part(clock, Self.won, Self.won + 0.4))
        return ZStack {
            ForEach([base, base + 1].filter { $0 < logins.count }, id: \.self) { index in
                YearFace(login: logins[index], size: side)
                    .offset(y: (Double(index) - position) * side)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(Color.lime, lineWidth: 3.5 * stage.unit)
                .padding(-7 * stage.unit)
                .scaleEffect(1.5 - 0.5 * ring)
                .opacity(ring)
        }
        .opacity(arrives)
        .scaleEffect(0.8 + 0.2 * arrives)
        .overlay(alignment: .bottomLeading) {
            // The names flick past under the faces.
            if clock >= Self.drawStarts, clock < Self.won - 0.03 {
                Text(logins[Int(position.rounded())])
                    .font(stage.display(44))
                    .tracking(-1.3 * stage.unit)
                    .foregroundStyle(Color.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .frame(width: 336 * stage.unit, height: 56 * stage.unit, alignment: .leading)
                    .offset(y: 96 * stage.unit)
                    .fixedSize()
                    .frame(width: 0, alignment: .leading)
            }
        }
    }

    private var name: some View {
        YearHeadline(stage: stage, lines: [.init(text: award.isYou ? "You" : award.winner)], size: 74,
                     time: clock, start: Self.won)
            .at(22, top + 196, stage)
    }

    private func drawYear(_ context: inout GraphicsContext) {
        let chosen = Set(award.days)
        let order = Dictionary(uniqueKeysWithValues: award.days.enumerated().map { ($0.element, $0.offset) })
        let size = Self.cellPitch - 2
        for day in award.levels.indices {
            let x = 24 + Double(day % Self.columns) * Self.cellPitch
            let y = Double(top) + 360 + Double(day / Self.columns) * Self.cellPitch
            let waiting = Ease.part(clock, 0.75, 1.05)
            let level = award.levels[day]
            let isChosen = chosen.isEmpty || chosen.contains(day)
            context.square(x, y, size, .raised, opacity: waiting)
            let place = chosen.isEmpty ? Double(day) / Double(award.levels.count)
                : Double(order[day] ?? day) / Double(max(1, isChosen ? chosen.count : award.levels.count))
            let p = Ease.part(counted, place * 0.94, place * 0.94 + 0.06)
            guard p > 0, level > 0 else { continue }
            let grow = 1 + 0.35 * (1 - p)
            let color = Color.contributionSquares[isChosen ? max(2, level) : level]
            context.square(x - size * (grow - 1) / 2, y - size * (grow - 1) / 2, size * grow, color,
                           opacity: isChosen ? p : p * 0.32)
        }
        // One winning day in a whole year needs pointing at.
        if award.kind == .biggestDay, let day = award.days.first {
            let p = Ease.out(Ease.part(clock, Self.won + 1.9, Self.won + 2.3))
            let x = 24 + Double(day % Self.columns) * Self.cellPitch
            let y = Double(top) + 360 + Double(day / Self.columns) * Self.cellPitch
            let out = 3 + (1 - p) * 12
            context.opacity = p
            context.stroke(Path(roundedRect: CGRect(x: x - out, y: y - out, width: size + 2 * out, height: size + 2 * out),
                                cornerRadius: 4), with: .color(.white), lineWidth: 2)
        }
    }
}

/// Where you finished, against the person nearest you: both years run side by side from January 1,
/// and the lead changes hands as it did.
struct YearRaceScene: View {
    let review: YearInReview
    let race: YearInReview.Race
    let stage: YearStage
    let time: Double

    private static let finish = 2.2

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.lime
            ZStack(alignment: .topLeading) {
                YearMeta(stage: stage, leading: "Most contributions", trailing: String(review.year), onLime: true)
                    .at(24, 24, stage)
                YearFace(login: review.login, size: 112 * stage.unit)
                    .scaleEffect(0.6 + 0.4 * Ease.expo(Ease.part(time, 0.3, 0.85)))
                    .at(24, 84, stage)
                if race.youWon {
                    TrophyGlyph()
                        .fill(Color.ink, style: FillStyle(eoFill: true))
                        .frame(width: 104 * stage.unit, height: 104 * stage.unit)
                        .scaleEffect(time > Self.finish ? max(0, Ease.back(Ease.part(time, Self.finish, Self.finish + 0.55))) : 0)
                        .rotationEffect(.degrees(-30 * (1 - Ease.expo(Ease.part(time, Self.finish, Self.finish + 0.55)))))
                        .at(256, 88, stage)
                }
                YearHeadline(stage: stage, lines: review.raceHeadline.map { .init(text: $0) }, size: 78, color: .ink,
                             time: time, start: Self.finish)
                    .at(21, 218, stage)
                lane(review.login, race.yours, race.yourTotal, bar: .ink).at(24, 408, stage)
                    .modifier(Arrival(p: Ease.expo(Ease.part(time, 0.45, 0.8)), stage: stage))
                lane(race.rival, race.theirs, race.rivalTotal, bar: Palette.squares[3].color).at(24, 490, stage)
                    .modifier(Arrival(p: Ease.expo(Ease.part(time, 0.52, 0.87)), stage: stage))
                VStack(alignment: .leading, spacing: 2 * stage.unit) {
                    if let gap = review.raceGap { Text(gap) }
                    if let story = review.raceStory { Text(story) }
                }
                .font(stage.text(18.5, .semibold))
                .tracking(-0.3 * stage.unit)
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 336 * stage.unit, alignment: .leading)
                .at(24, 582, stage)
                .opacity(Ease.part(time, Self.finish + 0.1, Self.finish + 0.3))
            }
            .offset(x: stage.origin.x, y: stage.origin.y)
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
    }

    private struct Arrival: ViewModifier {
        let p: Double
        let stage: YearStage
        func body(content: Content) -> some View { content.opacity(p).offset(y: 14 * stage.unit * (1 - p)) }
    }

    /// The day the race has reached: quick at first, easing into December.
    private var day: Double {
        Double(race.yours.count) * (1 - pow(1 - Ease.part(time, 0.7, Self.finish), 2))
    }

    private func lane(_ login: String, _ running: [Int], _ total: Int, bar: Color) -> some View {
        let index = min(running.count, Int(day))
        let before = index > 0 ? running[index - 1] : 0
        let next = index < running.count ? running[index] : total
        let value = Ease.mix(Double(before), Double(next), day - Double(index))
        let most = Double(max(race.yourTotal, race.rivalTotal, 1))
        return VStack(alignment: .leading, spacing: 8 * stage.unit) {
            HStack(spacing: 8 * stage.unit) {
                YearFace(login: login, size: 30 * stage.unit)
                Text(login)
                    .font(stage.text(17, .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Text(Int(value.rounded()).formatted())
                    .font(stage.display(26))
                    .tracking(-1 * stage.unit)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(Color.ink)
            RoundedRectangle(cornerRadius: 7 * stage.unit)
                .fill(bar)
                .frame(width: max(8, 336 * value / most) * stage.unit, height: 28 * stage.unit)
        }
        .frame(width: 336 * stage.unit, alignment: .leading)
    }
}

/// The trophy cabinet: every award and who took it, yours in lime. Also the Awards share image,
/// with `time` left out.
struct YearCabinetPage: View {
    let review: YearInReview
    let stage: YearStage
    /// Seconds into the chapter; nil for the image.
    var time: Double?
    var top: CGFloat = 24

    private var clock: Double { time ?? 100 }

    static let tile = CGSize(width: 163.5, height: 124)

    static func tileOrigin(_ index: Int, top: CGFloat) -> CGPoint {
        CGPoint(x: 24 + CGFloat(index % 2) * 172.5, y: top + 138 + CGFloat(index / 2) * 132)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            YearMeta(stage: stage, leading: "The Committed Awards", trailing: String(review.year))
                .at(24, top, stage)
                .opacity(Ease.part(clock, 0.25, 0.45))
            YearHeadline(stage: stage, lines: headline, size: 45, time: clock, start: 0.4, stagger: 0.12)
                .at(24, top + 38, stage)
            ForEach(Array(review.awards.enumerated()), id: \.element.id) { index, award in
                let p = Ease.expo(Ease.part(clock, 0.75 + Double(index) * 0.1, 1.25 + Double(index) * 0.1))
                let origin = Self.tileOrigin(index, top: top)
                // Your page folds into your own tile, so that one is already there.
                let folds = time != nil && index == 0 && award.isYou
                tile(award)
                    .scaleEffect(folds ? 1 : 0.9 + 0.1 * p)
                    .opacity(folds ? 1 : p)
                    .at(origin.x, origin.y + (folds ? 0 : 26 * (1 - p)), stage)
            }
        }
    }

    private var headline: [YearHeadline.Line] {
        let words = review.cabinetHeadline
        return [.init(text: words[0]), .init(text: words[1], lime: true)]
    }

    private func tile(_ award: YearInReview.Award) -> some View {
        let secondary = award.isYou ? Color.onLime : .soft
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                YearFace(login: award.winner, size: 36 * stage.unit)
                Spacer(minLength: 0)
                TrophyGlyph()
                    .fill(award.isYou ? Color.ink : .lime, style: FillStyle(eoFill: true))
                    .frame(width: 29 * stage.unit, height: 29 * stage.unit)
            }
            Spacer(minLength: 0)
            Text(award.winner)
                .font(stage.text(13, .medium))
                .foregroundStyle(secondary)
                .truncationMode(.middle)
            Text(award.kind.title)
                .font(stage.text(17, .bold))
                .tracking(-0.6 * stage.unit)
                .foregroundStyle(award.isYou ? Color.ink : .white)
                .minimumScaleFactor(0.7)
                .padding(.top, 1 * stage.unit)
            Text(review.caption(award))
                .font(stage.label(11.5))
                .foregroundStyle(secondary)
                .minimumScaleFactor(0.7)
                .padding(.top, 4 * stage.unit)
        }
        .lineLimit(1)
        .padding(12 * stage.unit)
        .frame(width: Self.tile.width * stage.unit, height: Self.tile.height * stage.unit, alignment: .leading)
        .background(award.isYou ? Color.lime : .raised, in: RoundedRectangle(cornerRadius: 14 * stage.unit))
    }
}
