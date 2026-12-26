import SwiftUI
import UIKit

struct NativeUIScrollViewRenderer: View {
    let node: NativeUINode

    /// Whether the bottom anchor is currently on screen — i.e. whether the
    /// list is still "stuck" to the bottom rather than scrolled up into
    /// history. Only consulted for `scroll-anchor="bottom"`, and only to
    /// decide whether a keyboard DISMISS should re-pin. Starts true because a
    /// bottom-anchored list opens at the bottom.
    @State private var atBottom: Bool = true

    /// Whether `auto_scroll_to` has been applied once already. The first
    /// application jumps (a screen that opens already scrolled shouldn't fly
    /// down from the top); later ones animate, so a move the user didn't
    /// initiate is visible rather than teleporting the content.
    @State private var didInitialAutoScroll: Bool = false

    /// The `auto_scroll_to` request this view last saw, and whether the list
    /// still owes it a scroll. Armed when the author sets or changes the
    /// request (its index or its `auto_scroll_token`), disarmed once the list
    /// has gone there, so content that takes the child out of range and
    /// brings it back doesn't move the reader again.
    @State private var lastAutoScrollRequest: AutoScrollRequest?
    @State private var autoScrollArmed: Bool = false

    /// The request the view had when it first appeared. With
    /// `auto_scroll_animated` every move animates except going to this one,
    /// so a screen still opens where it's meant to be rather than flying there.
    @State private var openingAutoScrollRequest: AutoScrollRequest?
    @State private var didRecordOpening: Bool = false

    /// Whether the anchor has pinned the view to the bottom once already, so a
    /// later re-materialization only re-pins a reader who is still there.
    @State private var hasPinned: Bool = false

    /// Whether the keyboard is up, from the same show / hide notifications
    /// that re-pin a bottom-anchored view. While it's down, that view ends
    /// clear of the home indicator (see `homeIndicatorClearance`).
    @State private var keyboardShown: Bool = false

    /// How much of the page is drawn, as a long one comes in parts.
    @StateObject private var reach = NativeUIPageReach()

