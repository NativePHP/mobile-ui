import SwiftUI
import UIKit

/// How much of a scroll view's page is drawn.
///
/// A page is mostly one long column, and a lazy stack builds it whole once
/// any of it is in sight. So the first frame gets what fits the window,
/// and the rest follows right after it in parts that grow each time.
///
/// SwiftUI lays out and draws every part as it does a whole page,
/// so what is in sight stays where it is while the page grows.
@MainActor
final class NativeUIPageReach: ObservableObject {
    /// How many windows of the page are drawn, one below the other.
    @Published private var windows = 1
    /// The screen, as a page is made before it knows the size of its window.
    /// A window is never larger, so a part may be too much but not too little.
    private let window = UIScreen.main.bounds.size
    private var ruler: PageRuler?
    private var isWhole = false
    private var isGrowing = false

    /// The children of the scroll view, with the page as far as it is drawn now.
    /// Once whole, it is always whole: only the first frames may leave out
    /// what is further down. A view that opens elsewhere than at its top
    /// has it whole at once, as it has to know where that place is.
    func part(of children: [NativeUINode], inParts: Bool) -> [NativeUINode] {
        if inParts, !isWhole, let page = children.first, page.canBeCut() {
            if ruler?.page !== page { ruler = PageRuler(page: page, width: window.width) }

            let height = window.height * CGFloat(windows)

            if let ruler, ruler.leastHeight(of: page) > height {
                return [ruler.cut(page, to: height)] + children.dropFirst()
            }
        }

        isWhole = true
        // The ruler holds on to every node of the page.
        ruler = nil

        return children
    }

    /// Draws the next part each time the run loop comes round, until the
    /// page is whole. A tap or a scroll is handled between two parts.
    func grow(after delay: TimeInterval = 0) {
        guard !isWhole, !isGrowing else { return }

        isGrowing = true

        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.drawMore() }
        }

        // The common modes keep it going while a finger scrolls the page.
        RunLoop.main.add(timer, forMode: .common)
    }

    private func drawMore() {
        isGrowing = false

        guard !isWhole else { return }

        // A screen that slides in would stutter, so the rest waits for it.
        // But a finger that scrolls needs the rest of the page at once.
        if Self.isScreenMoving, RunLoop.main.currentMode != .tracking { return grow(after: 0.05) }

        // SwiftUI lays out all of the page again for each part. With parts that
        // grow, a page of a hundred windows takes only about twenty of them.
        windows += max(1, windows / 4)
        grow()
    }

    /// Whether a screen is making way for another one, in a navigation
    /// stack, a sheet or by a transition that the router asked for.
    private static var isScreenMoving: Bool {
        if let outgoing = NativeUIBridge.shared.outgoingScreen, outgoing.transition != "none" { return true }

        return UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .contains(where: isMoving)
    }

    private static func isMoving(_ controller: UIViewController) -> Bool {
        controller.transitionCoordinator != nil
            || controller.children.contains(where: isMoving)
            || controller.presentedViewController.map(isMoving) ?? false
    }
}

/// Works out how much of a page fits in a height without drawing it.
///
/// It goes by the least height a node can have: one line of a text,
/// the tallest child of a row, all children of a column. Others
/// count for the height they were given, or else for nothing.
/// A part may have more than it was asked for, never less.
@MainActor
private final class PageRuler {
    let page: NativeUINode
    private let width: CGFloat
    private var leastHeights: [ObjectIdentifier: CGFloat] = [:]

    init(page: NativeUINode, width: CGFloat) {
        self.page = page
        self.width = width
    }

    /// A copy of the node with the children that start within the height.
    /// The last of them is cut as well if it can be. What isn't in the
    /// line, like a modal, can be in sight from anywhere and stays.
    func cut(_ node: NativeUINode, to height: CGFloat) -> NativeUINode {
        let gap = node.gap
        // A child with a negative margin starts higher up than where the one before
        // it ends, and the last line of a row that wraps has to be a full one.
        var remaining = height + (node.children.map(\.pullUp).max() ?? 0)
        if node.wraps { remaining += tallestChild(of: node) + gap }

        for (index, child) in node.children.enumerated() where child.takesRoom {
            let least = leastHeight(of: child)
            let share = share(of: child, in: node)

            if least * share >= remaining {
                let last = !node.wraps && child.canBeCut(in: node) ? cut(child, to: remaining) : child
                let outOfLine = node.children[(index + 1)...].filter { !$0.isInLine }
                let part = node.copy(children: node.children.prefix(index) + [last] + outOfLine)

                // The host gives a node with a field in it other views than one
                // without. The part goes by the whole page, or SwiftUI would
                // build it again as soon as a field further down follows.
                part.keepsState = node.keepsState

                return part
            }

            remaining -= (least + gap) * share
        }

        return node
    }

    func leastHeight(of node: NativeUINode) -> CGFloat {
        if let height = leastHeights[ObjectIdentifier(node)] { return height }

        let height = node.takesRoom ? node.outerHeight(around: leastHeightOfContent(of: node)) : 0
        leastHeights[ObjectIdentifier(node)] = height

        return height
    }

