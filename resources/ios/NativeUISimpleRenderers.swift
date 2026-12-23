import SwiftUI
import UIKit

struct NativeUIPressableRenderer: View {
    let node: NativeUINode
    var body: some View {
        // `:menu` and `:context-menu` items ride along as `top_bar_action`
        // children. They're for the menu only: laid out with the content,
        // each would take a share of the pressable's gap.
        let content = node.children.filter { $0.type != "top_bar_action" }
        if node.props.getBool("has_menu") {
            // `:menu` attribute attached — wrap the pressable's content
            // as a SwiftUI Menu's label. SwiftUI's Menu absorbs taps to
            // open the dropdown, so the @press handler is naturally
            // shadowed (matches the locked-in spec). On iOS 26+ the menu
            // gets Liquid Glass for free.
            let items = node.children.filter { $0.type == "top_bar_action" }
            Menu {
                ForEach(items) { item in
                    NativeUIMenuItem(item: item)
                }
            } label: {
                NativeUIColumnRenderer(node: node, children: content)
                    .contentShape(Rectangle())
            }
            .nativeUIMenuImages(items)
            // Core skips its accessibility modifier for `:menu` pressables
            // (the Menu owns the tap), so the label and hint go on the Menu
            // here. Without them an icon-only menu reads as "pop up button".
            .modifier(PressableMenuAccessibility(
                label: node.props.getString("a11y_label"),
                hint: node.props.getString("a11y_hint")
            ))
        } else if node.props.getBool("has_context_menu") {
            // `:context-menu` attached — the same items, opened by a long
            // press. The tap stays core's `@press`. SwiftUI's context menu
            // lifts the pressable out of the screen and plays the haptic,
            // as a long press on a row does anywhere in iOS.
            let items = node.children.filter { $0.type == "top_bar_action" }
            NativeUIColumnRenderer(node: node, children: content)
                .contextMenu {
                    ForEach(items) { item in
                        NativeUIMenuItem(item: item)
                    }
                }
                .nativeUIMenuImages(items)
        } else {
            NativeUIColumnRenderer(node: node, children: content)
        }
    }
}

/// Gives a `:menu` pressable's Menu its `a11y-label` and `a11y-hint`.
private struct PressableMenuAccessibility: ViewModifier {
    let label: String
    let hint: String

    func body(content: Content) -> some View {
        switch (label.isEmpty, hint.isEmpty) {
        case (true, true):
            content
        case (false, true):
            content.accessibilityLabel(Text(label))
        case (true, false):
            content.accessibilityHint(Text(hint))
        case (false, false):
            content.accessibilityLabel(Text(label)).accessibilityHint(Text(hint))
        }
    }
}

struct NativeUICanvasRenderer: View {
    let node: NativeUINode
    var body: some View {
        NativeUIColumnRenderer(node: node)
    }
}

struct NativeUISpacerRenderer: View {
    let node: NativeUINode
    var body: some View {
        // SwiftUI's `Spacer()` only expands inside SwiftUI's own HStack/VStack —
        // our FlexContainer is a custom Layout, so a real Spacer would size to
        // zero. Color.clear accepts whatever proposal FlexContainer gives it
        // (driven by the spacer node's flex_grow=1 default), so it claims the
        // remaining main-axis space and pushes siblings apart as expected.
        Color.clear
    }
}

struct NativeUIDividerRenderer: View {
    let node: NativeUINode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle().fill(lineColor).frame(height: 1)
    }

    /// `border-*` colours the rule (`dark:border-*` in dark mode). Without
    /// one, a `bg-*` colour is the rule: NodeStyleModifier already paints the
    /// node's background (and its `dark:bg-*` variant) across this 1pt frame,
    /// so the line stays clear instead of covering it with the separator.
    /// Neither falls back to the system separator.
    private var lineColor: Color {
        let dark = colorScheme == .dark
        let darkBorder = dark ? node.props.getColor("dark_border_color", default: 0) : 0
        let borderArgb = darkBorder != 0 ? darkBorder : (node.style?.borderColor ?? 0)
        if borderArgb != 0 {
            return Color(argb: borderArgb)
        }

        let darkBg = dark ? node.props.getColor("dark_bg_color", default: 0) : 0
        if darkBg != 0 || (node.style?.bgColor ?? 0) != 0 {
            return .clear
        }

        return Color(uiColor: .separator)
    }
}