    var body: some View {
        let horizontal = node.props.getBool("horizontal")
        let showsIndicators = node.props.getBool("shows_indicators", default: true)
        let spacing = node.gap
        let axis = node.props.getString("axis", default: "")
        // An explicit `auto_scroll_to` wins over `scroll-anchor="bottom"`.
        // Both drive the same ScrollViewReader, so letting them run together
        // would have two handlers fighting over the same list — the author
        // named a specific child, which is the more specific instruction.
        //
        // Gated on the REQUEST rather than the resolved target: an author who
        // named a child owns the scroll position from that moment, including
        // the frames before the child exists. Gating on the resolved target
        // would hand control back to the anchor whenever the index is out of
        // reach, so a list filling in would sit at the bottom and then jump.
        let stickBottom = autoScrollRequest == nil
            && node.props.getString("scroll_anchor", default: "") == "bottom"
        let messageSignal = stickBottom ? Self.descendantCount(node) : 0

        // 2D mode. Bypass the Lazy stacks (which force 1D layout) and use a
        // plain ZStack so each child renders at its declared frame. The
        // child should have explicit `w-[N]` / `h-[N]` larger than the
        // viewport; SwiftUI's `ScrollView([.horizontal, .vertical])`
        // handles the panning.
        if axis == "both" {
            // 2D pan content. Wrapping in a SwiftUI stack (ZStack/VStack)
            // here causes the inner content to inherit the stack's
            // proposal-driven sizing — ScrollView then proposes its
            // viewport, the stack collapses, and the vertical axis
            // rubber-bands. Idiomatic SwiftUI 2D scrolling places the
            // content view directly inside the ScrollView so the content's
            // own `.frame(...)` (set by NodeLayoutModifier from `w-[N]` /
            // `h-[N]` classes) drives the scrollable size.
            //
            // `auto_scroll_to` is deliberately not honoured here: children in
            // 2D mode are layered at their own frames rather than sequenced,
            // so "the child at index N" has no position to scroll to.
            //
            // Multi-child 2D scrolls are rare (typical use is one large
            // image / canvas). For multiple children we layer them in a
            // ZStack pinned via `.fixedSize` and accept that NavigationStack
            // may wobble on the vertical axis — author can wrap in a
            // single `<stack>` child as a workaround.
            ScrollView([.horizontal, .vertical], showsIndicators: showsIndicators) {
                if node.children.count == 1, let only = node.children.first {
                    NodeView(node: only).equatable()
                } else {
                    ZStack(alignment: .topLeading) {
                        ForEach(node.children) { child in
                            NodeView(node: child).equatable()
                        }
                    }
                    .fixedSize(horizontal: true, vertical: true)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(ScrollViewBackgroundModifier(node: node))
            .modifier(SharedValueScrollModifier(node: node))
        } else if horizontal {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: showsIndicators) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(node.children) { child in
                            NodeView(node: child)
                                .equatable()
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                // `.leading`, so a horizontal auto-scroll parks the target at
                // the left edge — the same place Android's `scrollToItem`
                // puts it.
                .onAppear { applyAutoScroll(proxy: proxy, anchor: .leading, animated: false) }
                // Keyed on the token too, so asking for the same child again
                // with a new `auto_scroll_token` scrolls again.
                .onChange(of: autoScrollTrigger) { _, _ in
                    applyAutoScroll(proxy: proxy, anchor: .leading, animated: true)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(ScrollViewBackgroundModifier(node: node))
            .modifier(SharedValueScrollModifier(node: node))
        } else if hasFillHeightChild {
            // A `fill` / `h-full` child asked to be at least as tall as the
            // VIEWPORT — the "short screen centred, still scrolls when the
            // keyboard appears" pattern. Nothing inside a ScrollView knows the
            // viewport height (that's the whole point of a scroll view), so a
            // GeometryReader outside it measures the viewport and the height is
            // handed to the child as a MINIMUM.
            //
            // Only taken when a child actually asks: GeometryReader is greedy —
            // it claims all offered space and reports it — so wrapping every
            // scroll view in one would change how content-sized scroll views
            // measure. Gating keeps the common path byte-for-byte unchanged.
            GeometryReader { geo in
                verticalScroll(
                    showsIndicators: showsIndicators,
                    spacing: spacing,
                    stickBottom: stickBottom,
                    messageSignal: messageSignal,
                    viewportHeight: geo.size.height
                )
            }
        } else {
            verticalScroll(
                showsIndicators: showsIndicators,
                spacing: spacing,
                stickBottom: stickBottom,
                messageSignal: messageSignal,
                viewportHeight: nil
            )
        }
    }

    /// Whether any DIRECT child asked to fill the scroll view's height.
    ///
    /// Direct children only: `fill` resolves against the scroll viewport, and a
    /// nested descendant's fill resolves against ITS parent, which is ordinary
    /// flex behaviour and needs nothing from here.
    private var hasFillHeightChild: Bool {
        node.children.contains { $0.layout?.heightMode == SizeMode.fill }
    }

    /// The standard vertical scroll body.
    ///
    /// `viewportHeight` is non-nil only when a `fill`-height child is present;
    /// it becomes that child's minimum height so `justify-center` has space to
    /// distribute. It is a MINIMUM, not an exact height: content taller than
    /// the viewport must still grow and scroll, which is also what CSS
    /// `min-height: 100%` does.
    @ViewBuilder
    private func verticalScroll(
        showsIndicators: Bool,
        spacing: CGFloat,
        stickBottom: Bool,
        messageSignal: Int,
        viewportHeight: CGFloat?
    ) -> some View {
        // Chat-style bottom anchoring (`scroll-anchor="bottom"`). Deterministic
        // ScrollViewReader + a zero-height bottom anchor: scroll to it on
        // appear (open at the latest message) and whenever the content grows
        // (follow new messages). Works on every iOS version and with lazy
        // content, unlike `.defaultScrollAnchor` which is iOS 17+ and flaky
        // with LazyVStack. `messageSignal` is a recursive descendant count so
        // it changes even when messages sit inside a wrapping <column>.
        //
        // A shared value can only put the view where there is a page already.
        let opensAtTop = !stickBottom && autoScrollRequest == nil && node.props.getInt("scroll_y") == 0

        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: showsIndicators) {
                LazyVStack(alignment: .leading, spacing: spacing) {
                    ForEach(reach.part(of: node.children, inParts: opensAtTop)) { child in
                        NodeView(node: child)
                            .equatable()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // Applied per-child rather than to the LazyVStack:
                            // a lazy stack sizes children to their ideal height
                            // and does NOT redistribute slack the way a plain
                            // VStack does, so a minimum on the stack would grow
                            // the stack and leave the child hugging regardless.
                            .modifier(MinViewportHeightModifier(
                                minHeight: child.layout?.heightMode == SizeMode.fill
                                    ? viewportHeight
                                    : nil
                            ))
                    }
                    if stickBottom {
                        Color.clear
                            .frame(height: 1)
                            .id(Self.bottomAnchorID)
                            // Re-pin when the anchor itself materializes.
                            // The outer onAppear's one-runloop defer can
                            // still beat the lazy content's first layout
                            // when this scroll-view is embedded in another
                            // scrolling container (e.g. the Jump docs
                            // reader) — this fires after the anchor has
                            // real geometry, so the pin always lands.
                            .onAppear {
                                // A lazy stack also re-creates the anchor when
                                // content changes near it, a few rows past the
                                // viewport. After the first pin, that must not
                                // pull a reader out of history: only re-pin
                                // while they're at the bottom.
                                guard !hasPinned || atBottom else { return }
                                hasPinned = true
                                atBottom = true
                                DispatchQueue.main.async {
                                    proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                                }
                            }
                            .onDisappear { atBottom = false }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(ScrollViewBackgroundModifier(node: node))
            .modifier(SharedValueScrollModifier(node: node))
            .modifier(NativeUIScrollEdgeExtension())
            // The view runs under the home indicator, as the screen does,
            // while a bottom bar sits above it. With the keyboard down, end
            // the content clear of the indicator; with it up, the view already
            // ends at the keyboard's top edge, so the margin collapses.
            //
            // A content MARGIN, not a spacer row in the lazy stack. A row there
            // is placed from the estimated heights of the rows above it, and
            // resizing it with the keyboard changes the content mid-scroll, so
            // pins to the bottom anchor landed short of the real end.
            .contentMargins(
                .bottom,
                stickBottom && !keyboardShown ? Self.homeIndicatorClearance : 0,
                for: .scrollContent
            )
            // Whether the reader is at the bottom, from where the scroll view
            // actually is. The anchor's onAppear / onDisappear can't tell on
            // their own: a lazy stack keeps the anchor alive a little past the
            // viewport, so someone a few messages up still read as "at the
            // bottom" and got pulled down by the next message.
            //
            // Only a scroll changes it. New content grows the content first,
            // which would read as "no longer at the bottom" just before the
            // follow below asks, and the reader at the bottom would be left
            // behind.
            .onScrollGeometryChange(for: BottomProbe.self) { geometry in
                BottomProbe(
                    offset: geometry.contentOffset.y,
                    atBottom: geometry.visibleRect.maxY >= geometry.contentSize.height - 24
                )
            } action: { old, new in
                // Tracked even while `auto_scroll_to` owns the list, so that
                // when the request goes away the anchor knows whether the
                // reader is at the bottom and follows new content from there.
                guard old.offset != new.offset else { return }
                atBottom = new.atBottom
            }
            // Hand this scroll view's proxy to its subtree, so a text input
            // anywhere inside can bring ITSELF above the keyboard when it
            // takes focus (`NativeUITextInputCore`). `ScrollViewReader`
            // proposes its content the size it was proposed, so this is
            // identity plumbing and nothing else — no layout of its own.
            //
            // Withheld from a bottom-anchored view on purpose. That mode
            // already owns a keyboard policy (the show / hide re-pins below)
            // and it is deliberately a different one: a chat log wants the
            // LATEST MESSAGE above the keyboard, not the composer centered in
            // what's left. Two policies driving one proxy would race, and the
            // later one would win by accident.
            .environment(\.nativeUIScrollProxy, stickBottom ? nil : proxy)
            .onAppear {
                guard stickBottom else { return }
                // Defer past first layout — lazy content isn't measured yet
                // inside onAppear, so an immediate scrollTo no-ops.
                DispatchQueue.main.async {
                    proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                }
            }
            .onChange(of: messageSignal) { _ in
                // Follow new content only while the reader is at the bottom
                // (see the scroll geometry check above). Someone scrolled back
                // into history stays where they are:
                // a message arriving, a reaction landing on an old message,
                // or a page of older messages loading above must not yank
                // them down to the latest one.
                guard stickBottom, atBottom else { return }
                // Lazy rows below the viewport only have estimated heights
                // until they're on screen, so the animated scroll can stop
                // short of the real end. Once it has brought them in and they
                // are measured, a second scroll without animation lands on it.
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
            }
            // `.top`, so the named child parks at the top of the viewport —
            // matching Android's `scrollToItem`, which puts the item at the
            // start of the list.
            .onAppear { applyAutoScroll(proxy: proxy, anchor: .top, animated: false) }
            // Keyed on the token too, so asking for the same child again with
            // a new `auto_scroll_token` scrolls again.
            .onChange(of: autoScrollTrigger) { _, _ in
                applyAutoScroll(proxy: proxy, anchor: .top, animated: true)
            }
            .onAppear { reach.grow() }
            // The keyboard resizes the scroll viewport in BOTH directions —
            // it shrinks on the way in (the screen shifts up for keyboard
            // avoidance) and grows back on the way out. Re-pin on each, so
            // the latest message sits just above the input row while typing
            // and back at the bottom edge afterwards. Handling only the show
            // left the list stranded mid-screen with empty space beneath it
            // once the keyboard closed.
            //
            // Both move IN SYNC with the keyboard: a one-runloop `async` lets
            // SwiftUI register the new safe area so `scrollTo` targets the
            // final layout, and the scroll animates with the keyboard's own
            // reported duration so the two travel together.
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillShowNotification)
            ) { note in
                setKeyboardShown(true, stickBottom: stickBottom, note: note)
                repinToBottom(stickBottom: stickBottom, proxy: proxy, note: note)
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillHideNotification)
            ) { note in
                // Only when the list was actually sitting at the bottom.
                // `scrollDismissesKeyboard(.interactively)` means dragging the
                // list toward older messages is itself how you dismiss the
                // keyboard — re-pinning unconditionally would yank the reader
                // straight back down and undo the scroll that dismissed it.
                setKeyboardShown(false, stickBottom: stickBottom, note: note)
                guard atBottom else { return }
                repinToBottom(stickBottom: stickBottom, proxy: proxy, note: note)
            }
        }
    }

    /// The author's declared intent: the index passed to
    /// `ScrollView::autoScrollTo($index)`, or `nil` when they aren't driving
    /// the scroll position at all (prop absent, or negative).
    ///
    /// Deliberately independent of the children, so that precedence over
    /// `scroll-anchor` doesn't flicker while a list fills in.
    private var autoScrollRequest: Int? {
        let requested = node.props.getInt("auto_scroll_to", default: -1)

        return requested >= 0 ? requested : nil
    }

    /// The child to actually bring into view, or `nil` when there is nothing
    /// to scroll to yet.
    ///
    /// An index past the end is IGNORED, not clamped. Clamping looked like a
    /// kindness — land on the last child now, correct it later — but it ties
    /// the scroll to a row that moves whenever the CONTENT does rather than
    /// when the author's intent does. Removing rows then drags a reader down
    /// to the new end, and a list streaming in scrolls repeatedly on its way
    /// to a target it hasn't reached. Ignoring the index keeps the useful
    /// half: nothing happens until the named child exists, and then the list
    /// goes there exactly once.
    ///
    /// Driving `.onChange` off this RESOLVED value (rather than the raw prop)
    /// is what keeps a re-publish from yanking the reader: a screen that
    /// re-renders for an unrelated reason carries the same index and nothing
    /// fires.
    private var autoScrollIndex: Int? {
        guard let requested = autoScrollRequest,
              requested < node.children.count
        else { return nil }

        return requested
    }

    /// The request with its `auto_scroll_token`, or `nil` when there's no
    /// request. A new token is a new request for the same child.
    private var autoScrollRequestWithToken: AutoScrollRequest? {
        autoScrollRequest.map { AutoScrollRequest(index: $0, token: node.props.getString("auto_scroll_token")) }
    }

    /// What the scroll follows: the resolved child and the token. Changes when
    /// the child comes into range or the author asks again with a new token,
    /// and not on a frame that repeats the same request.
    private var autoScrollTrigger: AutoScrollRequest? {
        autoScrollIndex.map { AutoScrollRequest(index: $0, token: node.props.getString("auto_scroll_token")) }
    }

    /// Brings the `auto_scroll_to` child into view.
    ///
    /// Targets the child's node id, which is the identity `ForEach` already
    /// assigns to each row (`NativeUINode: Identifiable`), so no extra `.id()`
    /// is needed on the row's modifier chain.
    ///
    /// `animated` is decided by the caller's context, but the FIRST successful
    /// application jumps regardless — an `.onChange` can be the first thing
    /// to fire when the prop arrives after the initial layout. With
    /// `auto_scroll_animated` the first one animates too, unless it's the
    /// request the view opened with.
    private func applyAutoScroll(proxy: ScrollViewProxy, anchor: UnitPoint, animated: Bool) {
        let request = autoScrollRequestWithToken
        if !didRecordOpening {
            didRecordOpening = true
            openingAutoScrollRequest = request
        }
        if request != lastAutoScrollRequest {
            lastAutoScrollRequest = request
            autoScrollArmed = request != nil
        }

        guard autoScrollArmed, let index = autoScrollIndex else { return }

        autoScrollArmed = false
        let targetID = node.children[index].id
        let asksToAnimate = node.props.getBool("auto_scroll_animated")
        let alwaysAnimate = asksToAnimate && request != openingAutoScrollRequest
        // A view that asked for animated moves jumps under Reduce Motion. One
        // that didn't keeps the animated later moves it always had.
        let shouldAnimate = animated && (didInitialAutoScroll || alwaysAnimate)
            && !(asksToAnimate && UIAccessibility.isReduceMotionEnabled)
        didInitialAutoScroll = true

        // Defer past first layout — lazy content isn't measured yet inside
        // `onAppear`, so an immediate `scrollTo` no-ops. Same reason the
        // bottom-anchor pin defers.
        DispatchQueue.main.async {
            if shouldAnimate {
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo(targetID, anchor: anchor)
                }
            } else {
                proxy.scrollTo(targetID, anchor: anchor)
            }
        }
    }

