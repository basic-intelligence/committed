import SwiftUI

/// Everything on the story's stage at one moment. Pure drawing: give it a time and it's the same
/// frame on every device, in a test, and in a screenshot.
struct YearStoryFrame: View {
    let review: YearInReview
    let timeline: YearStoryTimeline
    let stage: YearStage
    let time: Double

    private func local(_ chapter: YearStoryTimeline.Chapter) -> Double { timeline.local(chapter, at: time) }

    /// When the chapter after `chapter` begins, in `chapter`'s own seconds.
    private func ends(_ chapter: YearStoryTimeline.Chapter) -> Double? {
        timeline.next(after: chapter).map { next in next.start - (timeline.entries.first { $0.chapter == chapter }?.start ?? 0) }
    }

    /// On stage from its first frame until the next scene has slid over it.
    private func isOn(_ chapter: YearStoryTimeline.Chapter, lingers: Double = 0.62) -> Bool {
        let local = local(chapter)
        return local >= 0 && local < (ends(chapter) ?? .infinity) + lingers
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.ink
            if let calendarEnds = afterCalendar, time < calendarEnds + 0.62 {
                YearCalendarScene(review: review, stage: stage, timeline: timeline, time: time)
                    .slides(time, in: nil, out: calendarEnds, stage: stage)
            }
            if isOn(.quietDay) {
                YearQuietDayScene(review: review, stage: stage, time: local(.quietDay))
                    .slides(local(.quietDay), in: 0, out: ends(.quietDay), stage: stage)
            }
            if isOn(.notes, lingers: 0) {
                YearNotesScene(review: review, stage: stage, time: local(.notes),
                               fill: timeline.contains(.trophy) ? (ends(.notes) ?? 6) - 0.62 : nil)
                    .slides(local(.notes), in: 0, out: nil, stage: stage)
            }
            if let award = review.award, isOn(.award) {
                YearAwardPage(review: review, award: award, stage: stage, time: local(.award))
                    .offset(x: stage.origin.x, y: stage.origin.y)
                    .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
                    .background(Color.ink)
            }
            if local(.trophy) >= 0, local(.trophy) < YearTrophyScene.gone {
                YearTrophyScene(review: review, stage: stage, time: local(.trophy))
            }
        }
        .frame(width: stage.size.width, height: stage.size.height, alignment: .topLeading)
        .clipped()
        .environment(\.avatarFallbackStyle, .committed)
        .environment(\.layoutDirection, .leftToRight)
        // The design scales as a whole; larger text gets the year as a page instead.
        .dynamicTypeSize(.large)
    }

    /// When the calendar's last chapter hands over, in story time.
    private var afterCalendar: Double? {
        timeline.entries.first { ![.days, .total, .streak].contains($0.chapter) }?.start
    }
}

