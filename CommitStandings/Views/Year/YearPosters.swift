import SwiftUI

/// The images the share screen sends, each a 9:16 story (1080 × 1920) in the same fixed look as the
/// app's other share images.
enum YearPoster: String, CaseIterable, Identifiable, Sendable {
    case year
    case trophy
    case notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .year: "Year"
        case .trophy: "Trophy"
        case .notes: "Notes"
        }
    }

    func summary(_ review: YearInReview) -> String {
        switch self {
        case .year:
            "Your \(review.year): \(review.total.formatted()) contributions"
                + (review.streak.map { ", a \($0.length)-day streak" } ?? "")
        case .trophy:
            review.award.map { "Your \(review.year) trophy: \($0.kind.title)" } ?? ""
        case .notes: "Your \(review.year) as release notes"
        }
    }
}

struct YearPosterView: View {
    let review: YearInReview
    let poster: YearPoster
    let width: CGFloat

    static let canvas = BoardShareFormat.story.canvas

    private var size: CGSize { CGSize(width: width, height: width * Self.canvas.height / Self.canvas.width) }

    var body: some View {
        let stage = YearStage(size: size)
        ZStack(alignment: .topLeading) {
            Color.ink
            Group {
                switch poster {
                case .year: year(stage)
                case .trophy:
                    if let award = review.award { YearAwardPage(review: review, award: award, stage: stage, top: 62) }
                case .notes: YearNotesPage(review: review, stage: stage, top: 62)
                }
                footer(stage).at(24, 628, stage)
            }
            .offset(x: stage.origin.x, y: stage.origin.y)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        // An image looks the same whatever the device's settings.
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.avatarFallbackStyle, .committed)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func year(_ stage: YearStage) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.scaleBy(x: stage.unit, y: stage.unit)
                for day in review.days.indices {
                    let point = YearGrid.position(of: day, in: review.calendar)
                    context.square(point.x, point.y, YearGrid.cell, Color.contributionSquares[review.levels[day]])
                }
            }
            .frame(width: YearStage.design.width * stage.unit, height: YearStage.design.height * stage.unit)
            YearBrand(stage: stage, trailing: String(review.year)).at(24, 62, stage)
            Text(review.total.formatted())
                .font(stage.display(90))
                .tracking(-3 * stage.unit)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .foregroundStyle(Color.lime)
                .frame(width: 338 * stage.unit, height: 92 * stage.unit, alignment: .leading)
                .at(21, 98, stage)
            Text("contributions in \(String(review.year))")
                .font(stage.text(20, .semibold))
                .foregroundStyle(.white)
                .fixedSize()
                .at(24, 194, stage)
            ForEach(0..<12, id: \.self) { month in
                let origin = YearGrid.origin(ofMonth: month)
                Text(CalendarYear.monthName(month).prefix(3))
                    .font(stage.label(10.5))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.muted)
                    .at(origin.x, origin.y - 17, stage)
            }
            if let streak = review.streak {
                HStack(spacing: 8 * stage.unit) {
                    YearFlame().fill(Color.lime, style: FillStyle(eoFill: true))
                        .frame(width: 32 * stage.unit, height: 32 * stage.unit)
                    Text("\(streak.length)-day streak")
                        .font(stage.display(34))
                        .tracking(-1 * stage.unit)
                        .foregroundStyle(.white)
                }
                .fixedSize()
                .at(23, 526, stage)
                Text(review.span(streak))
                    .font(stage.text(16))
                    .foregroundStyle(Color.soft)
                    .fixedSize()
                    .at(24, 574, stage)
            }
        }
    }

    private func footer(_ stage: YearStage) -> some View {
        HStack(spacing: 8 * stage.unit) {
            YearFace(login: review.login, size: 26 * stage.unit)
            Text("@\(review.login)").font(stage.text(15, .semibold))
            Spacer(minLength: 8)
            Text("gitcommitted.app")
                .font(stage.label(11.5))
                .foregroundStyle(Color.muted)
                .fixedSize()
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .frame(width: 336 * stage.unit, height: 28 * stage.unit)
    }
}

@MainActor
enum YearPosterRenderer {
    /// The image as a PNG in a temporary folder, for the share sheet. Each render replaces the last.
    static func file(_ poster: YearPoster, of review: YearInReview, faces: YearFaces) throws -> URL {
        try ShareImageRenderer.file(
            YearPosterView(review: review, poster: poster, width: YearPosterView.canvas.width)
                .environment(\.yearFaces, faces),
            folder: "year-share", name: "Committed-\(String(review.year))-\(poster.rawValue).png"
        )
    }
}