    /// Scroll the bottom anchor back into view, in step with the keyboard.
    ///
    /// Shared by the show and hide observers so the two transitions animate
    /// identically — the only difference between them is the caller-side
    /// guard on `atBottom`.
    private func repinToBottom(stickBottom: Bool, proxy: ScrollViewProxy, note: Notification) {
        guard stickBottom else { return }

        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25

        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: duration)) {
                proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
            }
        }
    }

    /// Grows or collapses the home indicator clearance with the keyboard's own
    /// animation, so the end of the view moves with it.
    private func setKeyboardShown(_ shown: Bool, stickBottom: Bool, note: Notification) {
        guard stickBottom, keyboardShown != shown else { return }

        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25

        withAnimation(.easeOut(duration: duration)) {
            keyboardShown = shown
        }
    }

    /// The window's bottom safe-area inset: the home indicator, or nothing on
    /// a device with a home button.
    private static var homeIndicatorClearance: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first?.safeAreaInsets.bottom ?? 0
    }

    private static let bottomAnchorID = "nphp.scroll.bottom.anchor"

    /// Recursive descendant count — a content signal that changes whenever a
    /// message is added anywhere in the subtree (even inside a wrapping
    /// <column> where the scroll-view itself has a single child).
    private static func descendantCount(_ node: NativeUINode) -> Int {
        var count = node.children.count
        for child in node.children {
            count += descendantCount(child)
        }
        return count
    }
}

