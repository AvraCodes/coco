import SwiftUI

/// Coco's moods, ordered by how serious the moment is. Only eyes, brows and mouth change; the head never does.
enum Mood: String, CaseIterable, Sendable {
    case sleeping, idle, happy, thinking, alert, guarding

    var accessibilityLabel: String {
        switch self {
        case .sleeping: "Coco is asleep. All quiet."
        case .idle: "Coco is awake. Nothing to worry about."
        case .happy: "Coco is happy. All clear."
        case .thinking: "Coco is checking a message."
        case .alert: "Coco is suspicious of a message."
        case .guarding: "Coco is on guard: likely scam."
        }
    }
}

/// Coco in an emoji-style drawing (72-unit grid, 2-unit black outline, flat fills), with mood layers on top.
/// `monochrome` draws the side-profile menu-bar glyph instead; it has no moods.
struct CocoPet: View {
    var mood: Mood
    var monochrome = false
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blink = false
    @State private var breathe = false
    @State private var shake = false

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 72
            Group {
                if monochrome { CocoGlyph() } else { face(s) }
            }
            .rotationEffect(.degrees(shake ? 3 : 0), anchor: .bottom)
            .scaleEffect(x: 1, y: breathe && mood == .sleeping ? 1.02 : 1, anchor: .bottom)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(animated && !reduceMotion ? Theme.spring : nil, value: mood)
        .accessibilityElement()
        .accessibilityLabel(mood.accessibilityLabel)
        .task(id: mood) { await life() }
    }

    private func face(_ s: CGFloat) -> some View {
        let line = StrokeStyle(lineWidth: 2 * s, lineCap: .round, lineJoin: .round)
        let look = Face.look(mood)
        return ZStack {
            // Colour layer
            Art(Face.head).fill(Theme.coat)
            ForEach(Face.tan, id: \.self) { Art($0).fill(Theme.tan) }
            Art(Face.brow, transform: Face.browTransform(mood, left: true)).fill(Theme.tan)
            Art(Face.brow, transform: Face.browTransform(mood, left: false)).fill(Theme.tan)
            // Line layer
            Art(Face.head).stroke(.black, style: line)
            Art(Face.nose).fill(.black)
            Art(Face.philtrum).stroke(.black, style: line)
            if mood == .happy {
                Art(Face.tongue).fill(Theme.tongue)
                Art(Face.tongue).stroke(.black, style: line)
            }
            Art([.idle, .happy, .sleeping].contains(mood) ? Face.smile : Face.flat).stroke(.black, style: line)
            if mood == .guarding {
                Art(Face.sternBrows).stroke(.black, style: line)
            }
            Group {
                if let arcs = Face.closedEyes(mood) {
                    Art(arcs).stroke(.black, style: line)
                } else {
                    Art(Face.dots).fill(.black)
                        .offset(x: look.width * s, y: look.height * s)
                }
            }
            .scaleEffect(x: 1, y: blink ? 0.1 : 1, anchor: UnitPoint(x: 0.5, y: 32.2 / 72))
        }
    }

    // MARK: Life

    /// Blinking, breathing, one shake on a scam. Nothing animates in the menu bar.
    private func life() async {
        guard animated, !monochrome, !reduceMotion else { return }
        if mood == .guarding {
            for _ in 0 ..< 4 {
                withAnimation(.easeInOut(duration: 0.05)) { shake.toggle() }
                try? await Task.sleep(for: .milliseconds(60))
            }
            shake = false
        }
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: mood == .sleeping ? 2.2 : 0.6)) { breathe.toggle() }
            if [.idle, .alert, .thinking].contains(mood), Int.random(in: 0 ..< 3) == 0 {
                withAnimation(.easeIn(duration: 0.06)) { blink = true }
                try? await Task.sleep(for: .milliseconds(100))
                withAnimation(.easeOut(duration: 0.1)) { blink = false }
            }
            try? await Task.sleep(for: .seconds(mood == .sleeping ? 2.2 : 1.6))
        }
    }
}

