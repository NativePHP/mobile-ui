<?php

it('takes touches over the whole gesture area, not only where its children are laid out', function () {
    $source = file_get_contents(dirname(__DIR__).'/resources/ios/NativeUIGestureAreaRenderer.swift');

    expect($source)->toMatch('/maxWidth: bounds\.enabled \? nil : \.infinity,\s*maxHeight: bounds\.enabled \? nil : \.infinity,\s*alignment: \.topLeading\s*\)\s*\.contentShape\(Rectangle\(\)\)/');
});
