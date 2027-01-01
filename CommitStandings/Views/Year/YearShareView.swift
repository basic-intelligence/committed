import SwiftUI
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

/// Where the story ends: the year, the awards and the release notes as images to share, and the
/// notes as Markdown for a README.
struct YearShareView: View {
    let review: YearInReview
    let faces: YearFaces
    let replay: () -> Void
    let close: () -> Void

    @State private var poster: YearPoster? = .year
    @State private var file: SharedFile?
    @State private var sharing: SharedFile?
    @State private var copied = false
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct SharedFile: Identifiable, Equatable {
        let poster: YearPoster
        let url: URL
        var id: URL { url }
    }

    private var tabs: [YearPoster] { YearPoster.tabs(for: review) }
    private var shown: YearPoster { poster ?? .year }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Share your year")
                    .font(CommittedType.display(22, relativeTo: .title2))
                    .displayTracking(22)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(.plain)
                    .font(.headline)
                    .foregroundStyle(Color.lime)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .padding(.leading, 24)
            .padding(.trailing, 8)

            carousel

            VStack(spacing: 12) {
                Picker("Image", selection: Binding(get: { shown }, set: { choose($0) })) {
                    ForEach(tabs) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                shareButton
                secondaryButtons
                if failed {
                    Text("Couldn’t prepare the image.")
                        .font(.footnote)
                        .foregroundStyle(Color.soft)
                }
            }
            .frame(maxWidth: 460)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.ink.ignoresSafeArea())
        .environment(\.yearFaces, faces)
        // Drawn again when a face arrives late, so the image matches the preview.
        .task(id: Key(poster: shown, faces: faces.images.count)) {
            failed = false
            do {
                file = SharedFile(poster: shown, url: try YearPosterRenderer.file(shown, of: review, faces: faces))
            } catch {
                file = nil
                failed = true
            }
        }
        #if DEBUG
        .task {
            guard let poster = YearStoryDebug.sharedPoster else { return }
            try? await Task.sleep(for: .seconds(0.5))
            choose(poster)
        }
        #endif
        #if os(iOS)
        // The image alone: no title or caption rides along into the post or message.
        .sheet(item: $sharing) { file in
            ShareActivity(items: [file.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        #endif
    }

    private struct Key: Equatable {
        let poster: YearPoster
        let faces: Int
    }

    private func choose(_ poster: YearPoster) {
        copied = false
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.4)) { self.poster = poster }
    }

    // MARK: The images

    private var carousel: some View {
        GeometryReader { proxy in
            let height = max(1, proxy.size.height)
            let width = min(height * YearPosterView.canvas.width / YearPosterView.canvas.height, proxy.size.width - 96)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(tabs) { tab in
                        YearPosterView(review: review, poster: tab, width: width)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                            }
                            .scrollTransition { content, phase in
                                content.opacity(phase.isIdentity ? 1 : 0.4).scaleEffect(phase.isIdentity ? 1 : 0.94)
                            }
                            .onTapGesture { choose(tab) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(tab.summary(review))
                            .accessibilityAddTraits(.isImage)
                            .id(tab)
                    }
                }
                .scrollTargetLayout()
                .frame(height: height)
            }
            .contentMargins(.horizontal, max(0, (proxy.size.width - width) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $poster, anchor: .center)
            .scrollIndicators(.never)
        }
    }

    // MARK: Buttons

    private var isReady: Bool { file?.poster == shown }

    private var shareTitle: String {
        switch shown {
        case .year, .trophy: "Share story"
        case .awards: "Share the awards"
        case .notes: "Share the notes"
        }
    }

    @ViewBuilder private var shareButton: some View {
        #if os(iOS)
        Button { sharing = file } label: {
            Label(shareTitle, systemImage: "square.and.arrow.up")
        }
        .buttonStyle(YearButtonStyle())
        .disabled(!isReady)
        #else
        if isReady, let file {
            ShareLink(item: file.url) { Label(shareTitle, systemImage: "square.and.arrow.up") }
                .buttonStyle(YearButtonStyle())
        } else {
            Button {} label: { Label(shareTitle, systemImage: "square.and.arrow.up") }
                .buttonStyle(YearButtonStyle())
                .disabled(true)
        }
        #endif
    }

    private var secondaryButtons: some View {
        HStack(spacing: 20) {
            Button("Watch again", systemImage: "arrow.counterclockwise", action: replay)
            if shown == .notes {
                Button(copied ? "Copied" : "Copy for README", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    copyMarkdown()
                }
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHint("Copies the notes as Markdown")
            }
            #if os(macOS)
            Button("Save PNG…", systemImage: "square.and.arrow.down") { save() }
                .disabled(!isReady)
            #endif
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(Color.soft)
        .frame(minHeight: 44)
        .sensoryFeedback(.success, trigger: copied) { _, now in now }
    }

    private func copyMarkdown() {
        #if os(iOS)
        UIPasteboard.general.string = review.markdown
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(review.markdown, forType: .string)
        #endif
        copied = true
    }

    #if os(macOS)
    private func save() {
        guard let file, let png = try? Data(contentsOf: file.url), let window = NSApp.keyWindow else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = file.url.lastPathComponent
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            try? png.write(to: destination, options: .atomic)
        }
    }
    #endif
}

/// The year as a page to read, in place of the story at accessibility text sizes and where a phone
/// on its side leaves the story too small: the same facts, in text that grows.
struct YearReaderView: View {
    let review: YearInReview
    let faces: YearFaces
    let close: () -> Void
    @State private var sharing: YearShareView.SharedFile?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(.plain)
                    .font(.headline)
                    .foregroundStyle(Color.lime)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("\(Text(review.login)) \(Text("v\(String(review.year))").foregroundStyle(Color.lime))")
                        .font(CommittedType.display(34, relativeTo: .largeTitle))
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(review.notes) { note in
                        entry(note.label, title: note.title, detail: note.detail)
                    }
                    if let race = review.race {
                        entry("Most contributions", title: review.raceHeadline.joined(separator: " "),
                              detail: [review.raceGap, review.raceStory].compactMap { $0 }.joined(separator: " ")
                                + " \(review.login) \(race.yourTotal.formatted()), \(race.rival) \(race.rivalTotal.formatted()).")
                    }
                    ForEach(review.awards.filter { $0.kind != .mostContributions }) { award in
                        entry(award.kind.title, title: award.winner, detail: review.caption(award))
                    }
                    VStack(spacing: 10) {
                        ForEach(YearPoster.tabs(for: review)) { poster in
                            shareButton(poster)
                        }
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color.ink.ignoresSafeArea())
        #if os(iOS)
        .sheet(item: $sharing) { file in
            ShareActivity(items: [file.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        #endif
    }

    private func entry(_ label: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).eyebrow().foregroundStyle(Color.lime)
            Text(title).font(.title2.weight(.bold)).foregroundStyle(.white)
            Text(detail).font(.body).foregroundStyle(Color.soft)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func shareButton(_ poster: YearPoster) -> some View {
        #if os(iOS)
        Button("Share \(poster.title.lowercased()) image") {
            sharing = (try? YearPosterRenderer.file(poster, of: review, faces: faces)).map { .init(poster: poster, url: $0) }
        }
        .buttonStyle(YearButtonStyle(isPrimary: poster == .year))
        #else
        if let url = try? YearPosterRenderer.file(poster, of: review, faces: faces) {
            ShareLink(item: url) { Text("Share \(poster.title.lowercased()) image") }
                .buttonStyle(YearButtonStyle(isPrimary: poster == .year))
        }
        #endif
    }
}
