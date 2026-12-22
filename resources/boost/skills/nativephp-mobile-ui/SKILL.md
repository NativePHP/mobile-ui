---
name: nativephp-mobile-ui
description: "Element reference for nativephp/mobile-ui, the plugin that draws every NativePHP EDGE element. Activate when writing or changing a NativePHP screen's Blade view: layout (column, row, stack, scroll-view), text, buttons and menus, the text inputs, lists (list-item slots, swipe actions, sections), virtual and lazy collections, pager, pickers (select, date-picker, emoji-picker), sheets, modals and popovers, gestures and shapes, icons, images, theming and dark mode, custom fonts, animated layout changes, accessibility, and how elements show up in tests."
---

# nativephp/mobile-ui elements

Every built-in element is drawn by this plugin, as SwiftUI on iOS and Jetpack Compose on Android (core itself draws
`bottom-bar` on iOS). The plugin must be
registered (`php artisan native:plugin:register nativephp/mobile-ui`). Use the `native:` prefix.

This skill lists the elements and their traps. For every prop of one element, read its docs page: the docs MCP tool
`get_edge_component` with the tag, or `https://nativephp.com/docs/mobile/4/edge-components/<page>.md`. Shared layout,
style and event attributes are on the `layout` page; theming is `digging-deeper/theming`.

## Events

`@press` (alias `@tap`), `@longPress`, `@doubleTap`, `@change`, `@submit`, `@dismiss`, `@refresh`. Any element takes
`@press`, rows and columns included. The value is a public method name or `method(arg, ...)` with JSON arguments:
`select('abc')`, `remove({{ $id }})`. The element's own value comes after your arguments: the text for `@submit` and
`@change` on text inputs, a bool for checkboxes and toggles. A misspelled event attribute is dropped silently.

## Element catalog

| Tag | What it is | Docs page |
|---|---|---|
| `column`, `row`, `stack`, `spacer`, `divider` | Flex column and row, overlay stack (first child at the bottom), flexible gap, 1pt rule | `column`, `row`, `stack`, `spacer`, `divider` |
| `scroll-view` | Scrolling container; `horizontal` or `axis="both"`, `auto-scroll-to` | `scroll-view` |
| `pressable` | Tappable container with press feedback; `:menu`, `:context-menu`, `@navigate` | `pressable` |
| `text` | Text; slot or `text`. Nest `text` for inline styled runs | `text` |
| `image` | Remote or local image; `fit`, `alt`, `tint-color`, `revalidate` | `image` |
| `icon` | SF Symbol / Material icon; `name`, or `ios` + `android` | `icon` |
| `button` | Theme-styled button; `variant`, `size`, `icon`, `loading`, `:menu` | `button` |
| `button-group` | Segmented single choice; `:options`, `native:model` | `button-group` |
| `chip` | Toggleable tag; `native:model` binds `selected` | `chip` |
| `badge` | Count or text pill; `count`, `label`, `variant` | `badge` |
| `outlined-text-input`, `filled-text-input`, `bare-text-input` | Text fields (below) | `text-input` |
| `toggle`, `checkbox`, `slider` | Switch, checkbox, slider; `native:model` | `toggle`, `checkbox`, `slider` |
| `select` | Dropdown over a flat list of strings; `:options` | `select` |
| `radio-group` + `radio` | Single choice; the group holds the value, each `radio` a `value` and `label` | `radio-group` |
| `date-picker` | Date, time or both; wall-clock ISO strings | `date-picker` |
| `tab-row` + `tab` | In-screen tab strip that swaps content (not navigation) | `tab-row` |
| `progress-bar`, `activity-indicator` | Linear progress (`value` 0–1 or `indeterminate`), spinner | `progress-bar`, `activity-indicator` |
| `list` + `list-item`, `list-section`, `sticky-header`, `list-placeholder` | Native list: rows, swipe actions, pull-to-refresh, end-reached, sections | `list` |
| `lazy-stack` | Lazily drawn vertical feed; fast with constant inserts (chat, logs); no list features | `lazy-stack` |
| `virtual-list` | Only a window of a huge collection is in the tree; `:count`, `on-window-change` | `virtual-list` |
| `lazy-grid` | Lazily drawn grid; `:columns`, `gap` | `lazy-grid` |
| `carousel` | Horizontal carousel; `item-width`, `item-spacing` | `carousel` |
| `pager` (+ `pager-header`, `pager-overlay`) | Full-screen snap pager (Reels-style); vertical by default, windowed feeds | `pager` |
| `refreshable` | Any content with pull-to-refresh; `@refresh` | `refreshable` |
| `accordion` + `accordion-header`, `accordion-content` | Disclosure section; `:expanded` | `accordion` |
| `bottom-sheet` | Modal sheet from the bottom; `:visible`, `detents`, `title` | `bottom-sheet` |
| `sheet-pane` | Draggable pane that is part of the screen (maps-style) | `sheet-pane` |
| `modal` | Full-screen overlay; `:visible`, `dismissible`, morph transitions | `modal` |
| `popover` | Bubble beside an anchor; `:visible`, `placement` | `popover` |
| `emoji-picker` | The system emoji chooser; `:visible`, `@change` | `emoji-picker` |
| `gesture-area` | Drag and pinch written to `SharedValue`s, animated without PHP | `gesture-area` |
| `canvas`, `rect`, `circle`, `line` | Drawing wrapper and shape primitives | `canvas`, `shapes` |
| `path` | A line or shape from SVG path data (`d`); can draw itself in or morph with a `SharedValue` | `path` |
| `webview` | Web content; untrusted-code boundary, last resort | `web-view` |
| `top-bar` + `top-bar-action`, `bottom-nav` + `bottom-nav-item`, `fab` | Native chrome declared in the screen | `top-bar`, `bottom-nav`, `fab` |

