<?php

use Illuminate\Support\Str;

/**
 * Source checks for Android renderer fixes that have no PHP side to drive:
 * the attribute already reached the wire, and the renderer ignored it.
 */
function androidSource(string $file): string
{
    return file_get_contents(dirname(__DIR__).'/resources/android/'.$file);
}

it('sends bare text input changes through the sync-mode dispatcher, capped at max-length', function () {
    $source = androidSource('BareTextInputRenderer.kt');

    expect($source)
        ->toContain('TextInputDispatcher(')
        ->toContain('val capped = newValue.cappedTo(props.maxLength)')
        ->toContain('if (textChanged) dispatcher.onTextChanged(capped.text)')
        // Blur (and a press elsewhere) flushes held text; submit commits it first.
        ->toContain('dispatcher.onBlur(value.text)')
        ->toContain('dispatcher.onSubmit(value.text)')
        ->not->toContain('dispatchChange')
        ->not->toContain('dispatchSubmit');

    expect(androidSource('TextInputShared.kt'))
        ->not->toContain('val dispatchChange')
        ->not->toContain('val dispatchSubmit');
});

it('keeps the authored size of a stack child that is larger than the stack', function () {
    $stack = Str::between(androidSource('ContainerRenderers.kt'), 'object StackRenderer', 'object PressableRenderer');

    // Modifier.width and height cut a child down to the space there is.
    expect($stack)
        ->toContain('childMod = childMod.ownSize(')
        ->not->toContain('childMod.width(')
        ->not->toContain('childMod.height(');
});

it('puts sandboxed Android web views in their own profile when the WebView supports it', function () {
    $source = androidSource('WebviewRenderer.kt');

    expect($source)
        ->toContain('WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)')
        ->toContain('WebViewCompat.setProfile(webView, SANDBOX_PROFILE)')
        ->toContain('val cookies = isolateCookies(this) ?: CookieManager.getInstance()')
        // Clearing the shared store would sign the app's own web views out.
        ->not->toContain('removeAllCookies')
        ->not->toContain('cleared on attach');
});

it('keeps three top bar actions in the bar and the rest in an overflow menu', function () {
    $source = androidSource('NavRenderers.kt');

    expect($source)
        ->toContain('val visibleActions = actions.take(MAX_VISIBLE_ACTIONS)')
        ->toContain('val overflowActions = actions.drop(MAX_VISIBLE_ACTIONS)')
        ->toContain('private const val MAX_VISIBLE_ACTIONS = 3')
        ->toMatch('/ExpressiveMenu\(expanded = overflowExpanded.*?renderAttachedMenuItem\(action, onPress = \{ pressTopBarAction\(action, context\) \}\)/s')
        ->not->toContain('actions.take(3)');
});

it('opens only external top bar action URLs in the browser', function () {
    $source = androidSource('NavRenderers.kt');

    // App paths and app-host URLs send the press event, which PHP wires to
    // navigate for a `url` action.
    expect($source)
        ->toMatch('/if \(isExternalUrl\(url\)\) \{\s*try \{ context\.startActivity\(Intent\(Intent\.ACTION_VIEW, Uri\.parse\(url\)\)\) \} catch \(_: Exception\) \{\}\s*\} else if \(action\.onPress != 0\) \{\s*NativeElementBridge\.sendPressEvent\(action\.onPress, action\.id\)/')
        ->toContain('&& !url.contains("127.0.0.1")');
});

it('hides the custom top bar navigation icon unless PHP asks for it', function () {
    expect(androidSource('NavRenderers.kt'))
        ->toContain('props.getBool("show_navigation_icon", false)');
});

it('draws a line in dp, in the theme hairline or the dark border colour', function () {
    $source = androidSource('SimpleRenderers.kt');
    $start = strpos($source, 'object LineRenderer');
    $line = substr($source, $start);

    expect($line)
        ->toContain('node.props.getColor("dark_border_color", 0)')
        ->toContain('else theme.outlineVariant')
        ->toContain('.let { if (it > 0f) it else 1f }')
        ->toContain('strokeWidth = strokeWidth.dp.toPx()')
        ->not->toContain('0xFFE0E0E0');
});

it('honours disabled and a11y_label on attached menu rows', function () {
    $source = androidSource('ContainerRenderers.kt');
    $start = strpos($source, 'internal fun renderAttachedMenuItem');
    $row = substr($source, $start, strpos($source, 'object CanvasRenderer') - $start);

    expect($row)
        ->toContain('val isDisabled = item.props.getBool("disabled")')
        ->toContain('.clickable(enabled = !isDisabled)')
        ->toContain('val a11yLabel = item.props.getString("a11y_label", "")')
        ->toContain('if (a11yLabel.isNotEmpty()) contentDescription = a11yLabel');
});

it('parses list badge colours and swipe tints with the shared colour parser', function () {
    foreach (['ListItemRenderer.kt', 'ListRenderer.kt'] as $file) {
        expect(androidSource($file))
            ->toContain('ColorParser.parse(s, 0)')
            ->not->toContain('if (s.length != 6)');
    }
});

it('allows a carousel item spacing of 0', function () {
    expect(androidSource('CarouselRenderer.kt'))
        ->toContain('p.getFloat("item_spacing", -1f).let { if (it >= 0f) it else 8f }')
        ->toContain('p.getFloat("item_width").let { if (it > 0f) it else 200f }');
});

it('registers no component for the horizontal divider core removed', function () {
    $manifest = json_decode(file_get_contents(dirname(__DIR__).'/nativephp.json'), true);
    $types = array_column($manifest['components'], 'type');

    expect($types)->not->toContain('horizontal_divider')->toContain('divider');
});

it('sizes Android text from dark_font_size in dark mode, on leaf text and nested runs', function () {
    $source = androidSource('TextRenderer.kt');

    expect(substr_count($source, 'val darkFontSize = if (isDark) p.getFloat("dark_font_size", 0f) else 0f'))->toBe(3)
        ->and($source)
        // A size that follows a shared value comes first.
        ->toContain('val fontSize = SharedValueStore.bound("font_size", p, p.getFloat("font_size", 16f))?.coerceAtLeast(1f)')
        ->toContain('?: if (darkFontSize > 0f) darkFontSize else p.getFloat("font_size", 16f)')
        ->toContain('fontSize = if (darkFontSize > 0f) darkFontSize else p.getFloat("font_size", inherited.fontSize)');
});
