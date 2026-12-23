<?php

use Illuminate\Support\Str;
use Native\Mobile\Edge\CallbackRegistry;
use Native\Mobile\Edge\Elements\Line;

/**
 * The iOS line drew a flat 100pt stroke whatever `from` and `to` said. The
 * props below are the ones core sends, so the renderer has to read them by
 * these names.
 */
function iosLineRenderer(): string
{
    return Str::between(
        file_get_contents(dirname(__DIR__).'/resources/ios/NativeUISimpleRenderers.swift'),
        'struct NativeUILineRenderer',
        'struct NativeUIImageRenderer',
    );
}

it('reads the points core sends for from and to', function () {
    $line = Line::make();
    $line->applyAttributes(['from' => '10,20', 'to' => '200, 60']);

    expect($line->getResolvedProps(new CallbackRegistry))
        ->toBe(['from_x' => 10.0, 'from_y' => 20.0, 'to_x' => 200.0, 'to_y' => 60.0]);

    expect(iosLineRenderer())
        ->toContain('guard props.has("from_x") || props.has("to_x") else { return nil }')
        ->toContain('props.getFloat("\(end)_x", default: 0)')
        ->toContain('props.getFloat("\(end)_y", default: 0)')
        ->toContain('return (point("from"), point("to"))');
});

it('draws an iOS line between its points, in a frame that holds them and its stroke', function () {
    expect(iosLineRenderer())
        ->toMatch('/path\.move\(to: from\)\s*path\.addLine\(to: to\)\s*\}\s*\.stroke\(color, lineWidth: thickness\)\s*\.frame\(/')
        ->toContain('width: max(from.x, to.x, thickness),')
        ->toContain('height: max(from.y, to.y, thickness)')
        ->not->toContain('x: 100');
});

it('draws an iOS line without points as a full-width rule as tall as its stroke', function () {
    expect(Line::make()->getResolvedProps(new CallbackRegistry))->toBe([]);

    expect(iosLineRenderer())
        ->toMatch('/Rectangle\(\)\s*\.fill\(color\)\s*\.frame\(height: thickness\)\s*\.frame\(maxHeight: hasHeight \? \.infinity : thickness\)/');
});
