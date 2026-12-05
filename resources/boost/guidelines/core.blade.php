## nativephp/mobile-ui

Native UI components for NativePHP Mobile. Every element renders as a real
platform primitive — Material3 on Android, SwiftUI on iOS — not a webview
widget. Elements are declared in Blade with `<native:*>` tags or built
programmatically with the fluent `Native\Mobile\UI\Elements\*` API; both
paths serialize to the same wire tree.

### Core rules

- Activate the `nativephp-mobile-ui` skill when writing a screen's view. It lists each element's props and
  events, list-item swipe actions, and the text input traps.
- Text fields are `outlined-text-input`, `filled-text-input` and `bare-text-input`. There is no `text-input`.
  Bind them with `native:model.debounce.300ms` and also read the text `@submit` passes as the handler's last
  argument; live binding can drop characters under fast typing.
- `<native:list-item>` props are camelCase as written (`leadingCheckbox`, `trailingIconButton`). Swipe actions
  only work on list items that are direct children of `<native:list>`.
- Visual styling is theme-driven ("Model 3"): buttons, inputs, toggles, and
  other controls take their colors, radii, and typography from the theme
  (`Native\Mobile\UI\Theme`). Use semantic props like `variant="primary"`
  instead of per-instance colors — per-instance visual overrides on these
  controls are intentionally ignored.
- Bind state with `native:model="property"` (works on toggle, checkbox, chip,
  slider, select, radio-group, button-group, tab-row, and the text inputs).
  Use `.live` / `.blur` / `.debounce.Xms` modifiers to control sync frequency.
- Wire callbacks with event attributes (`@tap`, `@change`, `@submit`,
  `@dismiss`) pointing at public methods on the component.
- `<native:popover :visible="$open" @dismiss="close">` floats its children
  in a bubble beside the spot it's laid over: above by default
  (`placement="bottom"` for below), on the other side when there's no room.
  It draws nothing itself, so lay it over its anchor in a stack with
  `class="absolute top-0 bottom-0 left-0 right-0"`, next to (not inside) a
  pressable. Close it from PHP after a choice; `@dismiss` is a tap outside.
- Image sources — `<native:image src>`, and `leadingAvatar` / `leadingImage`
  on `<native:list-item>` — all resolve the same way: a remote URL
  (`https://…`), a device file path (`/var/mobile/…/photo.jpg`, what the
  camera and gallery hand you), or a RELATIVE path, which resolves against the
  app's `public/` directory on device — `src="img/logo.png"` renders
  `public/img/logo.png`. Unlike the web, a leading slash means a device
  filesystem path, NOT the public root: write `img/logo.png`, never
  `/img/logo.png`.
- Remote images are cached on disk and a URL is treated as immutable: once
  downloaded it's shown from the cache without asking the server again, even
  after its `max-age` runs out (responses sent with `Cache-Control: no-store`
  are never cached). Both platforms work this way. If a URL's content changes
  (an avatar at a fixed path), give it a new URL (add a version or hash).
  Where you can't, add `revalidate` to follow the server's HTTP caching
  instead: `<native:image src="…" revalidate />`, `<native:list-item
  leadingAvatar="…" revalidate />` (its avatar or `leadingImage`), or
  `<native:pager revalidate>` (its `placeholders`). From PHP it's
  `->setProp('revalidate', true)` on the element. On a `streamView()` screen
  it needs a nativephp/mobile newer than 4.8.0.
- Text inputs also take `@selectionChange` for caret / selection reporting:
  the handler is called as `method(string $text, int $selectionStart, int
  $selectionEnd)` with offsets in Unicode code points (`start === end` for a
  plain caret). Events are coalesced natively (150ms default; tune with
  `selection-debounce-ms`). Never fired on `secure` inputs. Use it for
  typeahead / mention triggers where `@change` can't tell you *where* the
  user is typing.
- Each `@selectionChange` event carries the FULL current text and costs a
  component re-render, independent of the `native:model` sync mode — don't
  reach for it when plain `@change` would do.
