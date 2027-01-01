import SwiftUI
import ImageIO

/// Where the story draws: a 384 × 683 design, scaled to fit the room under the controls and
/// centered, with each scene's background running to the screen's edges.
struct YearStage: Equatable {
    static let design = CGSize(width: 384, height: 682.67)

    /// The whole screen, window or image.
    let size: CGSize
    /// One design point.
    let unit: CGFloat
    /// The design's top left corner.
    let origin: CGPoint

    /// `top` and `bottom` are kept clear of the design: the island, the controls, the Home indicator.
    init(size: CGSize, top: CGFloat = 0, bottom: CGFloat = 0) {
        let room = CGSize(width: size.width, height: max(1, size.height - top - bottom))
        let unit = min(room.width / Self.design.width, room.height / Self.design.height)
        self.size = size
        self.unit = unit
        origin = CGPoint(x: (size.width - Self.design.width * unit) / 2,
                         y: top + max(0, room.height - Self.design.height * unit) / 2)
    }

    /// The screen's edges in design points.
    var top: CGFloat { -origin.y / unit }
    var bottom: CGFloat { (size.height - origin.y) / unit }
    var left: CGFloat { -origin.x / unit }
    var right: CGFloat { (size.width - origin.x) / unit }
    var bounds: CGRect { CGRect(x: left, y: top, width: right - left, height: bottom - top) }

    func display(_ size: CGFloat) -> Font { CommittedType.display(size * unit, relativeTo: .largeTitle) }
    func text(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size * unit, weight: weight) }
    func label(_ size: CGFloat = 12) -> Font { .system(size: size * unit, weight: .medium, design: .monospaced) }
}

// MARK: - Placing things

extension View {
    /// At (`x`, `y`) in the design, from its top left.
    func at(_ x: CGFloat, _ y: CGFloat, _ stage: YearStage) -> some View {
        offset(x: x * stage.unit, y: y * stage.unit)
    }

    /// Sharpens into place at `time`, as the film's words do.
    func arrives(_ time: Double, at start: Double, over length: Double = 0.18, blur: CGFloat = 7) -> some View {
        let p = Ease.part(time, start, start + length)
        return opacity(p).blur(radius: p > 0 && p < 1 ? blur * (1 - p) : 0)
    }

    /// Blurs away at `time`.
    func leaves(_ time: Double, at start: Double) -> some View {
        let p = Ease.part(time, start, start + 0.17)
        return opacity(1 - p).blur(radius: p > 0 && p < 1 ? 8 * p : 0)
    }

    /// A scene that slides up over the last one and is later pushed off the top.
    func slides(_ time: Double, in start: Double?, out end: Double?, stage: YearStage) -> some View {
        let entering = start.map { 1 - Ease.slide(Ease.part(time, $0, $0 + 0.6)) } ?? 0
        let leaving = end.map { Ease.slide(Ease.part(time, $0, $0 + 0.6)) } ?? 0
        return offset(y: (entering - leaving) * stage.size.height)
    }
}

/// A headline, one line under another as the film sets them. A line too long for the design shrinks
/// on its own.
struct YearHeadline: View {
    struct Line {
        var text: String
        var lime = false
        /// A second part, in the other color.
        var tail = ""
    }

    let stage: YearStage
    let lines: [Line]
    let size: CGFloat
    var color: Color = .white
    var accent: Color = .lime
    var width: CGFloat = 338
    /// Seconds into the scene, and when the first line arrives. nil: already there.
    var time: Double?
    var start: Double = 0
    var stagger: Double = 0.1

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines.indices, id: \.self) { index in
                let line = lines[index]
                Text("\(Text(line.text).foregroundStyle(line.lime ? accent : color))\(Text(line.tail).foregroundStyle(line.lime ? color : accent))")
                    .font(stage.display(size))
                    .tracking(-size * stage.unit * 0.03)
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .frame(width: width * stage.unit, height: size * 0.94 * stage.unit, alignment: .leading)
                    .arrives(time ?? 100, at: start + Double(index) * stagger)
            }
        }
    }
}

/// The two labels over a rule at the top of a scene: "Uptime … 2026".
struct YearMeta: View {
    let stage: YearStage
    let leading: String
    let trailing: String
    var onLime = false

    var body: some View {
        VStack(spacing: 11 * stage.unit) {
            HStack {
                Text(leading)
                Spacer(minLength: 8)
                Text(trailing)
            }
            .font(stage.label())
            .tracking(0.4 * stage.unit)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(onLime ? Color.onLime : .muted)
            Rectangle()
                .fill(onLime ? Color.ink.opacity(0.24) : .white.opacity(0.15))
                .frame(height: max(1, stage.unit))
        }
        .frame(width: 336 * stage.unit)
    }
}

/// Committed's trophy and name, with a label opposite.
struct YearBrand: View {
    let stage: YearStage
    let trailing: String
    var trophyOpacity: Double = 1

    var body: some View {
        HStack(spacing: 8 * stage.unit) {
            TrophyGlyph().fill(Color.lime)
                .frame(width: 20 * stage.unit, height: 20 * stage.unit)
                .opacity(trophyOpacity)
            Text("Committed")
                .font(stage.text(18, .bold))
                .tracking(-0.5 * stage.unit)
                .foregroundStyle(.white)
            Spacer(minLength: 8)
            Text(trailing)
                .font(stage.label())
                .tracking(0.4 * stage.unit)
                .textCase(.uppercase)
                .foregroundStyle(Color.muted)
        }
        .lineLimit(1)
        .frame(width: 336 * stage.unit, height: 22 * stage.unit)
    }
}

