import SwiftUI
import UIKit

/// You against `friend` over one Window, as the Board counts it: each person's own total for the
/// Window (`ContributionHistory.total(for:asOf:)`), so the numbers match the Board's.
struct FaceOff: Equatable, Sendable {
    /// Your login, as GitHub shows it.
    let you: String
    /// Theirs.
    let friend: String
    let window: ContributionWindow
    let yourTotal: Int
    let theirTotal: Int
    /// The days counted, as the image prints them: "Nov 22", "Nov 16 to Nov 22".
    let rangeText: String
    /// Numbers are grouped for this locale: "1,204".
    var locale: Locale = .current

    func formatted(_ total: Int) -> String {
        total.formatted(.number.locale(locale))
    }

    var accessibilityLabel: String {
        "\(you) \(yourTotal), \(friend) \(theirTotal), \(window.accessibilityDescription)"
    }

    /// The name the PNG is saved under.
    func fileName(_ format: BoardShareFormat) -> String {
        "Committed-faceoff-\(you.lowercased())-vs-\(friend.lowercased())-\(window.shortTitle.replacingOccurrences(of: " ", with: "-"))-\(format.rawValue).png"
    }
}

extension FaceOff {
    /// You against `friend` over `window` as of `reference`: nil until both calendars have loaded,
    /// on your own view, and before you're known.
    @MainActor
    init?(store: StandingsStore, friend: String, window: ContributionWindow, asOf reference: Date,
          locale: Locale = .current) {
        guard let you = store.selfCompetitor?.username, you.lowercased() != friend.lowercased(),
              let mine = store.history(for: you), let theirs = store.history(for: friend) else { return nil }
        let range = mine.days(in: window, asOf: reference)
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.locale = locale
        style.timeZone = mine.timeZone
        let first = range.lowerBound.formatted(style), last = range.upperBound.formatted(style)
        self.init(you: you, friend: friend, window: window,
                  yourTotal: mine.total(for: window, asOf: reference),
                  theirTotal: theirs.total(for: window, asOf: reference),
                  rangeText: first == last ? first : "\(first) to \(last)", locale: locale)
    }
}

// MARK: - The image

/// A single 720-unit design grid for the share preview and both PNG sizes.
struct FaceOffCard: View {
    let faceOff: FaceOff
    let format: BoardShareFormat
    var savedAvatars: AvatarCache? = .shared
    var portraits: [String: UIImage] = [:]

    private var story: Bool { format == .story }
    private var top: CGFloat { story ? 307 : 14 }
    private var bottom: CGFloat { story ? 847 : 426 }

    var body: some View {
        let mine = portraits[faceOff.you] ?? savedAvatars?.image(for: faceOff.you)
        let theirs = portraits[faceOff.friend] ?? savedAvatars?.image(for: faceOff.friend)
        Canvas { context, size in
            let scale = size.width / 720
            context.scaleBy(x: scale, y: scale)
            let height = size.height / scale
            context.fill(Path(CGRect(x: 0, y: 0, width: 720, height: height)), with: .color(.lime))
            let frame = polygon([(14, 39), (39, 14), (681, 14), (706, 39),
                                 (706, height - 39), (681, height - 14), (39, height - 14), (14, height - 39)])
            context.clip(to: frame)
            context.fill(frame, with: .color(Color(white: 0.065)))
            if story {
                label("Who shipped", in: context, at: (360, 145), size: 98, width: 638, color: .white)
                label("more?", in: context, at: (360, 238), size: 102, width: 638, color: .lime)
            }
            portrait(mine, login: faceOff.you, right: false, in: context)
            portrait(theirs, login: faceOff.friend, right: true, in: context)
            drawSplit(in: context)
            context.fill(polygon([(217, 13), (503, 13), (475, 65), (245, 65)]), with: .color(.lime))
            context.fill(TrophyGlyph().path(in: CGRect(x: 267, y: 20, width: 32, height: 32)), with: .color(.ink))
            label("Committed", in: context, at: (380, 36), size: 31, width: 155, color: .ink)
            player(faceOff.you, total: faceOff.yourTotal, right: false, in: context)
            player(faceOff.friend, total: faceOff.theirTotal, right: true, in: context)
            drawDate(in: context)
        }
        .frame(width: format.canvas.width, height: format.canvas.height)
        .environment(\.colorScheme, .dark)
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
    }