/// An `auto_scroll_to` request: the child's index and the author's
/// `auto_scroll_token` ("" when there isn't one).
private struct AutoScrollRequest: Equatable {
    let index: Int
    let token: String
}

/// Where a bottom-anchored scroll view is: its offset, and whether that's at
/// the bottom of its content.
private struct BottomProbe: Equatable {
    let offset: CGFloat
    let atBottom: Bool
}

/// Applies a minimum height only when there is one, so children that didn't
/// ask for viewport height keep the exact modifier chain they always had.
struct MinViewportHeightModifier: ViewModifier {
    let minHeight: CGFloat?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let minHeight, minHeight > 0 {
            content.frame(minHeight: minHeight)
        } else {
            content
        }
    }
}

// MARK: - Focus-driven scrolling

/// The enclosing vertical `ScrollView`'s proxy, for descendants that need to
/// scroll themselves into view.
///
/// `nil` by default, and nil is a real answer rather than a missing one: a
/// sheet, a modal, a fixed screen or a bottom-anchored chat log all have no
/// vertical scroll view whose scrolling is this descendant's business, and a
/// descendant that finds no proxy correctly does nothing.
struct NativeUIScrollProxyKey: EnvironmentKey {
    static let defaultValue: ScrollViewProxy? = nil
}

