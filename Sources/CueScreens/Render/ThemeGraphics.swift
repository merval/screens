import SwiftUI

struct ThemePathShape: Shape {
    var graphic: GraphicPath?
    var fallback: ShapeKind = .rectangle
    var cornerRadius: Double = 0
    func path(in rect: CGRect) -> Path {
        guard let graphic, let first = graphic.vertices.first else {
            switch fallback {
            case .rectangle: return RoundedRectangle(cornerRadius: cornerRadius).path(in: rect)
            case .ellipse: return Ellipse().path(in: rect)
            case .triangle: return TriangleShape().path(in: rect)
            case .line: return LineShape().path(in: rect)
            }
        }
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: point(first.x, first.y))
        for i in 1..<graphic.vertices.count {
            let previous = graphic.vertices[i - 1], current = graphic.vertices[i]
            path.addCurve(to: point(current.x, current.y), control1: point(previous.outX, previous.outY), control2: point(current.inX, current.inY))
        }
        if graphic.closed, let last = graphic.vertices.last {
            path.addCurve(to: point(first.x, first.y), control1: point(last.outX, last.outY), control2: point(first.inX, first.inY))
            path.closeSubpath()
        }
        return path
    }
}

/// Shared by text box backgrounds and vector artwork, including arbitrary
/// Bézier paths. Media is cut to the same path before the outline is drawn.
struct ThemeObjectBackground: View {
    var element: SlideElement
    var live: Bool
    var body: some View {
        let shape = ThemePathShape(graphic: element.graphic?.path, fallback: element.shape, cornerRadius: element.cornerRadius)
        ZStack {
            shape.fill(fill)
            if let source = element.source, !element.sourceFillsText {
                FillSourceView(source: source, size: CGSize(width: element.box.w, height: element.box.h), live: live)
                    .mask(shape)
            }
            if let stroke = element.stroke, element.strokeWidth > 0 {
                shape.stroke(stroke.color, style: StrokeStyle(lineWidth: element.strokeWidth, lineJoin: .round))
            }
        }
    }

    private var fill: AnyShapeStyle {
        element.graphic?.gradient?.style(size: CGSize(width: element.box.w, height: element.box.h)) ?? AnyShapeStyle((element.fill ?? .clear).color)
    }
}

extension GraphicGradient {
    func style(size: CGSize = canvasSize) -> AnyShapeStyle {
        let colors = Gradient(stops: stops.map { .init(color: $0.color.color, location: $0.position) })
        if radial { return AnyShapeStyle(RadialGradient(gradient: colors, center: .center, startRadius: 0, endRadius: max(size.width, size.height) / 2)) }
        let radians = angle * .pi / 180
        let dx = cos(radians) / 2, dy = sin(radians) / 2
        return AnyShapeStyle(LinearGradient(gradient: colors, startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)))
    }
}

struct ThemeObjectBuild: ViewModifier {
    var animation: ObjectAnimation?
    var size: CGSize
    @Environment(\.buildStart) private var start
    @Environment(\.buildNow) private var now

    @ViewBuilder func body(content: Content) -> some View {
        if let animation, animation.effect != .cut, let start {
            if let now { pose(content, animation, now.timeIntervalSince(start)) }
            else {
                TimelineView(BuildSchedule(start: start, end: start.addingTimeInterval(animation.delay + animation.duration))) { context in
                    pose(content, animation, context.date.timeIntervalSince(start))
                }
            }
        } else { content }
    }

    private func pose(_ content: Content, _ animation: ObjectAnimation, _ time: Double) -> some View {
        let progress = min(1, max(0, (time - animation.delay) / max(0.001, animation.duration)))
        return content
            .overlay { if animation.effect == .fadeBlack { Color.black.opacity(1 - progress).mask(content) } }
            .opacity(animation.effect == .fade ? progress : 1)
            .offset(x: animation.effect == .move ? -(1 - progress) * size.width : 0)
            .mask {
                if animation.effect == .iris { Ellipse().scaleEffect(progress * 1.42) }
                else { Rectangle() }
            }
    }
}