    /// Measure before condensing so even long handles stay inside their own plate.
    private func label(_ string: String, in context: GraphicsContext, at center: (CGFloat, CGFloat),
                       size: CGFloat, width: CGFloat, color: Color, compression: CGFloat = 1,
                       slant: CGFloat = 0) {
        var layer = context
        let text = layer.resolve(Text(string).font(.custom(CommittedType.displayFace, fixedSize: size))
            .tracking(-size * 0.025).foregroundStyle(color))
        let naturalWidth = text.measure(in: CGSize(width: 5000, height: 500)).width
        let fit = min(compression, width / max(1, naturalWidth))
        layer.translateBy(x: center.0, y: center.1)
        layer.concatenate(CGAffineTransform(a: fit, b: 0, c: slant, d: min(1, fit / 0.68), tx: 0, ty: 0))
        layer.draw(text, at: .zero)
    }

    private func portrait(_ image: UIImage?, login: String, right: Bool, in context: GraphicsContext) {
        var layer = context
        let edge: CGFloat = right ? 720 : 0
        layer.clip(to: polygon([(edge, top), (435, top), (285, bottom), (edge, bottom - 30)]))
        let x: CGFloat = right ? 553 : 167
        let height = bottom - top
        let bounds = CGRect(x: 0, y: top, width: 720, height: height)
        layer.fill(Path(bounds), with: .color(AvatarColor.color(for: login)))
        if let image {
            // Preserve the original orientation, including lettering in a GitHub avatar.
            let scale = max(540 / image.size.width, height / image.size.height)
            let width = image.size.width * scale
            layer.draw(Image(uiImage: image), in: CGRect(x: x - width / 2, y: top - (story ? 0 : 34),
                                                        width: width, height: image.size.height * scale))
        } else {
            label(AvatarColor.letterInitials(for: login), in: layer, at: (right ? 570 : 150, bounds.midY),
                  size: 134, width: 180, color: .white)
        }
    }

    private func drawSplit(in context: GraphicsContext) {
        var layer = context
        let middle = (top + bottom) / 2
        layer.clip(to: polygon([(0, top), (720, top), (720, bottom - 30), (360, bottom), (0, bottom - 30)]))
        // Static halftone and repeatable speed lines, identical on every render.
        var dots = Path()
        for y in stride(from: top, to: bottom, by: 5) {
            for x in stride(from: 0, to: 720, by: 5) {
                dots.addEllipse(in: CGRect(x: CGFloat(x), y: y, width: 2.5, height: 2.5))
            }
        }
        layer.fill(dots, with: .color(.black.opacity(0.36)))
        func sample(_ i: Int) -> CGFloat {
            abs(sin(CGFloat(i) * 413.72 + 11.3) * 317.331).truncatingRemainder(dividingBy: 1)
        }
        for i in 0..<128 {
            let x = sample(i) * 720
            let y = i.isMultiple(of: 2) ? bottom : top
            let reach = 0.045 + 0.57 * pow(sample(i * 7 + 3), 3)
            let ray = polygon([(x, y), (x + (360 - x) * reach, y + (middle - y) * reach),
                               (x + 1 + 6 * sample(i + 153), y)])
            let color: Color = i % 5 == 1 ? .white : .black
            layer.fill(ray, with: .color(color.opacity(0.12 + 0.53 * sample(i + 102))))
        }
        let split = Path { $0.addLines([CGPoint(x: 435, y: top), CGPoint(x: 285, y: bottom)]) }
        layer.stroke(split, with: .color(.ink), lineWidth: 24)
        layer.stroke(split, with: .color(.lime), lineWidth: 7)
        layer.translateBy(x: 360, y: middle)
        layer.concatenate(CGAffineTransform(a: 0.94, b: 0, c: -0.30, d: 1, tx: 0, ty: 0))
        for (x, width) in [(-101, 6), (-89, 178), (95, 6)] {
            layer.fill(Path(CGRect(x: x, y: -57, width: width, height: 114)), with: .color(.lime))
        }
        label("VS", in: layer, at: (0, 0), size: 109, width: 153, color: .ink)
    }