/// A shape's fill: `dark:bg-*` (and a `bg-theme-*` token's dark value),
/// sent as `dark_bg_color`, replaces `bg-*` in dark mode, as in core's
/// NodeStyleModifier.
private func shapeFill(_ node: NativeUINode, dark: Bool) -> Color {
    let darkBg = dark ? node.props.getColor("dark_bg_color", default: 0) : 0
    let argb = darkBg != 0 ? darkBg : (node.style?.bgColor ?? 0)
    return argb != 0 ? Color(argb: argb) : Color.clear
}

struct NativeUIRectRenderer: View {
    let node: NativeUINode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // Shape primitive — renders as a filled rectangle using node.style.bgColor.
        // Border radius / stroke come from NodeStyleModifier above, so this only
        // paints the fill. `.fill(.clear)` (previous behavior) produced an
        // invisible shape.
        Rectangle().fill(shapeFill(node, dark: colorScheme == .dark))
    }
}

struct NativeUICircleRenderer: View {
    let node: NativeUINode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Circle().fill(shapeFill(node, dark: colorScheme == .dark))
    }
}

/// `<native:line>`: a stroke from `from` to `to`, or a rule across the full
/// width when PHP sends neither.
///
/// The points are in the line's own coordinates, from its top left corner,
/// and nothing scales them. The line is as big as it takes to hold both, and
/// never thinner than its stroke, so a level or upright line still gets room.
struct NativeUILineRenderer: View {
    let node: NativeUINode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let (from, to) = points {
            Path { path in
                path.move(to: from)
                path.addLine(to: to)
            }
            .stroke(color, lineWidth: thickness)
            .frame(
                width: max(from.x, to.x, thickness),
                height: max(from.y, to.y, thickness)
            )
        } else {
            // As on Android: as tall as its stroke, or centred in the height
            // it's given (`h-*`).
            let hasHeight = (node.layout?.heightMode ?? SizeMode.wrap) != SizeMode.wrap
            Rectangle()
                .fill(color)
                .frame(height: thickness)
                .frame(maxHeight: hasHeight ? .infinity : thickness)
        }
    }

    /// nil without `from` and `to`. With only one of them, the other end is
    /// the line's top left corner.
    private var points: (from: CGPoint, to: CGPoint)? {
        let props = node.props
        guard props.has("from_x") || props.has("to_x") else { return nil }

        func point(_ end: String) -> CGPoint {
            CGPoint(
                x: CGFloat(props.getFloat("\(end)_x", default: 0)),
                y: CGFloat(props.getFloat("\(end)_y", default: 0))
            )
        }

        return (point("from"), point("to"))
    }

    /// `border-*`, or the shared value bound to it, which core leaves to the
    /// line. `dark:border-*` (and a `border-theme-*` token's dark value)
    /// replaces it in dark mode.
    private var color: Color {
        let authored = node.style?.borderColor ?? 0
        let darkBorder = colorScheme == .dark ? node.props.getColor("dark_border_color", default: 0) : 0
        let borderArgb = SharedValueStore.shared.boundColor("border-color", in: node.props, initial: authored)
            ?? (darkBorder != 0 ? darkBorder : authored)
        return borderArgb != 0 ? Color(argb: borderArgb) : Color(uiColor: .separator)
    }

    /// PHP sends a `border-*` colour without a width (only `border-theme-*`
    /// implies 1), which packs as 0. A line with no width is 1pt.
    private var thickness: CGFloat {
        let authored = CGFloat(node.style?.borderWidth ?? 0)
        if let bound = SharedValueStore.shared.bound("border-width", in: node.props, initial: authored) {
            return max(0, bound)
        }
        return authored > 0 ? authored : 1
    }
}

