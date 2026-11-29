import SwiftUI
import UIKit

/// Leonardo's notebooks: parchment, sepia ink, red chalk (sanguine). Light and dark (walnut) variants.
enum Theme {
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }

    // UIKit colors (canvas)
    static let uiPaper = dynamic(0xF2E6CC, 0x241F18)
    static let uiPaperShade = dynamic(0xE8D7B4, 0x1C1813)
    static let uiStain = dynamic(0xC9A46A, 0x000000)
    static let uiInk = dynamic(0x3A2817, 0xEADBBE)
    static let uiTemplate = dynamic(0xB49A74, 0x77684F)
    static let uiRule = dynamic(0x9C8466, 0x5E5141)
    static let uiMargin = dynamic(0xA6452A, 0xC0684A)
    static let uiAccent = dynamic(0xA6452A, 0xD27C5B)

    // SwiftUI colors
    static let paper = Color(uiPaper)
    static let paperShade = Color(uiPaperShade)
    static let uiCover = dynamic(0xE2CCA2, 0x2A241C)
    static let cover = Color(uiCover)
    static let ink = Color(uiInk)
    static let inkSoft = Color(dynamic(0x7A6248, 0xAD9C80))
    static let accent = Color(uiAccent)
    static let margin = Color(uiMargin)

    /// Palatino: a Renaissance-inspired serif.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        let bold = weight == .semibold || weight == .bold || weight == .heavy || weight == .black
        return .custom(bold ? "Palatino-Bold" : "Palatino-Roman", size: UIFont.preferredFont(forTextStyle: style.uiStyle).pointSize, relativeTo: style)
    }

    /// Aged parchment: base tone, a few soft stains (always the same) and darker edges.
    static func drawParchment(in ctx: CGContext, rect: CGRect, base: UIColor = uiPaper, traits: UITraitCollection) {
        let baseColor = base.resolvedColor(with: traits)
        let stain = uiStain.resolvedColor(with: traits)
        ctx.setFillColor(baseColor.cgColor)
        ctx.fill(rect)
        let space = CGColorSpaceCreateDeviceRGB()
        var rng = SeededGenerator(seed: 7)
        let maxR = max(rect.width, rect.height)
        for _ in 0..<7 {
            let c = CGPoint(x: rect.minX + CGFloat.random(in: 0...1, using: &rng) * rect.width,
                            y: rect.minY + CGFloat.random(in: 0...1, using: &rng) * rect.height)
            let r = maxR * CGFloat.random(in: 0.08...0.25, using: &rng)
            let colors = [stain.withAlphaComponent(0.10).cgColor, stain.withAlphaComponent(0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
            }
        }
        // Grain
        ctx.setFillColor(stain.withAlphaComponent(0.06).cgColor)
        for _ in 0..<Int(rect.width * rect.height / 700) {
            let x = rect.minX + CGFloat.random(in: 0..<rect.width, using: &rng)
            let y = rect.minY + CGFloat.random(in: 0..<rect.height, using: &rng)
            ctx.fill(CGRect(x: x, y: y, width: 1.3, height: 1.3))
        }
        // Vignette
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let colors = [stain.withAlphaComponent(0).cgColor, stain.withAlphaComponent(0.22).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0.55, 1]) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center,
                                   endRadius: hypot(rect.width, rect.height) / 2, options: [.drawsAfterEndLocation])
        }
    }
}

extension Font.TextStyle {
    var uiStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

/// Parchment as a SwiftUI background.
struct Parchment: View {
    var base: UIColor = Theme.uiPaper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
            context.withCGContext { cg in
                Theme.drawParchment(in: cg, rect: CGRect(origin: .zero, size: size), base: base, traits: traits)
            }
        }
        .drawingGroup()
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// A small rubber-hose style wobble, e.g. for a freshly stamped score.
struct Wobble: ViewModifier {
    var trigger: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: WobbleValues(), trigger: trigger) { view, v in
            view.rotationEffect(.degrees(v.angle)).scaleEffect(v.scale)
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                SpringKeyframe(1.25, duration: 0.15)
                SpringKeyframe(0.92, duration: 0.15)
                SpringKeyframe(1.0, duration: 0.3)
            }
            KeyframeTrack(\.angle) {
                CubicKeyframe(-7, duration: 0.1)
                CubicKeyframe(6, duration: 0.12)
                CubicKeyframe(-3, duration: 0.12)
                CubicKeyframe(0, duration: 0.2)
            }
        }
    }
}

struct WobbleValues {
    var angle: Double = 0
    var scale: Double = 1
}

/// Gentle continuous sway, like a hand-drawn cartoon at rest.
struct Sway: ViewModifier {
    func body(content: Content) -> some View {
        content.phaseAnimator([-2.5, 2.5]) { view, angle in
            view.rotationEffect(.degrees(angle), anchor: .bottom)
        } animation: { _ in .easeInOut(duration: 1.4) }
    }
}

extension View {
    func wobble(trigger: Int) -> some View { modifier(Wobble(trigger: trigger)) }
    func sway() -> some View { modifier(Sway()) }
}

/// Hand-drawn "line boil": outlines jitter a little on every frame, like a rubber hose cartoon.
/// Cycles three fixed frames at a cartoon-ish 8 fps. Off when Reduce Motion is on.
struct Boil: ViewModifier {
    var amplitude: CGFloat = 1.4
    var scale: CGFloat = 12
    var fps: Double = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            TimelineView(.animation(minimumInterval: 1 / fps)) { timeline in
                let frame = Float(Int(timeline.date.timeIntervalSinceReferenceDate * fps) % 3)
                content
                    .padding(amplitude * 2)
                    .distortionEffect(
                        ShaderLibrary.boil(.float(frame), .float(Float(amplitude)), .float(Float(scale))),
                        maxSampleOffset: CGSize(width: amplitude * 2, height: amplitude * 2))
                    .padding(-amplitude * 2)
            }
        }
    }
}

extension View {
    func boil(amplitude: CGFloat = 1.4, scale: CGFloat = 12) -> some View {
        modifier(Boil(amplitude: amplitude, scale: scale))
    }
}
