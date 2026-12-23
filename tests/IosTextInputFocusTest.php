<?php

/*
 * An `if` around `content` in a view modifier gives SwiftUI two different
 * views. When an error message turned up, the input was built again and lost
 * the keyboard mid-word.
 */
it('keeps the same field when its accessibility text appears or goes', function (string $renderer) {
    $source = file_get_contents(dirname(__DIR__)."/resources/ios/{$renderer}.swift");

    expect($source)
        ->toContain('content.accessibilityLabel(label, isEnabled: !label.isEmpty)')
        ->toContain('content.accessibilityHint(hint, isEnabled: !hint.isEmpty)')
        ->not->toMatch('/\{ content \}/');
})->with([
    'NativeUIBareTextInputRenderer',
    'NativeUIFilledTextInputRenderer',
    'NativeUIOutlinedTextInputRenderer',
]);

it('keeps the same field when its error is read out as the value', function (string $renderer) {
    expect(file_get_contents(dirname(__DIR__)."/resources/ios/{$renderer}.swift"))
        ->toContain('content.accessibilityValue(value, isEnabled: !value.isEmpty)');
})->with([
    'NativeUIFilledTextInputRenderer',
    'NativeUIOutlinedTextInputRenderer',
]);
