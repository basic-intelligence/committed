import SwiftUI

/// January's card at the top of the Board: the year that just ended, its squares, and **Play**.
/// Lime like the record card, and dismissed for good with ×.
struct YearCardView: View {
    let review: YearInReview
    /// The Mac's popover is narrower than a phone.
    var isCompact = false
    let watch: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 10) {
            HStack(alignment: .center, spacing: 8) {
                Label {
                    Text("Year in review")
                } icon: {
                    TrophyMark(size: 13, color: .onLime)
                }
                .eyebrow()
                .foregroundStyle(Color.onLime)
                Spacer(minLength: 8)
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.onLime)
                        .frame(width: 30, height: 30)
                        .background(Color.ink.opacity(0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -10)
                .padding(.trailing, -8)
                .accessibilityLabel("Dismiss")
                .accessibilityHint("Hides this card. \(Self.afterwards)")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(YearInReview.title(review.year))
                    .font(CommittedType.display(isCompact ? 24 : 30, relativeTo: .title))
                    .displayTracking(isCompact ? 24 : 30)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(summary)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.onLime)
            }
            .fixedSize(horizontal: false, vertical: true)
            YearStrip(review: review)
            Button(action: watch) {
                Label("Play", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lime)
                    .padding(.horizontal, 18)
                    .frame(minHeight: isCompact ? 32 : 44)
                    .background(Color.ink, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(YearPressStyle())
            .padding(.top, 2)
            .accessibilityLabel("Play your \(String(review.year))")
        }
        .padding(isCompact ? 14 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.lime, in: RoundedRectangle(cornerRadius: isCompact ? 14 : 22, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private static var afterwards: String {
        #if os(macOS)
        "Your year stays in the More menu."
        #else
        "Your year stays in your own view."
        #endif
    }

    private var summary: String {
        PersonSummary.plural(review.total, "contribution")
            + (review.streak.map { ", a \($0.length)-day streak" } ?? "")
    }
}

/// The year's squares in one strip, a column a week, as GitHub draws them.
private struct YearStrip: View {
    let review: YearInReview

    private var columns: Int { (review.calendar.dayCount + review.calendar.firstWeekday + 6) / 7 }

    var body: some View {
        Canvas { context, size in
            let pitch = size.width / CGFloat(columns)
            let cell = pitch * 0.8
            for day in review.days.indices {
                let place = day + review.calendar.firstWeekday
                let rect = CGRect(x: CGFloat(place / 7) * pitch, y: CGFloat(place % 7) * pitch, width: cell, height: cell)
                let level = review.levels[day]
                context.fill(Path(roundedRect: rect, cornerRadius: cell * 0.2),
                             with: .color(.ink.opacity([0.1, 0.3, 0.5, 0.74, 1][level])))
            }
        }
        .aspectRatio(CGFloat(columns) / 6.8, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct YearPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}