/// The story as you watch it: full screen, moving on by itself. Tap the right side to skip ahead
/// and the left to go back, hold to stop it, swipe down to close. Reduce Motion turns each chapter
/// into a still; with VoiceOver a chapter waits until you turn it.
struct YearStoryView: View {
    let review: YearInReview
    let player: YearStoryPlayer
    let faces: YearFaces
    @Binding var isMuted: Bool
    let hasSound: Bool
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var isPressing = false
    @State private var pressedAt: Date?

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let full = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                              height: proxy.size.height + insets.top + insets.bottom)
            let stage = YearStage(size: full, top: insets.top + Self.controlsHeight, bottom: max(insets.bottom, 12))
            TimelineView(.animation(paused: !player.isPlaying || reduceMotion)) { context in
                let time = shownTime(at: context.date)
                ZStack(alignment: .topLeading) {
                    YearStoryFrame(review: review, timeline: player.timeline, stage: stage, time: time)
                        .id(reduceMotion ? player.index : 0)
                        .transition(.opacity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(review.spoken(player.chapter))
                        .accessibilityHint("Swipe up or down to change chapter")
                        .accessibilityAddTraits(.updatesFrequently)
                        .accessibilityAdjustableAction { direction in
                            if direction == .increment { player.next() } else { player.previous() }
                        }
                    touches(width: full.width)
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.35) : nil, value: player.index)
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                controls
                    .padding(.top, insets.top)
                    .padding(.horizontal, max(insets.leading, insets.trailing))
                    .frame(maxWidth: max(480, YearStage.design.width * stage.unit))
                    .ignoresSafeArea()
                    .opacity(isPressing ? 0 : 1)
                    .animation(.easeOut(duration: 0.2).delay(isPressing ? 0.22 : 0), value: isPressing)
            }
        }
        .background(Color.ink.ignoresSafeArea())
        .environment(\.yearFaces, faces)
        .onChange(of: isPressing) { _, pressing in
            if pressing {
                pressedAt = Date()
                player.pause()
            } else {
                // Also when the system takes the touch away, which never ends the gesture.
                player.play()
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: player.index) { _, index in
            player.timeline.entries[index].chapter == .award
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.rightArrow) { player.next(); return .handled }
        .onKeyPress(.leftArrow) { player.previous(); return .handled }
        .onKeyPress(.space) { player.isPlaying ? player.pause() : player.play(); return .handled }
        .onKeyPress(.escape) { close(); return .handled }
    }

    static let controlsHeight: CGFloat = 52

    private func shownTime(at date: Date) -> Double {
        guard reduceMotion else { return player.time(at: date) }
        return player.timeline.entries[player.index].start + YearStoryTimeline.settled(player.chapter)
    }

    // MARK: Touches

    private func touches(width: CGFloat) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressing) { _, pressing, _ in pressing = true }
                    .onEnded { value in
                        let held = pressedAt.map { Date().timeIntervalSince($0) } ?? 0
                        if value.translation.height > 110, abs(value.translation.width) < value.translation.height {
                            close()
                        } else if held < 0.3, hypot(value.translation.width, value.translation.height) < 16 {
                            if value.location.x < width / 3 { player.previous() } else { player.next() }
                        }
                    }
            )
            .accessibilityHidden(true)
    }

    // MARK: Controls

    /// Whether the chapter on screen is lime, so the controls over it turn to ink.
    private var isOnLime: Bool { [.quietDay, .trophy].contains(player.chapter) }

    private var controls: some View {
        let color = isOnLime ? Color.ink : .white
        return VStack(spacing: 0) {
            progress(color)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            HStack {
                if hasSound {
                    Button { isMuted.toggle() } label: {
                        controlIcon(isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    }
                    .accessibilityLabel(isMuted ? "Turn sound on" : "Turn sound off")
                }
                Spacer()
                Button(action: close) { controlIcon("xmark") }
                    .accessibilityLabel("Close")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
        }
        .foregroundStyle(color)
        .animation(.easeInOut(duration: 0.25).delay(0.2), value: isOnLime)
    }

    private func controlIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .bold))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 44, height: 40)
            .contentShape(Rectangle())
    }

    private func progress(_ color: Color) -> some View {
        TimelineView(.animation(paused: !player.isPlaying || reduceMotion)) { context in
            let time = player.time(at: context.date)
            HStack(spacing: 4) {
                ForEach(player.timeline.entries, id: \.chapter) { entry in
                    GeometryReader { proxy in
                        Capsule().fill(color.opacity(0.28))
                        Capsule().fill(color)
                            .frame(width: proxy.size.width * (reduceMotion
                                ? (player.timeline.entries[player.index].start >= entry.start ? 1 : 0)
                                : Ease.part(time, entry.start, entry.end)))
                    }
                }
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// The story's main button: ink on lime.
struct YearButtonStyle: ButtonStyle {
    var isPrimary = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isPrimary ? Color.ink : .white)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isPrimary ? Color.lime : .raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

extension YearInReview {
    /// A chapter read aloud.
    func spoken(_ chapter: YearStoryTimeline.Chapter) -> String {
        switch chapter {
        case .days:
            let first = days.first ?? 0
            let start = "January 1: \(PersonSummary.plural(first, "contribution"))."
            guard let bestMonth else { return start }
            return "\(start) \(CalendarYear.monthName(bestMonth.month)) \(monthVerdict.joined(separator: " ")) "
                + "\(bestMonth.total.formatted()) contributions in one month. \(topDayText ?? "")."
        case .total:
            return "\(PersonSummary.plural(total, "contribution")) in \(String(year)), across \(PersonSummary.plural(activeDays, "day"))."
        case .streak:
            return streak.map { "\($0.length) days in a row, \(span($0)). Your longest streak. No outages." } ?? ""
        case .quietDay:
            return "Known issues: \(quietDayTitle ?? "") \(quietDayDetail ?? "") Closed as won’t fix."
        case .notes:
            return "\(login) version \(String(year)). " + notes.map { "\($0.label): \($0.title), \($0.detail)." }.joined(separator: " ")
        case .trophy:
            return "The Committed Awards. And the trophy goes to…"
        case .award:
            guard let award else { return "" }
            let line = headline(award)
            return "You. \(award.kind.title): \(line.number)\(line.rest) \(detail(award))."
        }
    }
}
