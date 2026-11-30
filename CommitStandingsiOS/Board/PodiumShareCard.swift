import SwiftUI

/// The Board's 1st, 2nd or 3rd place rank card as a share image (`BoardShareStyle.podium`): the
/// hero card's metal frame (`CardChrome`) and trophy (`PodiumTrophy`), the Window's rank title,
/// your place, your login, then your Contributions and streak as chips. Fixed sizes: the share
/// image renders at one Dynamic Type size and scales the card to fit.
struct PodiumShareCard: View {
    static let size = CGSize(width: 320, height: 360)

    let snapshot: WidgetSnapshot
    let podium: Podium

    private var state: LiveRankState { snapshot.state }

    var body: some View {
        VStack(spacing: 0) {
            PodiumTrophy(podium: podium, size: 112, animated: false)
            Text((state.contributionWindow ?? .daily).rankTitle)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .tracking(1.8)
                .foregroundStyle(podium.metal[0])
                .padding(.top, 14)
            Text("#\(podium.place)")
                .font(CommittedType.display(56, relativeTo: .largeTitle))
                .displayTracking(56)
                .foregroundStyle(.white)
                .padding(.top, 2)
            if !snapshot.selfLogin.isEmpty {
                HStack(spacing: 8) {
                    AvatarView(username: snapshot.selfLogin, size: 22)
                        .overlay { Circle().strokeBorder(podium.metal[1], lineWidth: 1.5) }
                    Text(snapshot.selfLogin)
                        .font(.system(size: 13, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(1.1)
                        .foregroundStyle(.white)
                        .truncationMode(.middle)
                }
                .padding(.top, 10)
            }
            Spacer(minLength: 12)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chips }
                VStack(spacing: 8) { chips }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1) }
        }
        .lineLimit(1)
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
        .frame(width: Self.size.width, height: Self.size.height)
        .modifier(CardChrome(podium: podium))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var chips: some View {
        HStack(spacing: 7) {
            ContributionGrid(size: 13, color: .lime)
            Text(state.contributions?.formatted() ?? "–")
                .foregroundStyle(Color.lime)
                .monospacedDigit()
            Text(state.contributions == 1 ? "Contribution" : "Contributions").foregroundStyle(Color.soft)
        }
        .statChip()
        if StreakLabel.number(state.streak) != nil {
            HStack(spacing: 7) {
                StreakBadge(streak: state.streak, markSize: 13, relativeTo: .footnote, markColor: .lime)
                    .foregroundStyle(.white)
                Text("day streak").foregroundStyle(Color.soft)
            }
            .statChip()
        }
    }

    private var accessibilityText: String {
        var parts = ["\(podium.spokenPlace.capitalized) on the board", LiveRankText.countAccessibility(state)]
        if let streak = StreakLabel.spoken(state.streak) { parts.append(streak) }
        return parts.joined(separator: ", ")
    }
}

extension Podium {
    /// Your place on the board the snapshot shows, when it's 1st–3rd of four or more.
    init?(_ state: LiveRankState) {
        self.init(rank: state.rank, competitorCount: state.competitorCount)
    }
}
