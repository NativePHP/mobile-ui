<?php

it('opens a long page with what fits the window and grows it from there', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIScrollViewRenderer.swift');
    $reach = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');

    expect($renderer)
        ->toContain('ForEach(reach.part(of: node.children, inParts: !stickBottom && autoScrollRequest == nil))')
        ->toContain('.onAppear { reach.grow() }');

    expect($reach)
        ->toContain('if inParts, !isWhole, let page = children.first, page.canBeCut() {')
        ->toContain('windows += max(1, windows / 4)');
});

it('waits with the rest of a page until its screen stands still', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');

    expect($source)
        ->toContain('if Self.isScreenMoving, RunLoop.main.currentMode != .tracking { return grow(after: 0.05) }')
        ->toContain('RunLoop.main.add(timer, forMode: .common)');
});

it('draws a page whole when its first part would look different', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');

    expect($source)
        ->toContain('["gradient_stops", "dark_gradient_stops", "enter", "exit", "animate_layout"]')
        ->toContain('+ NodeAnimationModifier.transforms.filter')
        ->toContain('&& !Self.heightDependentProps.contains(where: props.has)')
        ->toContain('&& (wraps || !children.contains(where: \.sharesTheHeight))');
});

it('keeps what is not in the line of a page in every part', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');

    expect($source)
        ->toContain('presentedTypes: Set<String> = ["modal", "bottom_sheet", "popover", "sheet_pane", "top_bar_action"]')
        ->toContain('.filter { !$0.isInLine }');
});

it('stops growing a scroll view without a page', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIPageReach.swift');
    $part = strstr(strstr($source, 'func part(of children'), 'func grow', true);

    expect($part)->toMatch('/isWhole = true\n.*\n\s+ruler = nil\n\n\s+return children\n/');
});
