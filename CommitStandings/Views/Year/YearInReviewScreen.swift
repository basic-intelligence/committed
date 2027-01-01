import SwiftUI

/// Your year in review, start to finish: it loads whatever isn't saved yet, plays the story, and
/// ends on the share screen. The iPhone shows it full screen; the Mac in its own window.
struct YearInReviewScreen: View {
    let years: YearInReviewStore
    var soundtrack: (any YearSoundtrack)?
    let close: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.loadsGitHubAvatars) private var loadsGitHubAvatars
    @Environment(\.savedAvatars) private var savedAvatars
    @Environment(\.scenePhase) private var scenePhase
    @State private var opened: Opened?
    @State private var faces = YearFaces()
    @State private var facesReady = false
    @State private var attempt = 0
    @State private var isMuted = false
    @State private var height: CGFloat = 800

    /// The year as it was when the story opened: a refresh can't change it halfway through.
    private struct Opened {
        let review: YearInReview
        let player: YearStoryPlayer
        let trophy: URL?
    }

    private enum Shown: Equatable { case loading, unavailable, quiet, story, share, reader }

    private var shown: Shown {
        guard let opened else { return attemptFinished ? .unavailable : .loading }
        if opened.review.total == 0 { return .quiet }
        if dynamicTypeSize.isAccessibilitySize || height < 480 { return .reader }
        return opened.player.isFinished ? .share : .story
    }

    @State private var attemptFinished = false

    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            switch shown {
            case .loading: YearLoadingView(year: years.year, close: close)
            case .unavailable: unavailable
            case .quiet: quiet
            case .reader:
                if let opened { YearReaderView(review: opened.review, faces: faces, close: close) }
            case .story:
                if let opened {
                    YearStoryView(review: opened.review, player: opened.player, faces: faces, trophy: opened.trophy,
                                  isMuted: $isMuted, hasSound: soundtrack != nil, close: close)
                        .transition(.opacity)
                }
            case .share:
                if let opened {
                    YearShareView(review: opened.review, faces: faces, replay: { opened.player.replay() }, close: close)
                        .transition(.opacity.combined(with: .offset(y: 24)))
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .animation(.smooth(duration: 0.45), value: shown)
        .preferredColorScheme(.dark)
        .tint(.lime)
        .task(id: attempt) { await open() }
        .onChange(of: isMuted) { soundtrack?.isMuted = isMuted }
        .onChange(of: voiceOver) { opened?.player.advances = !voiceOver }
        .onChange(of: shown) { _, now in
            // The page has no soundtrack, and nothing runs behind it.
            if now == .reader { opened?.player.pause() } else if now == .story { opened?.player.play() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == Self.hidden { opened?.player.pause() } else if phase == .active, shown == .story { opened?.player.play() }
        }
        .onDisappear {
            opened?.player.stop()
            opened = nil
        }
    }

    /// The phase that stops the story: anything over the app on iPhone. A Mac window plays on
    /// behind another app's, as a video would.
    private static var hidden: ScenePhase {
        #if os(macOS)
        .background
        #else
        .inactive
        #endif
    }

    private func open() async {
        attemptFinished = false
        if years.isComplete {
            // A year fetched in its first hours catches up for next time.
            Task { await years.load() }
        } else {
            // The Board may already be fetching it.
            while years.isLoading, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            await years.load()
        }
        guard !Task.isCancelled else { return }
        guard let review = years.review else {
            attemptFinished = true
            return
        }
        // Faces first, but never for long: initials stand in for any that are late.
        facesReady = false
        Task {
            await YearFaces.load(review.faces, saved: savedAvatars, fromGitHub: loadsGitHubAvatars) { faces = $0 }
            facesReady = true
        }
        let deadline = ContinuousClock.now + .seconds(2.5)
        while !facesReady, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard !Task.isCancelled else { return }
        isMuted = soundtrack?.isMuted ?? true
        let player = YearStoryPlayer(timeline: YearStoryTimeline(review), soundtrack: voiceOver ? nil : soundtrack)
        player.advances = !voiceOver
        let trophy = review.featuredAward == nil ? nil : try? YearPosterRenderer.file(.trophy, of: review, faces: faces)
        opened = Opened(review: review, player: player, trophy: trophy)
        if shown == .story {
            #if DEBUG
            if let time = YearStoryDebug.holdsAt { player.hold(at: time); return }
            if YearStoryDebug.opensShare { player.finishNow(); return }
            #endif
            player.play()
        }
    }

    private var unavailable: some View {
        message("Couldn’t load your year", "GitHub didn’t answer. Check your connection and try again.") {
            Button("Try again") { attempt += 1 }.buttonStyle(YearButtonStyle())
        }
    }

    private var quiet: some View {
        message("A quiet \(String(opened?.review.year ?? 0))",
                "GitHub shows no contributions for you that year, so there’s nothing to play back. Private work only counts once it’s turned on in your GitHub profile.") {
            EmptyView()
        }
    }

    private func message(_ title: String, _ detail: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 14) {
            Spacer()
            TrophyMark(size: 40)
            Text(title)
                .font(CommittedType.display(28, relativeTo: .title))
                .displayTracking(28)
                .foregroundStyle(.white)
            Text(detail)
                .font(.body)
                .foregroundStyle(Color.soft)
            Spacer()
            action()
            Button("Close", action: close).buttonStyle(YearButtonStyle(isPrimary: false))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .padding(24)
    }
}

/// While the years arrive: one square of the calendar, breathing.
private struct YearLoadingView: View {
    let year: Int?
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    var body: some View {
        VStack(spacing: 22) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.lime)
                .frame(width: 56, height: 56)
                .opacity(bright || reduceMotion ? 1 : 0.3)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(), value: bright)
            Text("Getting your \(year.map(String.init) ?? "year")…")
                .font(.headline)
                .foregroundStyle(Color.soft)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(4)
            .accessibilityLabel("Close")
        }
        .onAppear { bright = true }
    }
}

#if DEBUG
/// Debug builds only: `-ScreenshotYearAt <seconds>` holds the story at a moment, and
/// `-ScreenshotYearShare [awards|notes]` opens it on the share screen, on that image.
enum YearStoryDebug {
    private static let arguments = ProcessInfo.processInfo.arguments

    static var holdsAt: Double? {
        guard let index = arguments.firstIndex(of: "-ScreenshotYearAt"), arguments.indices.contains(index + 1) else { return nil }
        return Double(arguments[index + 1])
    }

    static var opensShare: Bool { arguments.contains("-ScreenshotYearShare") }

    static var sharedPoster: YearPoster? {
        guard let index = arguments.firstIndex(of: "-ScreenshotYearShare"), arguments.indices.contains(index + 1) else { return nil }
        return YearPoster(rawValue: arguments[index + 1])
    }
}
#endif