`side-nav` exists but an inline one currently draws nothing: use the Drawer layout. `native_drawer`,
`floating_overlay` and `background_layer` are built by layouts, not written as tags. There is no `text-input`.

## Text inputs

```blade
<native:outlined-text-input class="flex-1" placeholder="New note" ref="title-input"
    native:model.debounce.300ms="title" @submit="save" />
```

- Bind with `native:model.debounce.300ms` (`.debounce` alone is 300ms) or `.blur`. Live mode syncs every keystroke
  and echoes the value back into the field, which can drop or reorder characters under fast typing.
- Take the text from `@submit` too. The handler gets it as its last argument, so a button tapped inside the debounce
  window can't save a stale value:

```php
public function save(?string $submitted = null): void
{
    $title = trim($submitted ?? $this->title);
    // ...
    $this->title = '';   // clears the field on the next render
}
```

- Useful props: `label`, `placeholder`, `supporting`, `keyboard` (text, number, decimal, email, phone, url,
  password), `content-type` (`one-time-code`, `new-password`, … for autofill), `autocapitalize`, `secure` +
  `revealable` (the in-field eye, outlined and filled only), `multiline` with `min-lines` / `max-lines`, `max-length`,
  `read-only`, `prefix` / `suffix`, `leading-icon` / `trailing-icon`, `submit-label`, `next-focus` (a `ref` to move to
  on submit), `keep-focus-on-submit`, `autofocus`, `loading`.
- Errors: with `ValidatesInput` on the screen a bound input shows its own field's message. `error-for` points it at
  another key, `is-error` forces the error state.
- When PHP rewrites the text (a picked mention), say where the caret goes with `:selection="$caret"` (code points, or
  `[$start, $end]`). It applies only when the field takes that new value. Keep the attribute on the field, null when
  there's nothing to place: on iOS a field that gains or loses it is rebuilt and the keyboard drops.
- `@selectionChange` calls `method(string $text, int $start, int $end)` (code points), coalesced natively
  (`selection-debounce-ms`, 150 by default), never for `secure`. Each event carries the full text and re-renders the
  screen, so use it only when you need the caret (typeahead, mentions).
- A `multiline` field is as tall as its lines. With `h-full` (or `fill`) it fills the height it is given and scrolls
  its own text; put it in a `flex-1` column (`flex-1` on the field itself means width in a row).
