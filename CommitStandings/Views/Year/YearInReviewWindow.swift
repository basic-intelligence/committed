#if os(macOS)
import SwiftUI

/// Your year in review on the Mac: its own window, phone-shaped like the story, opened from the
/// popover's January card and the ⋯ menu. Silent: the soundtrack's license keeps the recording off
/// the hosted machines that build the Mac app.
struct YearInReviewWindow: Scene {
    static let id = "yearInReview"
    let years: YearInReviewStore

    @MainActor
    static func open(_ openWindow: OpenWindowAction) {
        openAccessoryWindow(id: id, using: openWindow)
    }

    var body: some Scene {
        Window("Year in review", id: Self.id) {
            YearInReviewWindowContent(years: years)
        }
        .defaultSize(width: 430, height: 764)
        .defaultPosition(.center)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .restorationBehavior(.disabled)
    }
}

private struct YearInReviewWindowContent: View {
    let years: YearInReviewStore
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        YearInReviewScreen(years: years) { dismissWindow(id: YearInReviewWindow.id) }
            .frame(minWidth: 360, minHeight: 600)
            .environment(\.colorScheme, .dark)
    }
}
#endif