    private func player(_ login: String, total: Int, right: Bool, in context: GraphicsContext) {
        let x: CGFloat = right ? 532 : 188
        let y = bottom - 12
        var plate = context
        plate.translateBy(x: x, y: y)
        plate.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.25, d: 1, tx: 0, ty: 0))
        plate.fill(Path(CGRect(x: -126, y: -29, width: 252, height: 58)), with: .color(.lime))
        for i in 0..<3 {
            let offset = right ? -138 - i * 10 : 132 + i * 10
            plate.fill(Path(CGRect(x: offset, y: -29, width: 6 - i, height: 58)), with: .color(.lime))
        }
        label("@" + login, in: context, at: (x, y), size: 36, width: 230, color: .ink)
        let large = max(faceOff.yourTotal, faceOff.theirTotal) >= 1000
        let size: CGFloat = story ? 217 : 208
        label(faceOff.formatted(total), in: context, at: (x, (story ? 992 : 541) - (large ? 10 : 0)),
              size: large ? size * 0.73 : size, width: 299, color: .lime,
              compression: large ? 0.66 : 0.70, slant: -0.16)
    }

    private func drawDate(in context: GraphicsContext) {
        let y: CGFloat = story ? 1156 : 665
        label(faceOff.rangeText, in: context, at: (360, y), size: 24, width: 240, color: .white)
        let gap: CGFloat = faceOff.window == .daily ? 75 : 136
        for direction: CGFloat in [-1, 1] {
            var side = context
            side.translateBy(x: 360, y: y)
            side.scaleBy(x: direction, y: 1)
            side.fill(Path(CGRect(x: gap, y: -1.5, width: 292 - gap, height: 3)), with: .color(.lime))
            for x in [270, 280, 290] {
                side.fill(polygon([(CGFloat(x), -9), (CGFloat(x + 6), -9), (CGFloat(x), 9),
                                   (CGFloat(x - 6), 9)]), with: .color(.lime))
            }
        }
    }
}

// MARK: - Rendering

extension FaceOffCard {
    func file() throws -> URL {
        try ShareImageRenderer.file(self, folder: "faceoff-share", name: faceOff.fileName(format))
    }
}

/// Scale the same card that will be exported into the space above the controls.
private struct FaceOffSharePreview: View {
    let card: FaceOffCard

    var body: some View {
        GeometryReader { proxy in
            let canvas = card.format.canvas
            let scale = min(proxy.size.width / canvas.width, proxy.size.height / canvas.height)
            card
                .scaleEffect(scale)
                .frame(width: canvas.width * scale, height: canvas.height * scale)
                .clipShape(.rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.hairline, lineWidth: 1) }
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Face-off, \(card.format.title.lowercased()) image. \(card.faceOff.accessibilityLabel)")
    }
}

// MARK: - Sheet