- `@caretChange` reports where a multiline field draws its caret, as a `Native\Mobile\UI\Caret` (`x`, `y`, `width`,
  `height` in points from the field's visible top-left, plus `line`, `fieldWidth`, `fieldHeight`). Literal arguments
  come first: `@caretChange="caretMoved('body')"` calls `caretMoved('body', $caret)`. On Android only
  `bare-text-input` sends it. In tests, drive it with `->moveCaretTo('body', new Caret(...))`.

## Lists

```blade
<native:list class="w-full flex-1" separator on-refresh="reload" on-end-reached="loadMore">
    @foreach ($notes as $note)
        <native:list-item :native:key="'note-'.$note->id"
            :headline="$note->title"
            :supporting="$note->pinned ? 'Pinned' : ''"
            :leadingCheckbox="$note->pinned" on-leading-change="pin({{ $note->id }})"
            trailingIconButton="trash" trailing-a11y-label="Delete" on-trailing-press="remove({{ $note->id }})"
            :trailing-actions="[['method' => 'remove('.$note->id.')', 'label' => 'Delete', 'icon' => 'trash', 'role' => 'destructive']]" />
    @endforeach
</native:list>
```

- Text: `headline`, `supporting`, `overline`, and colours `headlineColor` / `supportingColor`. A row can't strike
  through or change the weight of its headline; build that row yourself from `row` + `text`.
- Leading slot, pick one: `leadingIcon`, `leadingCheckbox`, `leadingRadio`, `leadingMonogram`, `leadingAvatar`,
  `leadingImage`; changes go to `on-leading-change`. Trailing slot, pick one: `trailingIcon`, `trailingText`,
  `trailingCheckbox`, `trailingSwitch`, `trailingIconButton`; changes go to `on-trailing-change`, the icon button's
  press to `on-trailing-press`. `:trailing-menu` opens a menu from the trailing edge.
- Slot props are camelCase. Swipe actions are kebab only (`:trailing-actions`, `:leading-actions`): arrays of
  `method`, `label`, `icon` (or `ios` + `android`), `tint`, `role` (`destructive` is red). `on-swipe-delete` is the
  one-action shortcut. Callbacks are kebab (`on-leading-change`).
- Swipe actions work on rows directly under `<native:list>` or a `<native:list-section>`. A `horizontal` list has no
  swipe actions or separators.
- `<native:list-section header="Fruits" footer="2 items">` groups rows and turns the list inset-grouped (`plain`
  keeps it flat). `<native:sticky-header>` pins a row while scrolling, only in a list without sections.
  `<native:list-placeholder>` holds a row's place while it loads (`on-visible-range` tells you what's on screen).
- `revalidate` on a row makes a remote `leadingAvatar` / `leadingImage` follow HTTP caching (see Images).
- Choosing a collection: `list` for rows with list features; `lazy-stack` for feeds that take constant inserts;
  `virtual-list` for thousands of rows (only a window is in the tree); `lazy-grid` for grids. Give every child a
  stable `native:key` (a domain id, not the loop index).

## Choosing and picking

- `native:model` works on `toggle`, `checkbox`, `chip`, `slider`, `select`, `radio-group`, `button-group`,
  `tab-row`, `date-picker` and the text inputs. Not on `accordion`: bind `:expanded` and
  `@change="__syncProperty('open')"`.
- `select`, `button-group`: `:options` is a flat list of strings. `select` binds the chosen string; `button-group` and
  `tab-row` bind the selected index as an int. `slider` sends a float, `radio-group` a string.
- `date-picker`: `mode` date (default), time or datetime. Values are wall-clock ISO strings (`2026-07-25`, `14:30`,
  `2026-07-25T14:30`), fine for `Carbon::parse()`; `value`, `min`, `max` also take a `DateTimeInterface`. `min` / `max`
  throw in time mode, and `native:model` modifiers throw: a picker commits on selection. `picker-style` compact,
  inline or wheel. `timezone` (IANA) picks the calendar without changing the value; `locale` is display only.
  `clearable` adds the X that sends `''`. `title`, `confirm-label`, `cancel-label` are Android dialog chrome: pass
  translated strings.
- `emoji-picker :visible="$open" @change="react" @dismiss="close"` opens the system chooser and stays open until PHP
  sets `visible` false. Validate the emoji before sending it on.

## Buttons and menus

Docs: `edge-components/button`, `edge-components/menus`.

- `variant`: `primary`, `secondary`, `destructive`, `success`, `accent`, `ghost`, or any theme token name
  (`variant="brand"` fills with that token, label in its `on-` token). `size` sm, md, lg. `icon` / `icon-trailing`,
  per platform `ios-icon`. `loading` shows a spinner and blocks presses.
- For a fully custom tap target use `<native:pressable>`; buttons, toggles and checkboxes are theme-coloured by design.
- Menus are `NavAction` arrays attached by attribute: `:menu` on a button or pressable (a tap opens it instead of
  `@press`), `:context-menu` on a pressable (long press; a tap still presses), `:trailing-menu` on a list item.

```php
use Native\Mobile\Edge\Layouts\Builders\NavAction;

$menu = [
    NavAction::make('export')->icon('square.and.arrow.up')->label('Export')->press('export'),
    NavAction::divider(),
    NavAction::make('delete')->icon('trash')->label('Delete')->press('delete')->destructive(),
];
```

## Overlays