- `@caretChange` on a multiline input says where its caret is DRAWN, for
  placing an overlay by it: type the handler's parameter as
  `Native\Mobile\UI\Caret` (`x`, `y`, `width`, `height` in points from the
  top-left of the field's visible area, scrolling taken off, plus `line`,
  `fieldWidth`, `fieldHeight`). Coalesced like `@selectionChange`, sent only
  while focused. On Android only `bare-text-input` sends it.
- A multiline input with `h-full` (or `fill`) fills the height it's given and
  scrolls its own text, instead of being as tall as its lines. `flex-1` on the
  field doesn't do it; put the `h-full` field in a `flex-1` column.
- To put the caret somewhere when PHP rewrites a field's text (say after
  swapping an "@query" for a picked "@handle "), bind `:selection="$caret"`
  (or `[$start, $end]`) in the same code-point offsets. The field only reads
  it when it takes a new value from PHP, so it never fights the user's
  typing; without it the caret goes to the end. Keep the attribute on the
  field and pass null when there's nothing to place, or iOS rebuilds the
  field and drops the keyboard.
- Add `revealable` alongside `secure` for the in-field eye that lets the user
  check what they typed. It is native-only — tapping it never round-trips to
  PHP and never touches the bound value — so don't hand-roll a Show / Hide
  button bound to a component property. Honored on `outlined-text-input` and
  `filled-text-input`; `bare-text-input` draws no chrome, so supply your own
  control there.
- `<native:date-picker>` handles dates, times, and both. Set `mode` to
  `date` (default), `time`, or `datetime`. Values are always wall-clock ISO
  strings — `2026-07-25`, `14:30`, `2026-07-25T14:30` — never offsets or
  epoch numbers, so they feed straight into `Carbon::parse()`. `value`,
  `min`, and `max` also accept any `DateTimeInterface`.
- On the picker, `timezone` (IANA) names the calendar the user picks in and
  never rewrites the value; `locale` (BCP-47) is display-only. Use
  `picker-style` = `compact` (default) / `inline` / `wheel` (NOT `display`,
  which is flex/layout display). `title`,
  `confirm-label`, and `cancel-label` are Android-only dialog chrome — pass
  translated strings. `min`/`max` are NOT supported for `mode="time"` (they
  throw), and sync-mode modifiers (`native:model.blur`) throw too — a picker
  always commits on selection.
- Add `clearable` for the X inside a compact picker that holds a value. Tapping
  it sends `''` to `@change` / `native:model`, so don't hand-roll a Clear
  button beside the picker; pass a translated `clear-label` for its
  screen-reader label.
- In tests, drive pickers with the `pickDate()` / `pickTime()` /
  `pickDateTime()` / `clearPicker()` macros and assert with
  `assertPicker()` / `assertPickerValue()` / `assertPickerEmpty()`.
- `<native:emoji-picker :visible="$open" @change="react" @dismiss="close" />`
  opens the platform's own emoji chooser (the emoji keyboard on iOS,
  Jetpack's `EmojiPickerView` in a sheet on Android) instead of a hand-drawn
  grid. `@change` gets each emoji as a string; it stays open until PHP sets
  `visible` false, so close it there for a one-off pick. Check the emoji
  before you send it on: it can carry skin tones or be newer than your
  server knows. In tests, `->select('react', '👍')` picks and
  `->dismissSheet('close')` closes it.

@verbatim
<code-snippet name="Declaring native elements in Blade" lang="blade">
<native:column class="gap-4 p-4">
    <native:outlined-text-input label="Email" native:model.blur="email" />
    <native:outlined-text-input label="Message" native:model="message" @selectionChange="onCaretMove" />
    <native:date-picker label="Starts" mode="datetime" native:model="startsAt" />
    <native:toggle label="Notifications" native:model="notify" />
    <native:button variant="primary" @tap="save">Save</native:button>
</native:column>
</code-snippet>
@endverbatim

### Theming & colors

