import SwiftUI

/// Your year in review over the whole app, with its soundtrack.
struct YearCover: View {
    let years: YearInReviewStore
    let close: () -> Void
    @State private var soundtrack = YearSoundtrackPlayer.bundled()

    var body: some View {
        YearInReviewScreen(years: years, soundtrack: soundtrack, close: close)
            .persistentSystemOverlays(.hidden)
            .statusBarHidden()
    }
}

/// "Your 2026" on your own view, all year: where the Board's card goes once January ends.
struct YearRow: View {
    let year: Int
    /// nil until the year has loaded.
    let total: Int?
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                TrophyMark(size: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(YearInReview.title(year))
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(total.map { PersonSummary.plural($0, "contribution") } ?? "Your year in review")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
                Spacer(minLength: 8)
                Image(systemName: "play.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.lime)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(YearPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Plays your year in review")
    }
}