- `bottom-sheet`: `:visible`, `@dismiss`, `detents` small, medium, large, full, fit or a fraction, comma-separated
  (`fit,large`). `title` puts the system close button in the sheet's bar on iOS; don't draw your own title row.
  `permanent`, `background-interaction` (iOS).
- `sheet-pane`: part of the screen's layout, dragged between `detents` (points or `fit`). Store the settled `detent`
  from `@change` and bind it back.
- `modal`: full screen; `dismissible`, `transition`, `morph-from` / `morph-to`.
- `popover`: bubble beside its anchor while `:visible`; `placement` top (default) or bottom (anything else throws). It draws nothing itself:
  lay it over the anchor in a stack with `class="absolute top-0 bottom-0 left-0 right-0"`, next to (not inside) a
  pressable. `@dismiss` is a tap outside; close it from PHP after a choice.
- A bottom sheet closes itself when the screen navigates away; set a modal's or popover's `visible` false yourself
  before navigating.

## Layout

- Supported Tailwind is a subset (layout, spacing, sizing, flex, position, colour, border, radius incl. per-corner,
  shadow, opacity, typography, gradients, `dark:`); `scale-*` isn't. Arbitrary values are in points: `p-[18]`,
  `top-[120]`. `TailwindParser::parse('the-class')` returning `[]` means unsupported.
- An empty `column` draws nothing, background included. Use `<native:rect />` for a solid fill or scrim.
- In a `column` or `row`, opposing insets stretch an absolute child. In a `stack` they don't: use
  `absolute top-0 left-0 w-full h-full`.
- An absolute child with a fixed size keeps it in a smaller parent and hangs over the edge. Clip it with
  `overflow-hidden` on the parent; on Android a corner radius alone doesn't clip children. A roll of digits is an
  `absolute top-0 left-0 h-[1180]` column (its full height) moved by `:translate-y` in an `overflow-hidden` box: as a
  plain child Android squeezes it into the box.
- Put `aspect-[3/4]` on the container of a remote image and give the image `w-full h-full`.
- `justify-between` / `around` / `evenly` need a bounded size on the container.
- Pin composers and inputs in `<native:bottom-bar>`; never add manual keyboard padding.
- Add `safe-area` only to screens with no top bar, bottom nav or layout.

### Animating layout changes

`animate-layout` on a container (column, row, scroll-view, list) animates what changes between renders: kept children
slide to their new place, new ones fade in, removed ones fade out. Children are matched by `native:key`, so key them
with a stable id and keep the container's own key the same. Text- or style-only changes aren't animated. Follows
Reduce Motion on iOS and the animator scale on Android. Set its timing with `layout-duration` (ms), `layout-easing`
and `layout-delay`. In PHP: `->animateLayout(ms: 300)`. To choose how children come and go, give them `enter` and
`exit` (see Animations and gestures in the `nativephp-mobile` skill).

```blade
<native:scroll-view animate-layout :auto-scroll-to="$focusIndex" :auto-scroll-token="$focusRequest" auto-scroll-animated>
    @foreach ($rows as $row)
        <native:column :native:key="'row-'.$row->id">...</native:column>
    @endforeach
</native:scroll-view>
```

## Images

- `src` is a remote URL, a device file path (`/var/mobile/…/photo.jpg`, as the camera and gallery hand you), or a
  path relative to the app's `public/` directory (`img/logo.png`). A leading slash means a device path, not the
  public root. The same applies to `leadingAvatar` / `leadingImage`.
- Remote images are cached on disk and a URL is treated as immutable (on iOS, except `Cache-Control: no-store`). If a URL's
  content changes, give it a new URL (add a version). Where you can't, add `revalidate` (`image`, `list-item`,
  `pager`'s placeholders, or `->setProp('revalidate', true)`). `revalidate` isn't applied on `streamView()` screens
  in released versions of nativephp/mobile yet.

## Icons

- `name` takes an SF Symbol or Material name; common names (`home`, `settings`, `plus`, `edit`, `trash`, `search`,
  `star`) map on both platforms. A name with no mapping draws nothing on the other platform (`checkmark.seal`
  has no Android icon): when in doubt pass both, `ios="checkmark.seal.fill" android="verified"`.
- Typed enums: `php artisan native-ui:generate-icons` writes `App\Icons\Ios` and `App\Icons\Android`
  (`--refresh-material` fetches the latest Material catalog). Use them as `:ios="Ios::House" :android="Android::Home"`
  after `@use('App\Icons\Ios')`, or fluently `Icon::make(ios: Ios::House, android: Android::Home)`.