struct NativeUIImageRenderer: View {
    let node: NativeUINode
    var body: some View {
        let p = node.props
        let src = p.getString("src")
        // No `fit` prop means no `object-*` class: contain, as on Android.
        let fit = ImageFit(rawValue: p.getInt("fit", default: ImageFit.contain.rawValue)) ?? .contain
        let tintArgb = p.getColor("tint_color", default: 0)
        let cornerRadius = CGFloat(node.style?.borderRadius ?? 0)
        let alt = p.getString("alt")
        // A modal can grow a picture out of or into a `ref`'d image (see
        // NativeUIImageMorph), which needs to know where it's drawn.
        let ref = p.getString("ref")

        if fit == .contain {
            // Contain (the default, object-contain, object-scale-down): the
            // image is letterboxed and never overflows, so render it directly.
            // Without an explicit height the resizable + `.aspectRatio(.fit)`
            // image self-sizes to its source's aspect ratio — i.e. a bare
            // `<image class="w-full">` lays out at its natural ratio like an
            // HTML <img>. Inside a definite frame, `.frame(maxWidth:maxHeight:)`
            // takes that whole frame and centers the letterboxed image, as
            // CSS's default `object-position` does; without it the node's own
            // frame leaves the image in its top-leading corner. Where the
            // proposal leaves a dimension open it takes the image's size, so
            // self-sizing is unchanged.
            imageContent(src: src, fit: fit, tintArgb: tintArgb, cornerRadius: cornerRadius, ref: ref)
                .modifier(ImageAltModifier(alt: alt))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(NativeUIImageMorphHide(ref: ref))
        } else {
            // Cover, fill and none (object-cover, object-fill, object-none):
            // the image fills its frame, is stretched to it, or keeps its own
            // size, and cover and none can draw past the frame, so clip to it.
            // `ImageFrameLayout` (applied in `tinted`) gives the image view the
            // frame's size and centers the image in it.
            imageContent(src: src, fit: fit, tintArgb: tintArgb, cornerRadius: cornerRadius, ref: ref)
                .clipped()
                .modifier(ImageAltModifier(alt: alt))
                .modifier(NativeUIImageMorphHide(ref: ref))
        }
    }

    @ViewBuilder
    private func imageContent(src: String, fit: ImageFit, tintArgb: Int, cornerRadius: CGFloat, ref: String) -> some View {
        switch NativeUIImageSource.resolve(src) {
        case .local(let path):
            // Local device file — camera capture, gallery selection, or an
            // asset shipped in the app's `public/` directory.
            // `AsyncImage`/`URLSession` can't load `file://` or bare
            // filesystem paths, so decode with UIImage (cached, off the main
            // thread, at the size it's drawn, and HEIC/HEIF handled
            // transparently — UIImage decodes them natively). Until it
            // arrives, the clear placeholder takes the element's frame, so a
            // sized image doesn't move anything. None draws the image at its
            // own size, however small the frame, so it needs the whole file.
            NativeUILocalImage(path: path, fullSize: fit == .none) { uiImage in
                tinted(Image(uiImage: uiImage), fit: fit, tintArgb: tintArgb, cornerRadius: cornerRadius, ref: ref)
            } placeholder: {
                Color.clear
            }
        case .remote(let url):
            // Remote URL (http/https) — downloaded through a disk cache that
            // treats the URL as immutable (unless `revalidate` asks for
            // strict HTTP caching), decoded off the main thread at the size
            // it's drawn, and tried again if the download fails. None draws
            // the image at its own size, so it needs the whole image.
            NativeUIRemoteImage(url: url, fullSize: fit == .none, revalidate: node.props.revalidatesRemoteImages) { phase in
                switch phase {
                case .success(let image):
                    tinted(image, fit: fit, tintArgb: tintArgb, cornerRadius: cornerRadius, ref: ref)
                case .failure:
                    Color.clear
                case .empty:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                @unknown default:
                    Color.clear
                }
            }
        case .unresolvable:
            Color.clear
        }
    }

