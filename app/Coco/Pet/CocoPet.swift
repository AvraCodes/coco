import SwiftUI

/// Coco's moods, ordered by how serious the moment is. Only brows, eyes and tongue change; the head never does.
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

/// Coco, drawn from one master vector head (512 space, made in Figma). Mood layers sit on top of it.
/// `monochrome` renders a template silhouette for the menu bar, with eyes and ear interiors knocked out.
struct CocoPet: View {
    var mood: Mood
    var monochrome = false
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var blink = false
    @State private var breathe = false
    @State private var shake = false

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / Art.box
            ZStack {
                if monochrome { silhouette(s) } else { portrait(s) }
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

    // MARK: Layers

    private func portrait(_ s: CGFloat) -> some View {
        ZStack {
            Art(Head.skull).fill(Theme.coat)
            if scheme == .dark {
                // Black coat vanishes on dark surfaces; a faint rim keeps the silhouette.
                Art(Head.skull).stroke(Color.white.opacity(0.18), lineWidth: max(1, 5 * s))
            }
            ForEach(Head.tan, id: \.self) { Art($0).fill(Theme.tan) }
            ForEach(Head.tanMirrored, id: \.self) { d in
                Art(d).fill(Theme.tan)
                Art(d, mirror: true).fill(Theme.tan)
            }
            ForEach(Head.coatDetails, id: \.self) { Art($0).fill(Theme.coat) }
            brows
            eyes(s)
            if mood == .happy {
                Art(Face.tongue).fill(Theme.tongue)
                    .transition(.scale(scale: 0.3, anchor: UnitPoint(x: 0.5, y: 0.86)).combined(with: .opacity))
            }
        }
    }

    private func silhouette(_ s: CGFloat) -> some View {
        ZStack {
            Art(Head.skull).fill(.black)
            Group {
                ForEach(Head.earInterior, id: \.self) { d in
                    Art(d).fill(.black)
                    Art(d, mirror: true).fill(.black)
                }
                eyeShapes(monochromeStroke: 34, s: s)
            }
            .blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    private var brows: some View {
        let (l, r) = Face.brows(mood)
        return ZStack {
            Art(l.d, dy: l.dy).fill(Theme.tan).scaleEffect(1.3, anchor: Face.browAnchor(mirror: false))
            Art(r.d, mirror: true, dy: r.dy).fill(Theme.tan).scaleEffect(1.3, anchor: Face.browAnchor(mirror: true))
        }
    }

    private func eyes(_ s: CGFloat) -> some View {
        eyeShapes(monochromeStroke: nil, s: s)
            .scaleEffect(x: 1, y: blink ? 0.08 : 1, anchor: Face.eyeLine)
    }

    @ViewBuilder
    private func eyeShapes(monochromeStroke: CGFloat?, s: CGFloat = 1) -> some View {
        let ink = monochromeStroke == nil ? Theme.eyeWhite : .black
        switch Face.eyes(mood) {
        case let .open(lid, look, pupil):
            if monochromeStroke != nil {
                // Template: round eye cut-outs, the only eye that survives at 18 pt.
                ForEach([false, true], id: \.self) { m in
                    Circle().fill(ink)
                        .frame(width: 32 * s, height: 32 * s)
                        .position(Face.point(pupil.c, mirror: m, s: s))
                        .scaleEffect(eyeScale(monochromeStroke), anchor: Face.eyeAnchor(mirror: m))
                }
            } else {
                ForEach([false, true], id: \.self) { m in
                    ZStack {
                        Art(lid, mirror: m).fill(ink)
                        if monochromeStroke == nil {
                            let dx = (m ? -look.width : look.width) * s
                            Circle().fill(Theme.coat)
                                .frame(width: pupil.r * 2 * s, height: pupil.r * 2 * s)
                                .position(Face.point(pupil.c, mirror: m, s: s))
                                .offset(x: dx, y: look.height * s)
                            Circle().fill(Theme.eyeWhite)
                                .frame(width: 6.4 * s, height: 6.4 * s)
                                .position(Face.point(CGPoint(x: pupil.c.x + 4, y: pupil.c.y - 5), mirror: m, s: s))
                                .offset(x: dx, y: look.height * s)
                        }
                    }
                    .clipShape(Art(lid, mirror: m))
                    .scaleEffect(eyeScale(monochromeStroke), anchor: Face.eyeAnchor(mirror: m))
                }
            }
        case let .closed(arc):
            let w = (monochromeStroke ?? 8) * (monochromeStroke == nil ? 1 : 0.5)
            ForEach([false, true], id: \.self) { m in
                Art(arc, mirror: m).stroke(ink, style: StrokeStyle(lineWidth: w * s, lineCap: .round))
                    .scaleEffect(eyeScale(monochromeStroke), anchor: Face.eyeAnchor(mirror: m))
            }
        }
    }

    /// The master's realistic eyes are too small to act; mascots read through the eyes. The template needs even more.
    private func eyeScale(_ monochromeStroke: CGFloat?) -> CGFloat { monochromeStroke == nil ? 1.45 : 1.9 }

    // MARK: Life

    /// Blinking, breathing, a glance while thinking, one shake on a scam. Nothing animates in the menu bar.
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

// MARK: Art

// swiftlint:disable line_length
/// Master head paths, exported from the Figma file "Coco mascot". Left-side parts mirror for the right.
private enum Head {
    static let skull = "M256 151C233 151 212 156 193 169L135 48C132 42 126 43 125 50L111 202C109 221 115 241 126 257L143 287C148 325 168 356 190 383L211 425C221 447 238 461 256 465C274 461 291 447 301 425L322 383C344 356 364 325 369 287L386 257C397 241 403 221 401 202L387 50C386 43 380 42 377 48L319 169C300 156 279 151 256 151Z"
    static let earInterior = ["M139 91L174 177L137 215C131 202 132 185 133 169L139 91Z"]
    static let tanMirrored = earInterior +
        ["M154 285C165 292 179 296 194 294C195 315 203 337 214 355L225 387C205 377 185 357 173 336C164 321 158 303 154 285Z"]
    static let tan = [
        "M227 318C230 341 228 358 217 379C213 387 214 397 220 404C229 414 244 416 256 409C268 416 283 414 292 404C298 397 299 387 295 379C284 358 282 341 285 318C274 330 267 351 256 363C245 351 238 330 227 318Z",
        "M237 427C249 430 263 430 275 427C270 437 263 443 256 445C249 443 242 437 237 427Z"
    ]
    static let coatDetails = [
        "M233 377C243 373 269 373 279 377C282 379 282 384 279 388L265 400C260 404 252 404 247 400L233 388C230 384 230 379 233 377Z",
        "M252 395H260V412H252V395Z"
    ]
}

// swiftlint:enable line_length

/// The expressive layer, left side in head coordinates. The right side is the mirror unless a mood is asymmetric.
private enum Face {
    enum Eyes {
        case open(lid: String, look: CGSize, pupil: (c: CGPoint, r: CGFloat))
        case closed(arc: String)
    }

    struct Brow {
        var d: String
        var dy: CGFloat = 0
    }

    static let eyeLine = UnitPoint(x: 0.5, y: (255 - Art.origin.y) / Art.box)

    static func eyeAnchor(mirror: Bool) -> UnitPoint { anchor(CGPoint(x: 192, y: 250), mirror: mirror) }
    static func browAnchor(mirror: Bool) -> UnitPoint { anchor(CGPoint(x: 205, y: 232), mirror: mirror) }

    private static func anchor(_ p: CGPoint, mirror: Bool) -> UnitPoint {
        UnitPoint(x: ((mirror ? 512 - p.x : p.x) - Art.origin.x) / Art.box, y: (p.y - Art.origin.y) / Art.box)
    }

    private static let lidOpen = "M167 255C178 240 205 239 218 255C205 269 179 269 167 255Z"
    private static let lidWary = "M167 257C180 246 205 245 218 256C205 268 179 268 167 257Z"
    private static let lidStern = "M166 247C183 247 206 250 220 259C207 273 178 272 166 247Z"
    private static let browNeutral = "M174 225C178 216 188 212 199 215C208 217 215 223 218 231C203 228 188 227 174 230V225Z"
    private static let browStern = "M164 216C184 209 211 218 228 243C210 238 186 233 164 226Z"

    static let tongue = "M245 409H267V418C267 432 245 432 245 418Z"

    static func eyes(_ mood: Mood) -> Eyes {
        let centre = CGPoint(x: 193, y: 255)
        switch mood {
        case .sleeping: return .closed(arc: "M170 252C181 264 204 264 215 252")
        case .happy: return .closed(arc: "M170 259C180 244 205 244 215 259")
        case .idle: return .open(lid: lidOpen, look: .zero, pupil: (centre, 10.5))
        case .thinking: return .open(lid: lidOpen, look: CGSize(width: 5, height: -5), pupil: (centre, 10))
        case .alert: return .open(lid: lidWary, look: CGSize(width: 10, height: 1), pupil: (centre, 10))
        case .guarding: return .open(lid: lidStern, look: .zero, pupil: (CGPoint(x: 196, y: 259), 11))
        }
    }

    /// (left, right) brows. Right brow paths are authored on the left and mirrored.
    static func brows(_ mood: Mood) -> (Brow, Brow) {
        switch mood {
        case .sleeping: (Brow(d: browNeutral, dy: 4), Brow(d: browNeutral, dy: 4))
        case .idle, .happy: (Brow(d: browNeutral), Brow(d: browNeutral))
        case .thinking: (Brow(d: browNeutral), Brow(d: browNeutral, dy: -9))
        case .alert: (Brow(d: browNeutral, dy: 5), Brow(d: browNeutral, dy: -15))
        case .guarding: (Brow(d: browStern), Brow(d: browStern))
        }
    }

    static func point(_ p: CGPoint, mirror: Bool, s: CGFloat) -> CGPoint {
        let x = mirror ? 512 - p.x : p.x
        return CGPoint(x: (x - Art.origin.x) * s, y: (p.y - Art.origin.y) * s)
    }
}

/// An SVG path (absolute M L H V C Z only) drawn in the head's square crop, optionally mirrored about x = 256.
struct Art: Shape {
    static let origin = CGPoint(x: 32, y: 30)
    static let box: CGFloat = 448

    let d: String
    var mirror = false
    var dy: CGFloat = 0

    init(_ d: String, mirror: Bool = false, dy: CGFloat = 0) {
        self.d = d
        self.mirror = mirror
        self.dy = dy
    }

    var animatableData: CGFloat {
        get { dy }
        set { dy = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / Self.box
        var t = CGAffineTransform(translationX: rect.midX - Self.box * s / 2, y: rect.midY - Self.box * s / 2)
            .scaledBy(x: s, y: s)
            .translatedBy(x: -Self.origin.x, y: -Self.origin.y + dy)
        if mirror { t = t.translatedBy(x: 512, y: 0).scaledBy(x: -1, y: 1) }
        return Self.parse(d).applying(t)
    }

    static func parse(_ d: String) -> Path {
        var p = Path()
        var nums: [CGFloat] = []
        var cmd: Character = "M"
        var cur = CGPoint.zero
        func flush() {
            switch cmd {
            case "M" where nums.count >= 2: cur = CGPoint(x: nums[0], y: nums[1]); p.move(to: cur)
            case "L" where nums.count >= 2: cur = CGPoint(x: nums[0], y: nums[1]); p.addLine(to: cur)
            case "H" where nums.count >= 1: cur.x = nums[0]; p.addLine(to: cur)
            case "V" where nums.count >= 1: cur.y = nums[0]; p.addLine(to: cur)
            case "C" where nums.count >= 6:
                cur = CGPoint(x: nums[4], y: nums[5])
                p.addCurve(to: cur, control1: CGPoint(x: nums[0], y: nums[1]), control2: CGPoint(x: nums[2], y: nums[3]))
            case "Z": p.closeSubpath()
            default: break
            }
            nums.removeAll()
        }
        var token = ""
        func endToken() {
            if let v = Double(token) { nums.append(CGFloat(v)) }
            token = ""
        }
        for ch in d {
            if "MLHVCZ".contains(ch) {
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
                CocoPet(mood: m, monochrome: true, animated: false).frame(width: 18, height: 18)
                Text(m.rawValue).font(.caption)
            }
        }
    }
    .padding(24)
}
