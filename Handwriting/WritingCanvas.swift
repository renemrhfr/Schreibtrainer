import SwiftUI
import PencilKit
import UIKit

/// Shared ruling geometry for canvas, model text and analysis.
enum Ruling {
    static let lineSpacing: CGFloat = 120
    static let xHeight: CGFloat = lineSpacing * 0.28
    static let margin: CGFloat = 40
    /// Template text starts slightly inside the ruled margin.
    static let textMargin: CGFloat = 52
}

/// Holds the laid-out template strokes so the analysis can compare against them.
final class TemplateStore {
    var strokes: [TemplateStroke] = []
}

/// PencilKit canvas over ruled lines, with an optional model-hand template and a live pen monitor.
struct WritingCanvas: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var templateText: String?
    var joined: Bool = false
    var leftHanded: Bool = false
    /// Number of template strokes to animate when `animateToken` changes (first repetition).
    var animateStrokeCount: Int = 0
    var animateToken: Int = 0
    var store: TemplateStore
    var onPressure: (CGFloat) -> Void = { _ in }
    var onSpeed: (CGFloat) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = Theme.uiPaper

        let guides = GuideView()
        guides.templateText = templateText
        guides.joined = joined
        guides.onLayout = { [store] strokes in store.strokes = strokes }
        guides.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(guides)

        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .pencilOnly
        canvas.tool = PKInkingTool(.fountainPen, color: Theme.uiInk, width: 3)
        canvas.drawing = drawing
        canvas.delegate = context.coordinator
        canvas.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(canvas)

        for v in [guides, canvas] {
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                v.topAnchor.constraint(equalTo: container.topAnchor),
                v.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }

        // Observe raw pencil force and speed without interfering with PencilKit.
        let monitor = ForceMonitor(
            handler: { force in context.coordinator.parent.onPressure(force) },
            speedHandler: { speed in context.coordinator.parent.onSpeed(speed) })
        monitor.delegate = context.coordinator
        monitor.cancelsTouchesInView = false
        monitor.delaysTouchesBegan = false
        monitor.delaysTouchesEnded = false
        canvas.addGestureRecognizer(monitor)

        context.coordinator.canvas = canvas
        context.coordinator.guides = guides
        context.coordinator.lastAnimateToken = animateToken
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        if let canvas = context.coordinator.canvas, canvas.drawing != drawing {
            canvas.drawing = drawing
        }
        guard let g = context.coordinator.guides else { return }
        if g.templateText != templateText || g.joined != joined || g.leftHanded != leftHanded {
            g.templateText = templateText
            g.joined = joined
            g.leftHanded = leftHanded
            g.setNeedsDisplay()
        }
        if context.coordinator.lastAnimateToken != animateToken {
            context.coordinator.lastAnimateToken = animateToken
            g.playAnimation(strokeCount: animateStrokeCount)
        }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, UIGestureRecognizerDelegate {
        var parent: WritingCanvas
        weak var canvas: PKCanvasView?
        weak var guides: GuideView?
        var lastAnimateToken = 0
        init(_ parent: WritingCanvas) { self.parent = parent }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            DispatchQueue.main.async { self.parent.drawing = canvasView.drawing }
        }
    }
}

/// Ruled lines (ascender, x-height, baseline, descender), slant guides and the model-hand template.
final class GuideView: UIView {
    var templateText: String?
    var joined = false
    var leftHanded = false
    var onLayout: ([TemplateStroke]) -> Void = { _ in }
    private var strokes: [TemplateStroke] = []
    private var animationLayers: [CAShapeLayer] = []

    override init(frame: CGRect) { super.init(frame: frame); backgroundColor = .clear; contentMode = .redraw }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsDisplay()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let ls = Ruling.lineSpacing, xh = Ruling.xHeight, margin = Ruling.margin