/// What Share opens: the image, who you're up against (from the view you came from, changeable to
/// anyone on your board), the Window and the shape, and Share.
struct FaceOffShareSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var friend: String
    @State private var window: ContributionWindow
    @State private var format: BoardShareFormat
    @State private var sharing: SharedFile?
    @Environment(\.loadsGitHubAvatars) private var loadsGitHubAvatars
    @State private var portraits: [String: UIImage] = [:]

    // Only the two people in the poster need larger images. Keep the 90 px Live rank cache intact.
    private func loadPortrait(for login: String) async {
        guard loadsGitHubAvatars, portraits[login] == nil,
              let name = UsernameNormalization.normalize(login),
              let url = URL(string: "https://github.com/\(name).png?size=810"),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = UIImage(data: data), !Task.isCancelled else { return }
        portraits[login] = image
    }

    init(friend: String, window: ContributionWindow, format: BoardShareFormat = .square) {
        _friend = State(initialValue: friend)
        _window = State(initialValue: window)
        _format = State(initialValue: format)
    }

    private struct SharedFile: Identifiable {
        let url: URL
        var id: URL { url }
    }

    private var faceOff: FaceOff? { model.faceOff(with: friend, window: window) }

    var body: some View {
        let card = faceOff.map {
            FaceOffCard(faceOff: $0, format: format, savedAvatars: model.savedAvatars, portraits: portraits)
        }
        NavigationStack {
            VStack(spacing: 14) {
                Group {
                    if let card {
                        FaceOffSharePreview(card: card)
                    } else {
                        // Their calendar hasn't loaded: nothing to compare yet.
                        Text("\(friend)’s contributions are still loading.")
                            .font(.subheadline)
                            .foregroundStyle(Color.soft)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .task(id: faceOff?.you) {
                    if let faceOff { await loadPortrait(for: faceOff.you) }
                }
                .task(id: friend) {
                    portraits = portraits.filter { $0.key == faceOff?.you || $0.key == friend }
                    await loadPortrait(for: friend)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                compareRow
                    .padding(.horizontal, 24)

                Picker("Window", selection: $window) {
                    ForEach(ContributionWindow.allCases) { window in
                        Text(window.shortTitle).tag(window)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                Picker("Format", selection: $format) {
                    ForEach(BoardShareFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                Button {
                    guard let card else { return }
                    sharing = (try? card.file()).map(SharedFile.init)
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LimeButtonStyle())
                .disabled(faceOff == nil)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
            .inkScreen()
            .navigationTitle("Share face-off")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // The image alone: no title or caption rides along into the post or message.
        .sheet(item: $sharing) { file in
            ShareActivity(items: [file.url])
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }

    /// Who you're up against, and a menu of everyone else on your board.
    private var compareRow: some View {
        Menu {
            Picker("Compare with", selection: $friend) {
                ForEach(model.faceOffPeople, id: \.self) { login in
                    Text(login).tag(login)
                }
            }
        } label: {
            HStack(spacing: 10) {
                Text("Compare with")
                    .foregroundStyle(Color.soft)
                Spacer(minLength: 8)
                AvatarView(username: friend, size: 24)
                Text(friend)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.soft)
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 12))
        }
        .accessibilityLabel("Compare with")
        .accessibilityValue(friend)
    }
}

// MARK: - Button

/// Share, in the bar of someone else's person view, on the right with the other bar buttons as
/// Share board's is: opens the face-off sheet on the Board's current Window.
struct FaceOffShareButton: View {
    @Environment(AppModel.self) private var model
    @Environment(StandingsStore.self) private var store
    let person: PersonSummary
    @State private var sharing: FaceOffRequest?

    var body: some View {
        if !person.isYou {
            Button("Share face-off", systemImage: "square.and.arrow.up") {
                sharing = FaceOffRequest(friend: person.login, window: store.selectedWindow)
            }
            // Until both calendars have loaded there's nothing to compare.
            .disabled(model.faceOff(with: person.login, window: store.selectedWindow) == nil)
            .tint(.lime)
            .accessibilityHint("Shares a picture of you and \(person.login) side by side")
            .sheet(item: $sharing) { request in
                FaceOffShareSheet(friend: request.friend, window: request.window, format: request.format)
            }
            #if DEBUG
            .task {
                // After the push settles and the calendars load, so the sheet has a screen to present from.
                guard ScreenshotFixture.opensFaceOff else { return }
                try? await Task.sleep(for: .seconds(4))
                sharing = FaceOffRequest(friend: person.login, window: store.selectedWindow,
                                         format: ScreenshotFixture.faceOffFormat)
            }
            #endif
        }
    }
}

private struct FaceOffRequest: Identifiable {
    let id = UUID()
    let friend: String
    let window: ContributionWindow
    var format: BoardShareFormat = .square
}
