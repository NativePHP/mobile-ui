<?php

function iosPageReach(): string
{
    return file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');
}

it('opens a long page with what fits the window and grows it from there', function () {
    expect(file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIScrollViewRenderer.swift'))
        ->toContain('let opensAtTop = !stickBottom && autoScrollRequest == nil && node.props.getInt("scroll_y") == 0')
        ->toContain('ForEach(reach.part(of: node.children, inParts: opensAtTop))')
        ->toContain('.onAppear { reach.grow() }');

    expect(iosPageReach())
        ->toContain('if inParts, !isWhole, let page = children.first, page.canBeCut() {')
        ->toContain('windows += max(2, windows / 4)')
        ->toContain('if windows > 1 { grow() }');
});

it('waits with the second part of a page until the first is on the screen', function () {
    expect(iosPageReach())
        ->toContain('if windows == 1 { Self.afterFrame(start) } else { start() }')
        ->toContain('CFRunLoopActivity.beforeWaiting.rawValue', '(nil, beforeSleep, false, .max)', 'CFRunLoopWakeUp(loop)');
});

it('waits with the rest of a page until its screen stands still', function () {
    expect(iosPageReach())
        ->toContain('if Self.isScreenMoving, RunLoop.main.currentMode != .tracking {')
        ->toContain('RunLoop.main.add(timer, forMode: .common)');
});

it('draws a page whole when its first part would look different', function () {
    expect(iosPageReach())
        ->toContain('"gradient_stops"', '"border_style"', '"border-radius_sv"', '"enter"', '"exit"', '"animate_layout"', '"measure_height"')
        ->toContain('"glass"', '"blur"', '"blur_sv"', '"glow_radius"', '"glow_radius_sv"', 'corners.map { "\($0)_sv" }')
        ->toContain('NodeAnimationModifier.transforms.filter { !$0.prop.hasPrefix("translate") }')
        ->toContain('!Self.heightDependentProps.contains(where: props.has)')
        ->toContain('!children.contains(where: \.hangsFromTheEnd)')
        ->toContain('$0.positionBottom != 0 || $0.positionBottom.sign == .minus')
        ->toContain('(wraps || !children.contains(where: \.sharesTheHeight))');
});

it('keeps the end of a part out of sight', function () {
    expect(iosPageReach())
        ->toContain('window.height * CGFloat(windows) + margin + page.pullUp', '-CGFloat(props.getFloat("translate-y"))')
        ->toContain('3.1 * min(node.cornerRadius, width / 2)')
        ->toContain('"height_sv"', '"padding-top_sv"', '"padding-bottom_sv"', '"margin-top_sv"', '"margin-bottom_sv"', '"font_size_sv"');
});

it('counts no height that a node may not have', function () {
    expect(iosPageReach())
        ->toContain('layout?.heightMode != SizeMode.percent')
        ->toContain('box.widthMode == SizeMode.fixed, !child.props.has("width_sv")')
        ->toContain('$0.innerHeight(around: leastHeightOfContent(of: $0))');
});

it('keeps what is not in the line of a page in every part', function () {
    expect(iosPageReach())
        ->toContain('"modal"', '"bottom_sheet"', '"popover"', '"sheet_pane"', '"emoji_picker"', '"top_bar_action"')
        ->toContain('rest.filter { !$0.isInLine }');
});

it('stops growing a scroll view once nothing of its page is left out', function () {
    // At this indent they are outside the `if`, so they hold without a page too.
    expect(iosPageReach())
        ->toContain('if part !== page {')
        ->toContain("\n        isWhole = true\n")
        ->toContain("\n        ruler = nil\n");
});
