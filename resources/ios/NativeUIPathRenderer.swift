import SwiftUI

/// `<native:path>`: a line or a shape from SVG path data. What it is drawn
/// with can follow shared values, which then only runs this body.
///
/// Android twin: `PathRenderer` in `SimpleRenderers.kt`.
struct NativeUIPathRenderer: View {
    let node: NativeUINode

    var body: some View {
        let props = node.props
        let stroke = color("stroke")
        let fill = color("fill_color")
        let shape = NativeUIPathShape(
            line: line,
            box: CGRect(
                x: CGFloat(props.getFloat("box_x", default: 0)), y: CGFloat(props.getFloat("box_y", default: 0)),
                width: CGFloat(props.getFloat("box_width", default: 1)), height: CGFloat(props.getFloat("box_height", default: 1))
            ),
            stretches: props.getBool("stretch")
        )
        let start = min(max(number("trim_start", default: 0), 0), 1)
        let end = min(max(number("trim_end", default: 1), 0), 1)

        ZStack {
            if let fill {
                shape.fill(fill)
            }
            // A path that names no colour at all is a line in the text's.
            if stroke != nil || fill == nil {
                shape
                    .trim(from: min(start, end), to: max(start, end))
                    .stroke(stroke ?? .primary, style: strokeStyle)
            }
        }
    }

    private static var known: [String: SharedValuePath] = [:]
    private static var knownStops: [String: SharedValuePath.Stops] = [:]

    private var line: SharedValuePath {
        let props = node.props

        if let value = SharedValueStore.shared.number(props.getString("d_sv")) {
            let paths = props.getString("d_paths")
            let key = props.getString("d_stops") + "|" + paths
            let stops = Self.knownStops[key] ?? SharedValuePath.Stops(input: props.getString("d_stops"), paths: paths)
            if let stops {
                if Self.knownStops.count >= 128 { Self.knownStops.removeAll() }
                Self.knownStops[key] = stops
                return stops.path(at: value)
            }
        }

        let data = props.getString("d")
        if let line = Self.known[data] { return line }
        let line = SharedValuePath(data)
        if Self.known.count >= 128 { Self.known.removeAll() }
        Self.known[data] = line
        return line
    }

    private var strokeStyle: StrokeStyle {
        let props = node.props
        let caps: [String: CGLineCap] = ["butt": .butt, "square": .square]
        let joins: [String: CGLineJoin] = ["miter": .miter, "bevel": .bevel]

        return StrokeStyle(
            lineWidth: max(0, number("stroke_width", default: 2)),
            lineCap: caps[props.getString("cap")] ?? .round,
            lineJoin: joins[props.getString("join")] ?? .round,
            dash: props.getString("dash").split(separator: ",").compactMap { Double($0).map { CGFloat($0) } },
            dashPhase: number("dash_offset", default: 0)
        )
    }

    private func number(_ prop: String, default defaultValue: Float) -> CGFloat {
        let literal = CGFloat(node.props.getFloat(prop, default: defaultValue))
        return SharedValueStore.shared.bound(prop, in: node.props, initial: literal) ?? literal
    }

    /// nil when PHP names none.
    private func color(_ prop: String) -> Color? {
        guard node.props.has(prop) else { return nil }
        let argb = node.props.getColor(prop, default: 0)
        return Color(argb: SharedValueStore.shared.boundColor(prop, in: node.props, initial: argb) ?? argb)
    }
}

/// The line, fitted into the space there is with its box in the middle.
private struct NativeUIPathShape: Shape {
    let line: SharedValuePath
    let box: CGRect
    let stretches: Bool

    func path(in rect: CGRect) -> Path {
        var (x, y) = (rect.width / box.width, rect.height / box.height)
        if !stretches { (x, y) = (min(x, y), min(x, y)) }

        return line.path(CGAffineTransform(
            a: x, b: 0, c: 0, d: y,
            tx: rect.midX - box.midX * x, ty: rect.midY - box.midY * y
        ))
    }
}