- Size with `:size="20"`, colour with `class="text-theme-primary"` or `color="#RRGGBB"`.

## Theming and colours

`config/native-ui.php` (`php artisan vendor:publish --tag=native-ui-config`) holds the theme under `'theme'`:

```php
'theme' => [
    'light' => [
        'primary'   => 'violet-600',      // Tailwind palette name
        'secondary' => 'fuchsia-500/70',  // with opacity, for a tonal fill
        'surface'   => '#F8FAFC',
        'accent'    => '#00AAA680',       // CSS #RRGGBBAA
    ],
    'dark' => [ /* same roles; derived when left out */ ],
],
```

- Colour classes, theme tokens, `bg-[#…]` and this plugin's colour props (on `list-item`, `progress-bar`,
  `activity-indicator`, inputs, `list`, `pager`) take palette names, `white` / `black` / `transparent`, CSS hex
  (`#RRGGBBAA` for alpha, never Android's `#AARRGGBB`) and opacity modifiers (`red-300/20`, `bg-theme-primary/15`).
- The colour props of core's `text`, `icon` and `image` (`color`, `tint-color`) are passed through raw: give them
  `#RRGGBB` hex only, or use a `text-*` / `text-theme-*` class instead.
- The token map is open: add `success`, `warning`, `brand` … to both blocks and `bg-theme-brand` works at once.
  `success` / `on-success` and `outline-variant` are built in.
- Disabled controls use `surface-variant` (fill) and `on-surface-variant` (label); tune those, not each control.
- `outlined-text-input` has no fill. Declare `input-fill` / `on-input` to give fields one; don't repurpose `surface`.
- In PHP (chrome builders, dynamic styling) read tokens with `theme('primary')`, never `config()` paths or hex.

## Fonts and type

- Drop `.ttf` / `.otf` / `.ttc` into `resources/fonts/` and use the file name: `font="Inter-Bold"` on `text`,
  `button` and the inputs (`->font('Inter-Bold')`). New files need a rebuild (`native:run`). An unknown name falls back
  to the system font.
- `php artisan native:font Inter` downloads a Google Fonts family into `resources/fonts/` (no API key). Styles are
  picked interactively; a non-interactive run fetches Regular. Flags: `--default` (make it the app-wide default),
  `--force`, `--reset` (remove bundled fonts, default back to System), `--clear-cache`.
- Aliases in `config/native-ui.php`: `'fonts' => ['default' => 'Inter-Regular', 'accent' => 'DynaPuff-Regular']`.
  `default` applies app-wide, chrome included; a per-element `font` or `font-serif` / `font-mono` still wins.
- Weights: bundle each weight's file and reference `Inter-Regular` or the family `Inter`; `font-*` classes then pick
  the matching file. A face that names its weight (`Inter-Bold`) draws as-is; a lone static file can't change weight.
- `leading-*` is space between lines: no effect on one line, and iOS can't tighten below the font's natural line
  height. `max-lines="1" min-scale="0.5"` shrinks a value to fit one line.

## Accessibility

- Set `a11y-label` on icon-only buttons, chips and tabs. Icons are silent without one; give a label only when the icon
  carries meaning. `alt` on meaningful images. `trailing-a11y-label` labels a list item's trailing button.
- Renderers don't all read every prop. `text` and `image` read neither `a11y-label` nor `a11y-hint` (use `alt` on
  images); `list-item` reads neither (only `trailing-a11y-label`); Android `bare-text-input` reads none. `icon`,
  `badge`, `tab-row`, `modal`, `popover`, `progress-bar`, `bottom-sheet`, `activity-indicator`, `button-group`,
  `emoji-picker`, and on iOS `carousel`, `pager` and the bars ignore `a11y-hint`. Don't rely on a hint for essential
  information.
- Text follows the system font size on both platforms; don't build layouts that break at larger sizes.

## In tests

- Node types in `Native::test(...)->tree()` and `assertElement()` are snake_case: `list_item`, `outlined_text_input`.
  A list item's checkbox state is `props.leading_checked`; fills are `style.bg_color`.
- `assertSee()` finds headlines and swipe action labels. `press('remove(5)')` fires whatever callback was registered
  for that expression. Add `ref` to elements a test targets.
- Pickers: `pickDate()`, `pickTime()`, `pickDateTime()`, `clearPicker()`, then `assertPicker()`,
  `assertPickerValue()`, `assertPickerEmpty()`. Emoji picker: `->select('react', '👍')`, `->dismissSheet('close')`.