// swiftlint:disable line_length

/// Menu-bar glyph: doberman head in side profile with a collar, eye cut out. Reads as a dog at 16–18 pt.
struct CocoGlyph: View {
    private static let box = CGRect(x: 26, y: 20, width: 200, height: 212)
    private static let head = "M155 28C157 24.6667 159 25.3333 161 30L181 93C193 103.667 199.667 116.667 201 132L198 156C197.333 166 200.333 178 207 192L213 204L127 182L123 170L101 181C96.3334 183 90.6667 183 84 181L42 170C37.3334 168.667 34.3334 165.333 33 160L31 150C30.3334 146.667 32 144.333 36 143L91 132L111 111C119 103.667 128.333 99.3333 139 98L155 28ZM113 124L133 120L126 133L115 132L113 124Z"
    private static let collar = "M128 193L217 216L221 228H112C119.333 218 124.667 206.333 128 193Z"

    var body: some View {
        ZStack {
            Art(Self.head, box: Self.box).fill(.black, style: FillStyle(eoFill: true))
            Art(Self.collar, box: Self.box).fill(.black)
        }
    }
}

// MARK: Drawing

private enum Face {
    static let head = "M30.5 19.4 Q36 17.6 41.5 19.4 L51.6 5.6 Q53.6 3.8 53.6 6.4 L50.4 27 C54 35 52.4 44 45.6 50 L42.4 57 Q36 62.4 29.6 57 L26.4 50 C19.6 44 18 35 21.6 27 L18.4 6.4 Q18.4 3.8 20.4 5.6 Z"
    static let tan = [
        "M21.6 23.6 L20.4 9.6 L28.6 20 Q24.6 21 21.6 23.6 Z",
        "M50.4 23.6 L51.6 9.6 L43.4 20 Q47.4 21 50.4 23.6 Z",
        "M27.5 41 C30 38.5 33.5 39 36 42 C38.5 39 42 38.5 44.5 41 C44.5 45 43.5 48 42.6 51 L42 57 Q36 62 30 57 L29.4 51 C28.5 48 27.5 45 27.5 41 Z"
    ]
    static let nose = "M32.6 43.6 H39.4 Q40.6 43.6 40 44.7 L37.3 47.3 Q36 48.4 34.7 47.3 L32 44.7 Q31.4 43.6 32.6 43.6 Z"
    static let philtrum = "M36 48 V50.4"
    static let smile = "M31.5 49.8 Q33.8 52.8 36 50.4 Q38.2 52.8 40.5 49.8"
    static let flat = "M32.5 51 Q36 50 39.5 51"
    static let tongue = "M33.7 51.6 V55 Q36 58.6 38.3 55 V51.6"
    static let sternBrows = "M26.6 27.8 L32.6 30.2 M45.4 27.8 L39.4 30.2"
    /// Ellipse rx 2.4, ry 1.6 at the origin; placed per side by `browTransform`.
    static let brow = "M-2.4 0 C-2.4 -0.88 -1.33 -1.6 0 -1.6 C1.33 -1.6 2.4 -0.88 2.4 0 C2.4 0.88 1.33 1.6 0 1.6 C-1.33 1.6 -2.4 0.88 -2.4 0 Z"
    static let dots = "M28.2 32.2 C28.2 31.1 29.1 30.2 30.2 30.2 C31.3 30.2 32.2 31.1 32.2 32.2 C32.2 33.3 31.3 34.2 30.2 34.2 C29.1 34.2 28.2 33.3 28.2 32.2 Z M39.8 32.2 C39.8 31.1 40.7 30.2 41.8 30.2 C42.9 30.2 43.8 31.1 43.8 32.2 C43.8 33.3 42.9 34.2 41.8 34.2 C40.7 34.2 39.8 33.3 39.8 32.2 Z"

    // swiftlint:enable line_length