    private func leastHeightOfContent(of node: NativeUINode) -> CGFloat {
        switch node.type {
        case "text":
            guard !node.props.getString("text").isEmpty else { return 0 }

            let size = node.props.getFloat("font_size", default: 16)
            let darkSize = node.props.getFloat("dark_font_size", default: size)

            // Dynamic Type draws text down to four fifths of its size.
            return CGFloat(min(size, darkSize) * node.props.getFloat("min_scale", default: 1)) * 0.8
        case "stack":
            return tallestChild(of: node)
        case "row", "column", "pressable":
            guard !node.isRow || node.wraps else { return tallestChild(of: node) }

            let gap = node.gap

            return max(0, node.children.filter(\.takesRoom).reduce(-gap) {
                $0 + (leastHeight(of: $1) + gap) * share(of: $1, in: node)
            })
        default:
            return 0
        }
    }

    private func tallestChild(of node: NativeUINode) -> CGFloat {
        node.children.map { leastHeight(of: $0) }.max() ?? 0
    }

    /// How much of a line a child takes: all of it in a column, and its own
    /// width in a row that wraps, where a line is as wide as the window.
    private func share(of child: NativeUINode, in node: NativeUINode) -> CGFloat {
        guard node.wraps else { return 1 }

        let gap = node.gap
        var taken: CGFloat = 0

        if let box = child.layout, box.widthMode == SizeMode.fixed {
            taken = max(0, max(CGFloat(box.width), CGFloat(box.minWidth)) + CGFloat(box.marginLeft + box.marginRight))
        }

        return min(1, (taken + gap) / (width + gap))
    }
}

private extension NativeUINode {
    /// Types that show somewhere else than at their place in the line.
    static let presentedTypes: Set<String> = ["modal", "bottom_sheet", "popover", "sheet_pane", "top_bar_action"]

    /// Props that bind a height to a shared value, which can be any height.
    static let boundHeights = ["height_sv", "padding-top_sv", "padding-bottom_sv", "font_size_sv"]

    /// Props that make a node look different as it gets taller.
    /// The translations only move it, so they are not in it.
    static let heightDependentProps = ["gradient_stops", "dark_gradient_stops", "enter", "exit", "animate_layout"]
        + NodeAnimationModifier.transforms.filter { !$0.prop.hasPrefix("translate") }.flatMap { [$0.prop, $0.binding] }

    /// Whether what is drawn of it stays in place when the rest comes in:
    /// it is as tall as what is in it, and no child can make it wider.
    func canBeCut(in column: NativeUINode? = nil) -> Bool {
        guard takesRoom, ["column", "row"].contains(type), !isRow || wraps else { return false }

        let layout = layout ?? .empty
        let isWiderForItsContent = layout.widthMode == SizeMode.wrap && column.map(isStretched) != true

        return layout.heightMode == SizeMode.wrap && layout.minHeight == 0
            && !isWiderForItsContent
            && !Self.heightDependentProps.contains(where: props.has)
            && (wraps || !children.contains(where: \.sharesTheHeight))
    }

    /// Whether a column makes it as wide as itself.
    private func isStretched(by column: NativeUINode) -> Bool {
        let own = layout?.alignSelf ?? AlignItems.unset
        let align = own == AlignItems.unset ? column.layout?.alignItems ?? own : own

        return align == AlignItems.unset || align == AlignItems.stretch
    }

    private var sharesTheHeight: Bool {
        isInLine && (layout?.sharesTheHeight == true || variants.contains { $0.layout?.sharesTheHeight == true })
    }

    /// Whether it takes a place in its line for certain, at every width.
    var takesRoom: Bool {
        variants.isEmpty && isInLine && layout?.display != Display.none && (layout?.aspectRatio ?? 0) == 0
            && !Self.boundHeights.contains(where: props.has)
    }

    var pullUp: CGFloat { max(0, -CGFloat(layout?.marginTop ?? 0)) }

    var isInLine: Bool { layout?.positionType != PositionType.absolute && !Self.presentedTypes.contains(type) }

    var isRow: Bool { type == "row" || layout?.flexDirection == FlexDirection.row }

    var wraps: Bool { isRow && (layout?.flexWrap ?? 0) != 0 }

    func outerHeight(around content: CGFloat) -> CGFloat {
        guard let layout else { return content }

        var height = content + CGFloat(layout.paddingTop + layout.paddingBottom)
        if layout.heightMode == SizeMode.fixed { height = CGFloat(layout.height) }
        if layout.maxHeight > 0 { height = min(height, CGFloat(layout.maxHeight)) }

        return max(0, max(height, CGFloat(layout.minHeight)) + CGFloat(layout.marginTop + layout.marginBottom))
    }
}

private extension NodeLayout {
    /// Whether it takes what is left of the height of its column. How much
    /// that is goes by all that is in it, also by what is further down.
    var sharesTheHeight: Bool {
        flexGrow > 0 || heightMode == SizeMode.fill || heightMode == SizeMode.percent
    }
}
