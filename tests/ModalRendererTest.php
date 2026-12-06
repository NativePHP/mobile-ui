<?php

use Native\Mobile\Edge\CallbackRegistry;
use Native\Mobile\UI\Elements\Modal;

test('applies the status bar inset before padding the Android modal close button', function () {
    $rendererPath = dirname(__DIR__).'/resources/android/ModalRenderer.kt';

    expect($rendererPath)->toBeFile();

    $renderer = file_get_contents($rendererPath);
    $closeButtonModifierPattern = '/if \(closeButton\) \{\s*Row\(\s*modifier = Modifier\s*'
        .'\.fillMaxWidth\(\)\s*'
        .'\.statusBarsPadding\(\)\s*'
        .'\.padding\(8\.dp\),/s';

    expect($renderer)
        ->toBeString()
        ->toMatch($closeButtonModifierPattern);
});

test('copies the status bar appearance of the activity to the Android modal window', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/android/ModalRenderer.kt');

    expect($renderer)
        ->toBeString()
        ->toMatch('/\(dialogView\.parent as\? DialogWindowProvider\)\?\.window/')
        ->toMatch('/val screenWindow = MainActivity\.instance\?\.window/')
        ->toMatch('/WindowCompat\.getInsetsController\(dialogWindow, dialogView\)\.isAppearanceLightStatusBars =\s*'
            .'WindowCompat\.getInsetsController\(screenWindow, screenWindow\.decorView\)\.isAppearanceLightStatusBars/');
});

test('sends no dismissal to PHP when PHP closes the iOS modal', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIModalRenderer.swift');

    expect($renderer)
        ->toBeString()
        ->toMatch('/\.fullScreenCover\(isPresented: \.constant\(node\.props\.getBool\("visible"\)\)\) \{/')
        ->not->toMatch('/onDismiss: \{/')
        ->toMatch('/Button\(action: fireDismiss\)/');
});

test('names the iOS modal without renaming its close button', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIModalRenderer.swift');

    expect($renderer)
        ->toBeString()
        ->toMatch('/\.accessibilityLabel\("Close"\)/')
        ->toMatch('/content\.accessibilityElement\(children: \.contain\)\.accessibilityLabel\(label\)/')
        ->not->toMatch('/else \{ content\.accessibilityLabel\(label\) \}/');
});

test('puts the Android modal close button at the start of its row', function () {
    $renderer = file_get_contents(dirname(__DIR__).'/resources/android/ModalRenderer.kt');

    expect($renderer)
        ->toBeString()
        ->toMatch('/\.padding\(8\.dp\),\s*(\/\/[^\n]*\n\s*)*horizontalArrangement = Arrangement\.Start,/')
        ->not->toMatch('/horizontalArrangement = Arrangement\.End/');
});

test('leaves out the close button for close_button false, and keeps the modal dismissible', function () {
    $android = file_get_contents(dirname(__DIR__).'/resources/android/ModalRenderer.kt');
    $ios = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIModalRenderer.swift');

    // Only the close row reads close_button; back and the backdrop still follow dismissible.
    expect($android)
        ->toMatch('/val closeButton = node\.props\.getBool\("dismissible", true\) && node\.props\.getBool\("close_button", true\)/')
        ->toMatch('/dismissOnBackPress = dismissible,/')
        ->and($ios)
        ->toMatch('/let closeButton = node\.props\.getBool\("dismissible", default: true\)\s*&& node\.props\.getBool\("close_button", default: true\)/')
        ->toMatch('/if closeButton \{/');
});

test('sends close-button to the wire, apart from dismissible', function () {
    $modal = Modal::make();
    $modal->applyAttributes(['visible' => true, 'close-button' => false]);

    expect($modal->getResolvedProps(new CallbackRegistry))
        ->toMatchArray(['close_button' => false])
        ->not->toHaveKey('dismissible');

    expect(Modal::make()->getResolvedProps(new CallbackRegistry))->not->toHaveKey('close_button');
});