- Everywhere a color is authored — theme tokens in `config/native-ui.php`,
  element color props (`->color()`, `headline-color`, badge `color`, swipe
  `tint`), and arbitrary-value classes (`bg-[#…]`) — the same grammar applies:
  - Tailwind palette names: `red-300`, `orange-800`
  - Special names: `white`, `black`, `transparent`
  - CSS hex: `#F00`, `#B91C1C`, and with alpha `#8B5CF680` (#RRGGBBAA order)
  - Opacity modifiers on any of the above: `red-300/20`, `#8B5CF6/50`
- Alpha-bearing hex is always authored in CSS `#RRGGBBAA` order; PHP converts
  to the native wire order — never hand-author Android-style `#AARRGGBB`.
- Dark mode: theme tokens carry a `dark` block (auto-derived when omitted),
  and `bg-theme-*` / `text-theme-*` / `border-theme-*` classes emit both
  modes automatically. This works for Blade-declared AND programmatically
  built elements (`Element->class()`).
- The theme token map is open-ended: add any semantic role your design
  needs (`success`, `warning`, `outline-variant`, …) to both `light` and
  `dark` blocks and the matching `*-theme-*` classes resolve immediately —
  never fall back to hardcoded hex for a missing role.
- `success`/`on-success` and `outline-variant` are first-class tokens: the
  native theme stores parse them (with fallbacks), and `variant="success"`
  works on `<native:button>` and `<native:badge>` for confirm / "safe to
  proceed" actions — prefer it over green hex or misusing `primary`.
- Theme classes accept opacity modifiers like every other color class:
  `bg-theme-primary/15` is the tonal-fill idiom (alpha applies to the dark
  companion too).
- In PHP — layout chrome builders (`->activeColor()`, `->backgroundColor()`),
  dynamic styling — read tokens with the appearance-aware `theme()` helper
  (`theme('primary')`) instead of raw `config()` paths or pasted hex.
- Disabled controls use the `surface-variant` (fill) + `on-surface-variant`
  (label) tokens on both platforms — tune disabled contrast by adjusting
  those two tokens, not per-component.
- `outlined-text-input` has NO fill by default — its box is transparent, so on
  a colored screen it stops reading as a field. Declare the optional
  `input-fill` / `on-input` token pair to give it one; `on-input` recolors
  everything drawn inside the box. Do not reach for `surface` / `surface-variant`
  for this, or every card moves with the field.
- `<native:toggle>` draws a switch that is on in `primary`. iOS always draws
  its knob white, so when `primary` is too light to show it (often in the
  `dark` block), iOS falls back to its default green. Declare the optional
  `toggle` token for the switch's own color instead of changing `primary`.
- Buttons render their variant token solid; for a softer tonal fill set
  opacity on the token itself (e.g. `'secondary' => 'fuchsia-500/70'`).
- `<native:icon>` accepts platform enum overrides as attributes —
  `:ios="Ios::House"` / `:android="Android::Home"` — matching the
  programmatic `Icon::make(ios: …, android: …)`.

@verbatim
<code-snippet name="Theme tokens accept the full color grammar" lang="php">
// config/native-ui.php
'light' => [
    'primary'   => 'violet-600',      // tailwind palette name
    'secondary' => 'fuchsia-500/70',  // with opacity → tonal fills
    'surface'   => '#F8FAFC',         // plain hex
    'accent'    => '#00AAA680',       // CSS alpha hex (#RRGGBBAA)
],
</code-snippet>
@endverbatim

### Typography

- **Custom fonts.** Drop `.ttf`/`.otf`/`.ttc` files into the app's
  `resources/fonts/` and reference one by its filename (minus extension) with
  the `font` attribute: `font="Inter-Bold"` for `resources/fonts/Inter-Bold.ttf`.
  Works on `<native:text>`, `<native:button>`, and the text inputs; also fluent
  as `->font('Inter-Bold')`. The build's `copy_assets` hook bundles the files
  (iOS registers them by PostScript name, Android loads from `assets/fonts/`);
  an unresolved name falls back to the system font. Font size/weight still come
  from `text-*` / `font-*` classes and the theme.
- **Downloading fonts.** `php artisan native:font Lobster` (or
  `native:font "Rock Salt"`) downloads one Google Fonts family into
  `resources/fonts/` with ready-to-use token names — no API key. Interactively
  pick styles; non-interactively only Regular is fetched when available.
  Useful flags: `--default` (set as app-wide default), `--force` (overwrite
  files / skip reset confirm), `--clear-cache`, `--reset` (wipe bundled fonts
  when present and restore `fonts.default` to `System`).
- **Font aliases + app-wide default.** Name fonts semantically in
  `config/native-ui.php`: `'fonts' => ['default' => 'Inter-Regular',
  'accent' => 'DynaPuff-Regular']`. Use an alias anywhere a font token works
  (`font="accent"`, chrome `->font()`, layout `$font`); the `default` alias
  applies app-wide (superseding the older `font-family` token). Per-element
  `font` attributes and `font-serif`/`font-mono` classes still win over the
  default. `native:font Inter --default` sets it for you.
- **Line height (leading).** `leading-none|tight|snug|normal|relaxed|loose`
  (unitless multipliers of the font size), plus arbitrary `leading-[1.4]`
  (multiplier) and `leading-[24px]` (absolute). Applies to `<native:text>` and
  the text inputs; button labels are single-line so it has no visible effect
  there. Only affects multi-line text. iOS caveat: SwiftUI's `Text` only exposes
  additive line spacing, so *increasing* leading (`relaxed`/`loose`, or a large
  `leading-[…px]`) is exact, but tightening below the font's natural line height
  (`none`/`tight`) is limited — measured against the actual font, so custom
  fonts aren't over-spaced. Android is exact both ways.
- **Shrink to fit.** `min-scale` (0–1) on `<native:text>` lets text that is
  too wide for its lines shrink, down to that share of its size, before it
  truncates. Pair it with `max-lines="1"` to keep a value like a big number on
  one line at large system text sizes: `max-lines="1" min-scale="0.5"`. On
  Android, text with inline runs keeps its size.

@verbatim
<code-snippet name="Custom font + line height" lang="blade">
<native:text font="Inter-Bold" class="text-2xl">Heading</native:text>
<native:text class="text-base leading-relaxed">
    A comfortably-spaced paragraph that wraps across several lines.
</native:text>
</code-snippet>
@endverbatim

### Accessibility

Screen-reader support rides on two props that every element accepts:
`a11y-label` (what VoiceOver / TalkBack announces; maps to
`accessibilityLabel` on iOS and `contentDescription` on Android) and
`a11y-hint` (supplementary usage guidance, read after the label; maps to
`accessibilityHint` on iOS and is appended to the content description on
Android). Both are also available fluently as `->a11yLabel()` / `->a11yHint()`.

- ALWAYS set `a11y-label` on icon-only buttons, chips, and tabs — with no
  visible text there is nothing for the screen reader to announce.
- Icons are decorative by default: an `<native:icon>` without `a11y-label` is
  silent to screen readers. Give it a label only when the icon itself carries
  meaning.
- Use `alt` on `<native:image>` for meaningful images; omit it for purely
  decorative ones.
- Use `a11y-hint` sparingly, for supplementary guidance the label doesn't
  cover ("Double-tap to reorder"). Never repeat the label in the hint.
- List items with a trailing icon button take `trailing-a11y-label` to label
  that button separately from the row, and `on-trailing-press` for its handler.
- Text scales with the user's system font size on both platforms
  automatically — don't hardcode layouts that break at larger type sizes.

@verbatim
<code-snippet name="Accessible icon-only controls" lang="blade">
<native:button icon="trash" a11y-label="Delete draft" a11y-hint="Deletes the draft permanently" @tap="deleteDraft" />
<native:icon name="checkmark.seal" a11y-label="Verified" />
<native:list-item headline="Team meeting" trailingIconButton="ellipsis" trailing-a11y-label="More options" />
<native:list-item headline="Buy milk" trailingIconButton="trash" trailing-a11y-label="Delete" on-trailing-press="deleteTodo({{ $todo->id }})" />
</code-snippet>
@endverbatim

@verbatim
<code-snippet name="Fluent a11y API" lang="php">
use Native\Mobile\UI\Elements\Button;

Button::make()
    ->icon('plus')
    ->a11yLabel('Add item')
    ->a11yHint('Adds a new item to the list')
    ->onPress('addItem');
</code-snippet>
@endverbatim