extension EnvironmentValues {
    var nativeUIScrollProxy: ScrollViewProxy? {
        get { self[NativeUIScrollProxyKey.self] }
        set { self[NativeUIScrollProxyKey.self] = newValue }
    }
}

/// A `ScrollView` is laid out inside the safe area, so its background stops
/// short of the home indicator and the window (black in dark mode) shows
/// through as a band behind the tab bar. `List` doesn't have the problem: its
/// `.scrollContentBackground(.hidden).background(…)` extends through the inset,
/// which is why a list-based screen looks clean and a scroll-view one doesn't.
///
/// Give the scroll view the same reach — but only when the node actually
/// declares a background, so a screen that never asked for one is untouched
/// and keeps the system default.
///
/// Not `private`: NativeUIRefreshableRenderer applies the same modifier.
struct ScrollViewBackgroundModifier: ViewModifier {
    let node: NativeUINode
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let darkBg = colorScheme == .dark ? node.props.getColor("dark_bg_color", default: 0) : 0
        let argb = darkBg != 0 ? darkBg : (node.style?.bgColor ?? 0)

        if argb != 0 {
            content
                .scrollContentBackground(.hidden)
                .background(Color(argb: argb).ignoresSafeArea())
        } else {
            content
        }
    }
}

/// Lets a vertical scroll view run under the horizontal safe area beside it
/// (an iPhone Duo's vertical bar) and hands that area back to its content as
/// safe area. The indicator sits at the screen's edge, as in Apple's lists,
/// while rows stay where they were and only their backgrounds reach under.
struct NativeUIScrollEdgeExtension: ViewModifier {
    @State private var insets = EdgeInsets()

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.leading, insets.leading)
            .safeAreaPadding(.trailing, insets.trailing)
            .ignoresSafeArea(.container, edges: .horizontal)
            .onGeometryChange(for: EdgeInsets.self) { proxy in
                EdgeInsets(top: 0, leading: proxy.safeAreaInsets.leading, bottom: 0, trailing: proxy.safeAreaInsets.trailing)
            } action: { insets = $0 }
    }
}
