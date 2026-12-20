@verbatim
## nativephp/mobile-ui

Draws every `<native:*>` element: SwiftUI on iOS, Jetpack Compose on Android. Activate the `nativephp-mobile-ui`
skill before writing or changing a screen's Blade view; it has the element catalog, each element's traps, theming,
fonts and accessibility. For one element's full props, use the docs MCP tool `get_edge_component` (or fetch
`https://nativephp.com/docs/mobile/4/edge-components/<element>.md`).

### Rules

- The plugin must be registered (`php artisan native:plugin:register nativephp/mobile-ui`). Otherwise its elements
  (`button`, `list-item`, the inputs) throw "Unknown native element type", and `column`, `row` and `text` silently
  draw plain or blank.
- Only registered element tags exist. There is no `text-input`: use `outlined-text-input`, `filled-text-input` or
  `bare-text-input`. An unknown attribute, event or Tailwind class is dropped without an error, so check the element's
  docs instead of guessing. With `APP_DEBUG=true`, dropped Tailwind classes are logged as "NativePHP EDGE dropped
  unsupported Tailwind classes".
- Style with Tailwind classes in `class`, never `style=""`. Colours come from theme tokens (`bg-theme-primary`,
  `text-theme-on-surface`, `border-theme-outline`), which switch for dark mode by themselves; add a missing role to
  the theme rather than pasting hex. Controls (buttons, inputs, toggles) are drawn from the theme and ignore
  per-instance colours: pick a button `variant`, and restyle inputs and toggles through theme tokens.
- Bind text inputs with `native:model.debounce.300ms` or `.blur`, and also take the text `@submit` passes as the
  handler's last argument. Plain live binding can drop characters under fast typing.
- Use `<native:icon>` with names that map on both platforms, or `:ios` / `:android` enums from
  `php artisan native-ui:generate-icons`. Never emoji as icons.
- Set `a11y-label` on icon-only buttons, chips and tabs.
- Image `src` is a URL, a device file path, or a path relative to `public/` (`img/logo.png`, no leading slash).
- Long or changing collections go in `<native:list>`, `<native:lazy-stack>`, `<native:virtual-list>` or
  `<native:lazy-grid>`, with `native:key` on every row, not a `scroll-view` of hundreds of children.
- Fonts live in `resources/fonts/` (`php artisan native:font <Family>`) and appear only after a rebuild.
@endverbatim
