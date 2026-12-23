<?php

use Native\Mobile\Edge\Element;
use Native\Mobile\Edge\ElementRegistry;
use Native\Mobile\Edge\Elements\Column;
use Native\Mobile\Edge\NativeComponent;
use Native\Mobile\NativeServiceProvider;
use Native\Mobile\Testing\Native;
use Native\Mobile\UI\Elements\Popover;
use Orchestra\Testbench\TestCase;

uses(TestCase::class);

/**
 * A screen publishes itself one last time as it navigates away. A popover
 * still open in that frame would float over the next screen.
 */
class PopoverNavigationScreen extends NativeComponent
{
    public bool $open = true;

    public int $dismissed = 0;

    public function dismiss(): void
    {
        $this->dismissed++;
    }

    public function render(): Element
    {
        return Column::make(Popover::make()->visible($this->open)->onDismiss('dismiss'));
    }
}

beforeEach(function () {
    // Defines the extension's functions, which a screen publishes through.
    app()->register(NativeServiceProvider::class);
    ElementRegistry::swap('popover', Popover::class);
});

it('closes an open popover when its screen navigates away', function (string $method, array $args) {
    $screen = Native::test(PopoverNavigationScreen::class);

    expect($screen->tree()['children'][0]['props']['visible'])->toBeTrue();

    $screen->call($method, ...$args);

    $popover = $screen->bridge()->lastPublish()['children'][0];

    expect($popover['type'])->toBe('popover')
        ->and($popover['props']['visible'])->toBeFalse();

    // Only the frame closes it: nobody dismissed it.
    $screen->assertSet('dismissed', 0);
})->with([
    'navigate()' => ['navigate', ['/next']],
    'replace()' => ['replace', ['/next']],
    'back()' => ['back', []],
]);
