package com.nativephp.plugins.native_ui.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.sp
import com.nativephp.mobile.ui.nativerender.KeyboardFocusPolicy
import com.nativephp.mobile.ui.nativerender.NativeUINode
import com.nativephp.mobile.ui.nativerender.argbToComposeColor
import com.nativephp.plugins.native_ui.NativeUITheme
import kotlin.math.roundToInt

/**
 * Chromeless text input — Compose `BasicTextField` with no decoration.
 *
 * Counterpart to iOS's `NativeUIBareTextInputRenderer`. Use when the
 * surrounding container provides the visible chrome (chat input pill,
 * search bar, inline edit field, etc.).
 *
 * Colors default to [NativeUITheme] tokens. Unlike outlined / filled
 * (Model 3, theme-only), the bare variant accepts a per-instance
 * `color` (with optional `dark_color` companion) so callers can
 * guarantee contrast against custom-painted chrome — chat-input pills
 * with `bg-white` need a dark text color regardless of system mode.
 *   - explicit attribute:  `color="#334155"`
 *   - tailwind class on the input: `class="text-slate-700"`
 *   - dark mode: `class="text-slate-700 dark:text-slate-300"`
 */
object BareTextInputRenderer {
    @Composable
    fun Render(node: NativeUINode, modifier: Modifier) {
        val props = parseTextInputProps(node)
        val isDark = isSystemInDarkTheme()
        val theme = if (isDark) NativeUITheme.dark else NativeUITheme.light
        val customFontFamily = (if (props.fontName.isNotEmpty()) NativeUIFontResolver.resolve(LocalContext.current, props.fontName) else null)
            ?: nuiThemeDefaultFontFamily(LocalContext.current)
        val lineHeight = nuiLineHeightUnit(props.lineHeightPx, props.lineHeight, props.textSize.toFloat())

        // Per-instance color override. `color` is the light value;
        // `dark_color` is the dark companion (collector auto-maps from
        // a `dark:text-*` class). Either may be unset (0).
        val darkOverrideArgb = if (isDark) node.props.getColor("dark_color", 0) else 0
        val colorArgb = node.props.getColor("color", 0)
        val effectiveTextColor: Color = when {
            darkOverrideArgb != 0 -> argbToComposeColor(darkOverrideArgb)
            colorArgb != 0 -> argbToComposeColor(colorArgb)
            else -> theme.onSurface
        }
        val displayedTextColor = if (props.disabled) effectiveTextColor.copy(alpha = 0.6f) else effectiveTextColor

        // Placeholder follows the override too (faded by ~60%) so a
        // dark-text input on a light pill keeps a readable placeholder
        // in the same family.
        val placeholderColor = if (colorArgb != 0 || darkOverrideArgb != 0) {
            effectiveTextColor.copy(alpha = 0.6f)
        } else {
            theme.onSurfaceVariant
        }

        // Echo-prevention sync — same shape as the outlined variant, now over a
        // TextFieldValue so we own the caret. Initial caret sits at the end of
        // any pre-filled value (parity with the server-push below).
        val scope = rememberCoroutineScope()
        var value by remember { mutableStateOf(TextFieldValue(props.serverValue, TextRange(props.serverValue.length))) }
        var lastSentValue by remember { mutableStateOf(props.serverValue) }
        // Values sent to PHP whose re-render hasn't come back yet; see
        // TextEchoTracker for why `lastSentValue` alone isn't enough.
        val echoes = remember { TextEchoTracker(props.serverValue) }
        var wasFocused by remember { mutableStateOf(false) }

        // Sync-mode dispatcher, shared with the outlined and filled variants:
        // owns the live / blur / debounce decision (`sync-mode`, or the
        // `native:model` .live / .blur / .debounce modifiers) for outbound
        // change events.
        val dispatcher = remember(props.syncMode, props.debounceMs, props.onChangeCb) {
            TextInputDispatcher(
                scope = scope,
                props = props,
                nodeId = node.id,
                setLastSent = { lastSentValue = it },
                getLastSent = { lastSentValue },
                echoes = echoes,
            )
        }
        val focusRequester = rememberRegisteredFocusRequester(props.focusRef)
        val focusManager = LocalFocusManager.current

        // This field's identity in KeyboardFocusPolicy. A blur only releases
        // the policy while this field still owns it, so a late blur can't
        // clobber the field focus moved to. Released on dispose too, for a
        // field that leaves composition while focused.
        val focusToken = remember { Any() }
        DisposableEffect(focusToken) {
            onDispose { KeyboardFocusPolicy.fieldBlurred(focusToken) }
        }

        // Caret / selection reporter — independent of the direct change/submit
        // dispatchers; no-op unless `on_selection_change` is wired and the
        // field isn't secure.
        val selectionReporter = remember(props.onSelectionChangeCb, props.selectionDebounceMs, props.secure) {
            SelectionReporter(scope = scope, props = props, nodeId = node.id)
        }

        // Where the caret is drawn (`@caretChange`), for a multiline field.
        // Dormant unless `on_caret_change` is wired; see CaretReporter.
        val caretReporter = remember(props.onCaretChangeCb, props.selectionDebounceMs, props.secure, props.multiline) {
            CaretReporter(scope = scope, props = props, nodeId = node.id)
        }
        val density = LocalDensity.current.density

        // Flushes the pending caret, then any text a blur / debounce sync
        // mode is still holding. The policy runs this before a press
        // elsewhere is dispatched, so a press that reads the caret or the
        // model (picking a mention, sending a message) sees them as they are
        // now, as the outlined and filled variants do.
        val flushPending by rememberUpdatedState<() -> Unit>({
            selectionReporter.flush(value)
            dispatcher.onBlur(value.text)
        })

        LaunchedEffect(props.serverValue) {
            // An echo of an earlier keystroke must not overwrite what the user
            // has typed since, so check the whole in-flight queue, not just
            // the newest value sent.
            if (echoes.receive(props.serverValue) && props.serverValue != lastSentValue) {
                // Programmatic server push: replace text, caret where PHP's
                // `selection` says or at the end, and flush a single selection
                // event for it (deduped) rather than emitting stale pre-push
                // offsets.
                val pushed = TextFieldValue(props.serverValue, props.pushedSelection(props.serverValue))
                value = pushed
                lastSentValue = props.serverValue
                selectionReporter.flush(pushed)
                caretReporter.onValueChanged(pushed)
            }
        }

        BasicTextField(
            value = value,
            onValueChange = { newValue ->
                // Disabled fields never reach here. readOnly may still fire for
                // caret/selection moves (copy support) — persist those so the
                // selection is visible/reportable — but never accept a text edit.
                if (props.disabled) return@BasicTextField
                // `max-length` caps the text and clamps the caret into it,
                // as in the outlined and filled variants (see `cappedTo`).
                val capped = newValue.cappedTo(props.maxLength)
                val textChanged = capped.text != value.text
                if (props.readOnly && textChanged) return@BasicTextField
                value = capped
                // Text changes go through the sync-mode dispatcher.
                // Selection-only moves don't fire the change event (parity
                // with the String overload).
                if (textChanged) dispatcher.onTextChanged(capped.text)
                selectionReporter.onValueChanged(capped)
                caretReporter.onValueChanged(capped)
            },
            onTextLayout = { result -> caretReporter.onLayout(result, value) },
            // Full width by default (parity with the iOS renderer's
            // maxWidth: .infinity); an explicit width in `modifier` (FIXED
            // layout mode) still wins since it comes later in the chain.
            // onFocusChanged is Bare's blur hook (no InteractionSource here):
            // on the focused → unfocused edge, flush the pending selection,
            // then any text a blur / debounce sync mode is holding.
            // Registering with KeyboardFocusPolicy lets interactive taps
            // elsewhere honor this field's keep-focus-on-submit (mobile-air
            // #335). The unfocused call this fires on first composition is a
            // no-op there, since this field doesn't own the policy yet.
            // A field that fills its height (`fills_height`, from `h-full`)
            // takes all of it; the text scrolls inside. onSizeChanged and the
            // nested scroll connection only feed the caret reporter.
            modifier = Modifier
                .fillMaxWidth()
                .then(if (props.fillsHeight) Modifier.fillMaxHeight() else Modifier)
                .onSizeChanged { caretReporter.onSize(it.width, it.height, density) }
                .nestedScroll(caretReporter.scrollConnection)
                .focusRequester(focusRequester)
                .onFocusChanged { state ->
                    if (wasFocused && !state.isFocused) flushPending()
                    wasFocused = state.isFocused
                    caretReporter.onFocusChanged(state.isFocused)
                    if (state.isFocused) {
                        KeyboardFocusPolicy.fieldFocused(focusToken, props.keepFocusOnSubmit) { flushPending() }
                    } else {
                        KeyboardFocusPolicy.fieldBlurred(focusToken)
                    }
                }
                .then(modifier)
                .nuiContentType(props.contentType)
                .nuiAutofocus(props.autofocus),
            enabled = !props.disabled,
            readOnly = props.readOnly,
            textStyle = LocalTextStyle.current.copy(
                color = displayedTextColor,
                fontSize = props.textSize.sp,
                fontFamily = customFontFamily,
                lineHeight = lineHeight
            ),
            cursorBrush = SolidColor(
                when {
                    props.isError -> theme.destructive
                    colorArgb != 0 || darkOverrideArgb != 0 -> effectiveTextColor
                    else -> theme.primary
                }
            ),
            visualTransformation = props.visualTransformation,
            singleLine = props.singleLine,
            // Line limits were parsed (and defaulted: 5 for multiline) in
            // parseTextInputProps but never forwarded here, so a multiline
            // composer grew without bound instead of scrolling internally
            // at the cap like iOS's lineLimit(min...max). Same forwarding as
            // the filled/outlined variants.
            maxLines = props.effectiveMaxLines,
            minLines = props.minLines,
            decorationBox = { innerTextField ->
                // propagateMinConstraints as BasicTextField's own root box
                // does, so a field that fills its height still hands all of
                // it to the text.
                Box(propagateMinConstraints = true) {
                    if (value.text.isEmpty() && props.placeholder.isNotEmpty()) {
                        Text(
                            text = props.placeholder,
                            color = placeholderColor,
                            fontSize = props.textSize.sp
                        )
                    }
                    innerTextField()
                    // Sits where the scrolled text is, so the caret reporter
                    // can ask the field's own scroller to show the caret when
                    // the field gets shorter. Compose only does that when the
                    // caret moves. See CaretReporter.
                    if (props.multiline) {
                        Box(
                            Modifier
                                .matchParentSize()
                                .offset { IntOffset(0, -caretReporter.scrollPx.roundToInt()) }
                                .bringIntoViewRequester(caretReporter.bringIntoViewRequester)
                        )
                    }
                }
            },
            // Filled and Outlined pass this since day one; Bare never did, so
            // `keyboard="number"` (and the derived capitalization) were
            // silently ignored on bare inputs — the plain text keyboard
            // always came up.
            keyboardOptions = keyboardOptionsFor(props),
            keyboardActions = KeyboardActions(onAny = {
                // Flush the settled caret before the submit event fires;
                // onSubmit commits any held text first, then submits.
                selectionReporter.flush(value)
                dispatcher.onSubmit(value.text)
                // Chained focus (`next-focus`): move the keyboard to the
                // target field. A missing target is a no-op.
                if (props.nextFocus.isNotEmpty()) {
                    NativeUIFocusRegistry.request(props.nextFocus)
                } else if (!props.keepFocusOnSubmit) {
                    // Supplying KeyboardActions replaces Compose's default
                    // hide-on-Done, so dismissal is restored here to match
                    // the iOS renderer and the documented default (#335).
                    focusManager.clearFocus()
                }
            })
        )
    }
}