/// A flame with the repo's contribution square cut out of it: streaks.
struct YearFlame: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 16
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 8) * scale, y: rect.midY + (y - 8) * scale)
        }
        var path = Path()
        path.move(to: point(8, 15.6))
        path.addCurve(to: point(2.3, 10.2), control1: point(4.6, 15.6), control2: point(2.3, 13.2))
        path.addCurve(to: point(4.2, 5.8), control1: point(2.3, 8.4), control2: point(3.1, 6.9))
        path.addCurve(to: point(5.8, 8.4), control1: point(4.4, 7.2), control2: point(5, 8))
        path.addCurve(to: point(9, 0.4), control1: point(5.6, 5.4), control2: point(7, 2.6))
        path.addCurve(to: point(13.7, 10.2), control1: point(11.8, 2.8), control2: point(13.7, 6.2))
        path.addCurve(to: point(8, 15.6), control1: point(13.7, 13.2), control2: point(11.4, 15.6))
        path.closeSubpath()
        path.addRect(CGRect(origin: point(5.9, 9.7), size: CGSize(width: 4.2 * scale, height: 4.2 * scale)))
        return path
    }
}

// MARK: - Squares

/// The year as twelve small months, four across: where each day's square sits in the design.
enum YearGrid {
    static let columnWidth: CGFloat = (336 - 42) / 4
    static let pitch: CGFloat = columnWidth / 7 + 0.28
    static let cell: CGFloat = pitch - 1.75
    static let top: CGFloat = 252
    static let monthHeight: CGFloat = 94

    static func origin(ofMonth month: Int) -> CGPoint {
        CGPoint(x: 24 + CGFloat(month % 4) * (columnWidth + 14), y: top + CGFloat(month / 4) * monthHeight)
    }

    static func position(of day: Int, in calendar: CalendarYear) -> CGPoint {
        let month = calendar.month(of: day)
        let first = calendar.monthStarts[month]
        let cell = day - first + calendar.weekday(of: first)
        let origin = origin(ofMonth: month)
        return CGPoint(x: origin.x + CGFloat(cell % 7) * pitch, y: origin.y + CGFloat(cell / 7) * pitch)
    }
}

extension GraphicsContext {
    /// Design coordinates from here on.
    mutating func enter(_ stage: YearStage) {
        translateBy(x: stage.origin.x, y: stage.origin.y)
        scaleBy(x: stage.unit, y: stage.unit)
    }

    mutating func square(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: Color, opacity amount: Double = 1) {
        guard amount > 0, size > 0 else { return }
        opacity = amount
        fill(Path(roundedRect: CGRect(x: x, y: y, width: size, height: size), cornerRadius: size * 0.17), with: .color(color))
    }
}

// MARK: - Faces

/// Everyone's avatar, loaded before the story opens: a frame that's drawn from a clock, and an
/// image that's about to be shared, can't wait for the network.
struct YearFaces {
    var images: [String: CGImage] = [:]

    /// Larger than any face the story or its images draw.
    private static let pixels = 320

    /// The saved copies, then the full-size ones when the network allows. `update` hears of each.
    @MainActor
    static func load(_ logins: [String], saved: AvatarCache?, fromGitHub: Bool, update: (YearFaces) -> Void) async {
        var faces = YearFaces()
        for login in logins {
            if let url = saved?.fileURL(for: login), let data = try? Data(contentsOf: url) { faces.images[login] = image(data) }
        }
        update(faces)
        guard fromGitHub else { return }
        await withTaskGroup(of: (String, Data?).self) { group in
            for login in logins {
                guard let name = UsernameNormalization.normalize(login),
                      let url = URL(string: "https://github.com/\(name).png?size=\(pixels)") else { continue }
                group.addTask {
                    let request = URLRequest(url: url, timeoutInterval: 8)
                    guard let (data, response) = try? await URLSession.shared.data(for: request),
                          (response as? HTTPURLResponse)?.statusCode == 200 else { return (login, nil) }
                    return (login, data)
                }
            }
            for await (login, data) in group {
                guard let data, let image = image(data) else { continue }
                faces.images[login] = image
                update(faces)
            }
        }
    }

    private static func image(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }
}

extension EnvironmentValues {
    @Entry var yearFaces = YearFaces()
}

/// A face in the story: the loaded avatar, or initials.
struct YearFace: View {
    @Environment(\.yearFaces) private var faces
    let login: String
    let size: CGFloat

    var body: some View {
        Group {
            if let image = faces.images[login] {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                InitialsCircle(username: login, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

extension YearInReview {
    /// Whose faces the story shows: you, the winners, your closest rival, and a few more for the
    /// draw.
    var faces: [String] {
        var logins = [login] + awards.map(\.winner) + [race?.rival].compactMap { $0 } + draw
        var seen: Set<String> = []
        logins.removeAll { !seen.insert($0).inserted }
        return logins
    }

    /// The faces the award's draw runs through, ending on its winner: up to six people.
    var draw: [String] {
        var logins = Array(contenders.prefix(6))
        if let winner = featuredAward?.winner, !logins.contains(winner) { logins[logins.count - 1] = winner }
        return logins
    }
}
