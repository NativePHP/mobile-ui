<?php

use Native\Mobile\Edge\CallbackRegistry;
use Native\Mobile\UI\Elements\ButtonGroup;

it('turns the Android check off from an attribute', function (array $attrs) {
    $group = ButtonGroup::make();
    $group->applyAttributes(['options' => ['Day', 'Week']] + $attrs);

    expect($group->toArray(new CallbackRegistry)['props'])->toMatchArray(['android_check' => false]);
})->with([
    'string' => [['android-check' => 'false']],
    'bound' => [['android-check' => false]],
    'camelCase' => [['androidCheck' => 'false']],
]);

it('turns the Android check off fluently', function () {
    $group = ButtonGroup::make()->options(['Day', 'Week'])->androidCheck(false);

    expect($group->toArray(new CallbackRegistry)['props'])->toMatchArray(['android_check' => false]);
});

it('leaves the Android check to the renderer when it is not set', function () {
    $group = ButtonGroup::make();
    $group->applyAttributes(['options' => ['Day', 'Week']]);

    expect($group->toArray(new CallbackRegistry)['props'])->not->toHaveKey('android_check');
});

it('draws the selected segment check on Android only while android_check holds', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/android/ButtonGroupRenderer.kt');

    expect($source)
        ->toContain('val showCheck   = p.getBool("android_check", true)')
        ->toContain('icon = { if (showCheck) SegmentedButtonDefaults.Icon(index == selectedIndex) },');
});