    static func closedEyes(_ mood: Mood) -> String? {
        switch mood {
        case .sleeping: "M28 32 Q30.2 34.2 32.4 32 M39.6 32 Q41.8 34.2 44 32"
        case .happy: "M28 33.4 Q30.2 30.4 32.4 33.4 M39.6 33.4 Q41.8 30.4 44 33.4"
        default: nil
        }
    }

    static func look(_ mood: Mood) -> CGSize {
        switch mood {
        case .thinking: CGSize(width: 0.8, height: -0.9)
        case .alert: CGSize(width: 1.3, height: 0.2)
        case .guarding: CGSize(width: 0, height: 0.6)
        default: .zero
        }
    }

    static func browTransform(_ mood: Mood, left: Bool) -> CGAffineTransform {
        var dy: CGFloat = 0
        var angle: CGFloat = 0
        switch mood {
        case .thinking: dy = left ? 0 : -2.4
        case .alert: dy = left ? 0.8 : -2.6
        case .guarding: angle = left ? 20 : -20
        default: break
        }
        return CGAffineTransform(translationX: left ? 29.2 : 42.8, y: 27.2 + dy).rotated(by: angle * .pi / 180)
    }
}

/// An SVG path (absolute M L H V C Q Z only) drawn from a square-fitted `box` of its own coordinate space.
struct Art: Shape {
    let d: String
    var box = CGRect(x: 0, y: 0, width: 72, height: 72)
    var transform: CGAffineTransform = .identity

    init(_ d: String, box: CGRect = CGRect(x: 0, y: 0, width: 72, height: 72), transform: CGAffineTransform = .identity) {
        self.d = d
        self.box = box
        self.transform = transform
    }

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / max(box.width, box.height)
        let fit = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: s, y: s)
            .translatedBy(x: -box.midX, y: -box.midY)
        return Self.parse(d).applying(transform.concatenating(fit))
    }

    static func parse(_ d: String) -> Path {
        var p = Path()
        var nums: [CGFloat] = []
        var cmd: Character = "M"
        var cur = CGPoint.zero
        func pt(_ i: Int) -> CGPoint { CGPoint(x: nums[i], y: nums[i + 1]) }
        func flush() {
            var i = 0
            repeat {
                switch cmd {
                case "M" where nums.count >= i + 2: cur = pt(i); p.move(to: cur); i += 2; cmd = "L"
                case "L" where nums.count >= i + 2: cur = pt(i); p.addLine(to: cur); i += 2
                case "H" where nums.count >= i + 1: cur.x = nums[i]; p.addLine(to: cur); i += 1
                case "V" where nums.count >= i + 1: cur.y = nums[i]; p.addLine(to: cur); i += 1
                case "Q" where nums.count >= i + 4: cur = pt(i + 2); p.addQuadCurve(to: cur, control: pt(i)); i += 4
                case "C" where nums.count >= i + 6:
                    cur = pt(i + 4); p.addCurve(to: cur, control1: pt(i), control2: pt(i + 2)); i += 6
                case "Z": p.closeSubpath(); i = nums.count
                default: i = nums.count
                }
            } while i < nums.count
            nums.removeAll()
        }
        var token = ""
        func endToken() {
            if let v = Double(token) { nums.append(CGFloat(v)) }
            token = ""
        }
        for ch in d {
            if "MLHVCQZ".contains(ch) {
                endToken(); flush(); cmd = ch
            } else if ch == " " || ch == "," {
                endToken()
            } else if ch == "-", !token.isEmpty {
                endToken(); token = "-"
            } else {
                token.append(ch)
            }
        }
        endToken(); flush()
        return p
    }
}

#Preview("Moods") {
    HStack(spacing: 18) {
        ForEach(Mood.allCases, id: \.self) { m in
            VStack {
                CocoPet(mood: m).frame(width: 96, height: 96)
                Text(m.rawValue).font(.caption)
            }
        }
        CocoGlyph().frame(width: 18, height: 18)
    }
    .padding(24)
}
