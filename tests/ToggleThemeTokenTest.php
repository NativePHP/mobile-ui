<?php

it('tints the iOS switch with toggle, then primary, then the iOS default when primary hides the knob', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIToggleRenderer.swift');
    $theme = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUITheme.swift');

    expect($renderer)
        ->toContain('.tint(theme.toggle ?? (hidesKnob(theme.primary) ? nil : theme.primary))')
        ->toContain('return contrastWithWhiteKnob < 1.3');
    expect($theme)
        ->toMatch('/let toggle: Color\?/')
        ->toMatch('/toggle:\s+nil,/')
        ->toMatch('/toggle:\s+optionalHex\(map\["toggle"\],\s+fallback: fallbackTo\.toggle\)/');
});

it('draws the checked Android switch track in toggle, falling back to primary', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/android/ToggleRenderer.kt');
    $theme = file_get_contents(dirname(__DIR__).'/resources/android/NativeUITheme.kt');

    expect($renderer)
        ->toContain('val onTrack = theme.toggle ?: theme.primary')
        ->toContain('checkedTrackColor = onTrack,')
        ->toContain('checkedBorderColor = onTrack,');
    expect($theme)
        ->toMatch('/val toggle:\s+Color\?,/')
        ->toMatch('/toggle\s+= null,/')
        ->toMatch('/toggle\s+= optionalColor\(map\["toggle"\],\s+fb\.toggle\)/');
});