    @ViewBuilder
    private func tinted(_ image: Image, fit: ImageFit, tintArgb: Int, cornerRadius: CGFloat, ref: String) -> some View {
        let styled = Group {
            if tintArgb != 0 {
                // `foregroundStyle` only colours a template image: drawn as
                // one, the tint fills the image's shape and keeps its alpha,
                // as Android's `ColorFilter.tint` (SrcIn) does.
                sized(image.renderingMode(.template), fit: fit).foregroundStyle(Color(argb: tintArgb))
            } else {
                sized(image, fit: fit)
            }
        }

        // Contain letterboxes the image inside the frame, leaving the frame's
        // rounded corners out in the transparent margin — so round the fitted
        // image itself. Mirrors ClipRadiusModifier (RoundedRectangle;
        // rounded-full → 9999 clamps to a capsule). Cover and fill span the
        // whole frame, so the frame-level rounded clip from NodeStyleModifier
        // already rounds the visible pixels, and none keeps its own size
        // inside that same clip, as on Android.
        //
        // A `ref` reports the rect the pixels cover: the frame for the fits
        // that fill it, and the fitted image for contain.
        let report = NativeUIImageMorphReport(ref: ref, image: image, radius: cornerRadius)
        if fit != .contain {
            ImageFrameLayout { styled }
                .modifier(report)
        } else if cornerRadius > 0 {
            styled.clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .modifier(report)
        } else {
            styled
                .modifier(report)
        }
    }

    /// Sizes the image for its fit, after CSS `object-fit`.
    @ViewBuilder
    private func sized(_ image: Image, fit: ImageFit) -> some View {
        switch fit {
        case .contain:
            image.resizable().aspectRatio(contentMode: .fit)
        case .cover:
            image.resizable().aspectRatio(contentMode: .fill)
        case .fill:
            // Stretched to the frame, whatever the image's own shape.
            image.resizable()
        case .none:
            // The image's own size in points: its pixel size for a plain
            // file, half or a third of it for an @2x or @3x file.
            image
        }
    }

    /// HTML `<img alt>` semantics for VoiceOver: an `alt` prop makes the
    /// image a labeled image element; no `alt` marks it decorative and hides
    /// it from the accessibility tree entirely.
    private struct ImageAltModifier: ViewModifier {
        let alt: String
        func body(content: Content) -> some View {
            if alt.isEmpty {
                content.accessibilityHidden(true)
            } else {
                content
                    .accessibilityLabel(alt)
                    .accessibilityAddTraits(.isImage)
            }
        }
    }

    /// Wire values of the `fit` prop, matching PHP's `ImageFit` enum.
    private enum ImageFit: Int {
        case none = 0
        case contain = 1
        case cover = 2
        case fill = 3
    }

    /// Frames a cover, fill or none image. A definite frame is taken as is,
    /// with the image centered in it and free to overflow until `body`
    /// clips it. Sizing the view from the image instead let a higher-res
    /// decoded source report an intrinsic size larger than the frame, and
    /// the image painted beyond its declared frame onto siblings.
    ///
    /// A dimension the frame leaves open (`w-full` with no height in a list)
    /// comes from the image's aspect ratio, as contain and an HTML <img> do.
    /// With both open, as in a flex container's first unconstrained measure,
    /// it answers 10pt like an empty view, so a big photo's own size can't
    /// leak into the layout.
    private struct ImageFrameLayout: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let natural = subviews.first?.sizeThatFits(.unspecified) ?? .zero
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            let height = proposal.height.flatMap { $0.isFinite ? $0 : nil }

            switch (width, height) {
            case let (width?, height?):
                return CGSize(width: width, height: height)
            case let (width?, nil) where natural.width > 0:
                return CGSize(width: width, height: width * natural.height / natural.width)
            case let (nil, height?) where natural.height > 0:
                return CGSize(width: height * natural.width / natural.height, height: height)
            default:
                return proposal.replacingUnspecifiedDimensions()
            }
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(
                at: CGPoint(x: bounds.midX, y: bounds.midY),
                anchor: .center,
                proposal: ProposedViewSize(bounds.size)
            )
        }
    }
}

struct NativeUIEmptyRenderer: View {
    let node: NativeUINode
    var body: some View {
        EmptyView()
    }
}