        // Parchment with a red-chalk margin line
        Theme.drawParchment(in: ctx, rect: bounds, traits: traitCollection)
        ctx.setStrokeColor(Theme.uiMargin.withAlphaComponent(0.7).cgColor)
        ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: margin - 12, y: 0)); ctx.addLine(to: CGPoint(x: margin - 12, y: bounds.height))
        ctx.strokePath()
        var baseline = ls * 0.75
        while baseline < bounds.height {
            let ascender = baseline - xh * 1.8
            let mid = baseline - xh
            let descender = baseline + xh * 0.8

            ctx.setLineWidth(1)
            ctx.setStrokeColor(Theme.uiRule.withAlphaComponent(0.35).cgColor)
            ctx.setLineDash(phase: 0, lengths: [6, 6])
            for y in [ascender, descender] { ctx.move(to: CGPoint(x: margin, y: y)); ctx.addLine(to: CGPoint(x: bounds.width - margin, y: y)) }
            ctx.strokePath()

            ctx.setLineDash(phase: 0, lengths: [])
            ctx.setStrokeColor(Theme.uiRule.withAlphaComponent(0.45).cgColor)
            ctx.move(to: CGPoint(x: margin, y: mid)); ctx.addLine(to: CGPoint(x: bounds.width - margin, y: mid))
            ctx.strokePath()
            ctx.setStrokeColor(Theme.uiRule.withAlphaComponent(0.8).cgColor)
            ctx.setLineWidth(1.5)
            ctx.move(to: CGPoint(x: margin, y: baseline)); ctx.addLine(to: CGPoint(x: bounds.width - margin, y: baseline))
            ctx.strokePath()

            // Slant guides at the model slant, every 80 pt
            ctx.setLineWidth(0.5)
            ctx.setStrokeColor(Theme.uiRule.withAlphaComponent(0.18).cgColor)
            let dx = tan(ItalicHand.slant) * (descender - ascender)
            var x = margin
            while x < bounds.width - margin {
                ctx.move(to: CGPoint(x: x, y: descender)); ctx.addLine(to: CGPoint(x: x + dx, y: ascender))
                x += 80
            }
            ctx.strokePath()
            baseline += ls
        }

        // Model-hand template
        let maxLines = Int((bounds.height - ls * 0.75) / ls) + 1
        if let text = templateText, !text.isEmpty {
            strokes = ItalicHand.layout(text, width: bounds.width, xHeight: xh, lineSpacing: ls,
                                        margin: Ruling.textMargin, maxLines: maxLines, joined: joined)
        } else {
            strokes = []
        }
        onLayout(strokes)
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.setLineWidth(xh * 0.1)
        for s in strokes where s.points.count > 1 {
            ctx.setStrokeColor(Theme.uiTemplate.withAlphaComponent(s.isJoin ? 0.45 : 0.7).cgColor)
            ctx.addLines(between: s.points)
            ctx.strokePath()
        }
    }

    /// Writes the first `strokeCount` template strokes in blue, in order and direction.
    func playAnimation(strokeCount: Int) {
        animationLayers.forEach { $0.removeFromSuperlayer() }
        animationLayers = []
        let xh = Ruling.xHeight
        let speed = xh * 4            // calm demo pace: 4 x-heights per second
        var t = CACurrentMediaTime() + 0.1
        for s in strokes.prefix(strokeCount) where s.points.count > 1 {
            let path = UIBezierPath()
            path.move(to: s.points[0])
            s.points.dropFirst().forEach { path.addLine(to: $0) }
            let layer = CAShapeLayer()
            layer.path = path.cgPath
            layer.strokeColor = Theme.uiAccent.cgColor
            layer.fillColor = nil
            layer.lineWidth = xh * 0.12
            layer.lineCap = .round
            layer.lineJoin = .round
            layer.strokeEnd = 0
            self.layer.addSublayer(layer)
            animationLayers.append(layer)

            let duration = max(0.12, Double(ItalicHand.pathLength(s.points) / speed))
            let anim = CABasicAnimation(keyPath: "strokeEnd")
            anim.fromValue = 0; anim.toValue = 1
            anim.beginTime = t
            anim.duration = duration
            anim.fillMode = .forwards
            anim.isRemovedOnCompletion = false
            layer.add(anim, forKey: "draw")
            t += duration + 0.15
        }
        let layers = animationLayers
        DispatchQueue.main.asyncAfter(deadline: .now() + (t - CACurrentMediaTime()) + 2) {
            layers.forEach { $0.removeFromSuperlayer() }
        }
    }
}

/// Passive recognizer reporting raw Apple Pencil force and smoothed writing speed (pt/s).
final class ForceMonitor: UIGestureRecognizer {
    let handler: (CGFloat) -> Void
    let speedHandler: (CGFloat) -> Void
    private var lastPoint: CGPoint?
    private var lastTime: TimeInterval = 0
    private var smoothedSpeed: CGFloat = 0

    init(handler: @escaping (CGFloat) -> Void, speedHandler: @escaping (CGFloat) -> Void) {
        self.handler = handler
        self.speedHandler = speedHandler
        super.init(target: nil, action: nil)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
    }
    private func report(_ touches: Set<UITouch>, _ event: UIEvent) {
        guard let t = touches.first else { return }
        let all = event.coalescedTouches(for: t) ?? [t]
        // Report raw force (Apple Pencil: ~0 … 4.17). Scaling happens in the UI.
        handler(all.map(\.force).max() ?? t.force)

        for c in all {
            let p = c.preciseLocation(in: view)
            if let last = lastPoint, c.timestamp > lastTime {
                let v = hypot(p.x - last.x, p.y - last.y) / CGFloat(c.timestamp - lastTime)
                smoothedSpeed = smoothedSpeed == 0 ? v : smoothedSpeed * 0.85 + v * 0.15
            }
            lastPoint = p
            lastTime = c.timestamp
        }
        speedHandler(smoothedSpeed)
    }
    override func reset() { super.reset(); lastPoint = nil; smoothedSpeed = 0 }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        lastPoint = nil; smoothedSpeed = 0
        report(touches, event)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { report(touches, event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { handler(0); speedHandler(0); state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { handler(0); speedHandler(0); state = .failed }
    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func shouldBeRequiredToFail(by otherGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}

/// Small deterministic generator so the paper grain doesn't flicker between redraws.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}
