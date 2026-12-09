package com.nativephp.plugins.native_ui.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import android.content.Context
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.nativephp.mobile.ui.nativerender.KeyboardFocusPolicy
import com.nativephp.mobile.ui.nativerender.NativeUIBridge
import com.nativephp.mobile.ui.nativerender.NativeUINode
import com.nativephp.mobile.ui.nativerender.argbToComposeColor
import com.nativephp.plugins.native_ui.NativeUITheme

object TextRenderer {
    @Composable
    fun Render(node: NativeUINode, modifier: Modifier) {
        // A text node with child text runs composes them into ONE wrapping
        // AnnotatedString (inline bold/colored runs, inline-code chips via a
        // SpanStyle background). A leaf text keeps the original path below.
        if (node.children.any { it.type == "text" }) {
            RenderComposed(node, modifier)
        } else {
            RenderLeaf(node, modifier)
        }
    }

    @Composable
    private fun RenderLeaf(node: NativeUINode, modifier: Modifier) {
        val p = node.props
        val text = applyTransform(p.getString("text"), p.getInt("text_transform"))
        val fontSize = p.getFloat("font_size", 16f)
        val fontWeight = resolveFontWeight(p.getInt("font_weight"))
        val fontStyle = resolveFontStyle(p.getInt("font_style"))
        val fontName = p.getString("font_name")
        val customFamily = if (fontName.isNotEmpty()) NativeUIFontResolver.resolve(LocalContext.current, fontName) else null
        val fontFamily = customFamily
            ?: resolveFontFamily(p.getInt("font_family"))
            ?: nuiThemeDefaultFontFamily(LocalContext.current)
        val letterSpacingEm = p.getFloat("letter_spacing", 0f)
        val outlineWidth = p.getFloat("text_outline", 0f)
        val density = LocalDensity.current.density
        val lineHeight = nuiLineHeightUnit(p.getFloat("line_height_px", 0f), p.getFloat("line_height", 0f), fontSize)
        val maxLines = p.getInt("max_lines")
        val minScale = p.getFloat("min_scale", 1f)
        val textAlign = resolveTextAlign(p.getInt("text_align"))

        val isDark = isSystemInDarkTheme()
        val darkColor = if (isDark) p.getColor("dark_color", 0) else 0
        // default to 0 (unset) so text without
        // an explicit color class takes the theme's onSurface, which follows
        // the system dark mode. The vendor default of pure black was invisible
        // on dark surfaces — the same defect the iOS renderer had.
        val textArgb = if (darkColor != 0) darkColor else p.getColor("color", 0)
        val theme = if (isDark) NativeUITheme.dark else NativeUITheme.light

        val isUnderline = p.getInt("underline") == 1
        val isLineThrough = p.getInt("line_through") == 1
        val darkDeco = if (isDark) p.getColor("dark_decoration_color", 0) else 0
        val decoArgb = if (darkDeco != 0) darkDeco else p.getColor("decoration_color", 0)
        val hasCustomDecoColor = decoArgb != 0 && (isUnderline || isLineThrough)

        val textDecoration = resolveDecoration(
            underline = if (hasCustomDecoColor) 0 else p.getInt("underline"),
            lineThrough = if (hasCustomDecoColor) 0 else p.getInt("line_through"),
        )

        var layoutResult by remember { mutableStateOf<TextLayoutResult?>(null) }

        Text(
            text = text,
            modifier = modifier.drawWithContent {
                drawContent()
                val layout = layoutResult
                if (hasCustomDecoColor && layout != null) {
                    val decoColor = argbToComposeColor(decoArgb)
                    val strokeWidth = 1.25f * density
                    for (line in 0 until layout.lineCount) {
                        val left = layout.getLineLeft(line)
                        val right = layout.getLineRight(line)
                        if (isUnderline) {
                            val y = layout.getLineBottom(line) - (strokeWidth * 1.5f)
                            drawLine(decoColor, Offset(left, y), Offset(right, y), strokeWidth)
                        }
                        if (isLineThrough) {
                            val y = (layout.getLineTop(line) + layout.getLineBottom(line)) / 2f
                            drawLine(decoColor, Offset(left, y), Offset(right, y), strokeWidth)
                        }
                    }
                }
            },
            onTextLayout = { layoutResult = it },
            color = if (textArgb != 0) argbToComposeColor(textArgb) else theme.onSurface,
            // `min-scale`: text too wide for its lines shrinks, down to this
            // share of its size, before it truncates. It takes over from
            // `fontSize`, which stays the largest size.
            autoSize = if (minScale < 1f) TextAutoSize.StepBased(minFontSize = (fontSize * minScale).sp, maxFontSize = fontSize.sp) else null,
            fontSize = fontSize.sp,
            fontWeight = fontWeight,
            fontStyle = fontStyle,
            textDecoration = textDecoration,
            letterSpacing = if (letterSpacingEm != 0f) letterSpacingEm.em else TextUnit.Unspecified,
            textAlign = textAlign,
            maxLines = if (maxLines > 0) maxLines else Int.MAX_VALUE,
            overflow = TextOverflow.Ellipsis,
            // Android adds extra "font padding" above/below glyphs by default,
            // which shifts text within its box — so it doesn't vertically center
            // against icons (e.g. the X engagement row) and reads looser than
            // iOS. Disable it and trim line-height padding so text hugs its
            // glyphs like iOS.
            // fontFamily lives here (not as a loose param) so it's guaranteed to
            // survive into the final TextStyle.
            style = TextStyle(
                fontFamily = fontFamily,
                lineHeight = lineHeight,
                // `text-outline`: the glyphs' outline alone, in the text colour.
                drawStyle = if (outlineWidth > 0f) Stroke(width = outlineWidth * density) else null,
                platformStyle = PlatformTextStyle(includeFontPadding = false),
                lineHeightStyle = LineHeightStyle(
                    alignment = LineHeightStyle.Alignment.Center,
                    trim = LineHeightStyle.Trim.Both
                )
            )
        )
    }

    @Composable
    private fun RenderComposed(node: NativeUINode, modifier: Modifier) {
        val p = node.props
        val isDark = isSystemInDarkTheme()
        val maxLines = p.getInt("max_lines")
        // Leading applies to the whole string; base the multiplier on the
        // node's own font size (the root run's size).
        val lineHeight = nuiLineHeightUnit(p.getFloat("line_height_px", 0f), p.getFloat("line_height", 0f), p.getFloat("font_size", 16f))

        val ctx = LocalContext.current
        val density = LocalDensity.current.density
        val annotated = buildAnnotatedString {
            appendTextRuns(node, RunCtx.Root, isDark, ctx, density)
        }

        var layoutResult by remember { mutableStateOf<TextLayoutResult?>(null) }

        // runs without a colour inherit this.
        val theme = if (isDark) NativeUITheme.dark else NativeUITheme.light
        Text(
            text = annotated,
            modifier = modifier.drawWithContent {
                drawContent()
                val layout = layoutResult ?: return@drawWithContent
                val strokeWidth = 1.25f * density

                annotated.getStringAnnotations(tag = "nui-deco", start = 0, end = annotated.length).forEach { range ->
                    val parts = range.item.split("|")
                    val decoColor = argbToComposeColor(parts[0].toInt())
                    val underline = parts[1].toBoolean()
                    val lineThrough = parts[2].toBoolean()

                    val startLine = layout.getLineForOffset(range.start)
                    val endLine = layout.getLineForOffset((range.end - 1).coerceAtLeast(range.start))

                    for (line in startLine..endLine) {
                        val segStart = maxOf(range.start, layout.getLineStart(line))
                        val segEnd = minOf(range.end, layout.getLineEnd(line, visibleEnd = true))
                        if (segStart >= segEnd) continue

                        val left = layout.getHorizontalPosition(segStart, usePrimaryDirection = true)
                        val right = layout.getHorizontalPosition(segEnd, usePrimaryDirection = true)

                        if (underline) {
                            val y = layout.getLineBottom(line) - (strokeWidth * 1.5f)
                            drawLine(decoColor, Offset(left, y), Offset(right, y), strokeWidth)
                        }
                        if (lineThrough) {
                            val y = (layout.getLineTop(line) + layout.getLineBottom(line)) / 2f
                            drawLine(decoColor, Offset(left, y), Offset(right, y), strokeWidth)
                        }
                    }
                }
            },
            onTextLayout = { layoutResult = it },
            color = theme.onSurface,
            textAlign = resolveTextAlign(p.getInt("text_align")),
            maxLines = if (maxLines > 0) maxLines else Int.MAX_VALUE,
            overflow = TextOverflow.Ellipsis,
            // Same font-padding / line-height trim as the leaf path so composed
            // and plain text share vertical metrics.
            style = TextStyle(
                lineHeight = lineHeight,
                platformStyle = PlatformTextStyle(includeFontPadding = false),
                lineHeightStyle = LineHeightStyle(
                    alignment = LineHeightStyle.Alignment.Center,
                    trim = LineHeightStyle.Trim.Both
                )
            )
        )
    }
}

/**
 * Typographic context inherited down the run tree. A child run reads its own
 * props, falling back to the inherited value per field (CSS-like inheritance) —
 * implemented by passing these as the `getX` defaults, so an unset prop
 * transparently inherits. Decoration/background are NOT carried here; they're
 * per-run (a chip's background must not bleed onto siblings).
 */
private data class RunCtx(
    val fontSize: Float,
    val fontWeightInt: Int,
    val fontFamilyInt: Int,
    val fontName: String,
    val colorArgb: Int,
    val darkColorArgb: Int,
    val italic: Boolean,
    val letterSpacingEm: Float,
    val textTransform: Int,
    val outlineWidth: Float,
    val pressCallbackId: Int,
    val pressNodeId: Int,
) {
    companion object {
        // Root defaults — mirror the leaf path (16sp, normal, no colour, no dark
        // override, no custom font, no decoration/letter-spacing/transform/outline).
        // No colour → the span inherits the enclosing Text's colour (theme
        // onSurface), see RenderComposed.
        val Root = RunCtx(16f, 0, 0, "", 0, 0, false, 0f, 0, 0f, 0, 0)
    }
}

/**
 * Walk a node, emitting one styled span for its own text (leaf, or the leading
 * text before nested runs) then recursing into text children.
 */
private fun AnnotatedString.Builder.appendTextRuns(node: NativeUINode, inherited: RunCtx, isDark: Boolean, context: Context, density: Float) {
    val p = node.props

    // Resolve this level's effective context: own props over inherited.
    val ctx = RunCtx(
        fontSize = p.getFloat("font_size", inherited.fontSize),
        fontWeightInt = p.getInt("font_weight", inherited.fontWeightInt),
        fontFamilyInt = p.getInt("font_family", inherited.fontFamilyInt),
        fontName = p.getString("font_name", inherited.fontName),
        colorArgb = p.getColor("color", inherited.colorArgb),
        darkColorArgb = p.getColor("dark_color", inherited.darkColorArgb),
        italic = p.getInt("font_style", if (inherited.italic) 1 else 0) == 1,
        letterSpacingEm = p.getFloat("letter_spacing", inherited.letterSpacingEm),
        textTransform = p.getInt("text_transform", inherited.textTransform),
        outlineWidth = p.getFloat("text_outline", inherited.outlineWidth),
        pressCallbackId = if (node.onPress != 0) node.onPress else inherited.pressCallbackId,
        pressNodeId = if (node.onPress != 0) node.id else inherited.pressNodeId,
    )

    val ownText = applyTransform(p.getString("text"), ctx.textTransform)
    if (ownText.isNotEmpty()) {
        val fg = if (isDark && ctx.darkColorArgb != 0) ctx.darkColorArgb else ctx.colorArgb
        // Run background = the inline-code chip. bg_color lives on style;
        // dark_bg_color on props (matches NodeModifiers' split). Per-run.
        val bgArgb = node.style?.bgColor ?: 0
        val darkBg = if (isDark) p.getColor("dark_bg_color", 0) else 0
        val effectiveBg = if (darkBg != 0) darkBg else bgArgb

        val isUnderline = p.getInt("underline") == 1
        val isLineThrough = p.getInt("line_through") == 1
        val darkDeco = if (isDark) p.getColor("dark_decoration_color", 0) else 0
        val decoArgb = if (darkDeco != 0) darkDeco else p.getColor("decoration_color", 0)
        val hasCustomDecoColor = decoArgb != 0 && (isUnderline || isLineThrough)

        val effectiveDeco = resolveDecoration(
            underline = if (hasCustomDecoColor) 0 else p.getInt("underline"),
            lineThrough = if (hasCustomDecoColor) 0 else p.getInt("line_through"),
        )

        val span = SpanStyle(
            color = if (fg != 0) argbToComposeColor(fg) else Color.Unspecified,
            fontSize = ctx.fontSize.sp,
            fontWeight = resolveFontWeight(ctx.fontWeightInt),
            fontStyle = if (ctx.italic) FontStyle.Italic else FontStyle.Normal,
            fontFamily = (if (ctx.fontName.isNotEmpty()) NativeUIFontResolver.resolve(context, ctx.fontName) else null)
                ?: resolveFontFamily(ctx.fontFamilyInt)
                ?: nuiThemeDefaultFontFamily(context),
            letterSpacing = if (ctx.letterSpacingEm != 0f) ctx.letterSpacingEm.em else TextUnit.Unspecified,
            textDecoration = effectiveDeco,
            background = if (effectiveBg != 0) argbToComposeColor(effectiveBg) else Color.Unspecified,
            // `text-outline`: the glyphs' outline alone, in the run's colour.
            drawStyle = if (ctx.outlineWidth > 0f) Stroke(width = ctx.outlineWidth * density) else null,
        )

        val start = length
        if (ctx.pressCallbackId != 0) {
            // One Clickable per emitted span keeps annotation ranges flat
            // for Compose hit-testing, even when pressable runs nest.
            // Null link styles underline the range like a hyperlink,
            // so the span's own decoration rides along instead.
            val linkStyles = TextLinkStyles(
                style = SpanStyle(textDecoration = effectiveDeco ?: TextDecoration.None)
            )
            val cb = ctx.pressCallbackId
            val target = ctx.pressNodeId
            withLink(
                LinkAnnotation.Clickable(tag = "nativephp-press", styles = linkStyles, linkInteractionListener = {
                    // The link consumes the tap, so drop the keyboard here
                    // unless the focused field keeps focus (mobile-air #335).
                    KeyboardFocusPolicy.dismissForInteractiveTap()
                    NativeUIBridge.sendPressEvent(cb, target)
                })
            ) {
                withStyle(span) { append(ownText) }
            }
        } else {
            withStyle(span) { append(ownText) }
        }
        val end = length

        if (hasCustomDecoColor) {
            addStringAnnotation(
                tag = "nui-deco",
                annotation = "$decoArgb|$isUnderline|$isLineThrough",
                start = start,
                end = end,
            )
        }
    }

    node.children.filter { it.type == "text" }.forEach { child ->
        appendTextRuns(child, ctx, isDark, context, density)
    }
}

private fun resolveFontWeight(weight: Int): FontWeight {
    return when (weight) {
        1 -> FontWeight.Thin
        2 -> FontWeight.Light
        3 -> FontWeight.Normal
        4 -> FontWeight.Medium
        5 -> FontWeight.SemiBold
        6 -> FontWeight.Bold
        7 -> FontWeight.ExtraBold
        else -> FontWeight.Normal
    }
}

private fun resolveFontStyle(style: Int): FontStyle {
    return if (style == 1) FontStyle.Italic else FontStyle.Normal
}

// 0/absent = default (sans); only override for serif/mono so a custom default
// font isn't clobbered. 3 (`font-rounded`) has no system face on Android and
// keeps the default, like iOS designs Compose can't draw.
private fun resolveFontFamily(family: Int): FontFamily? = when (family) {
    1 -> FontFamily.Serif
    2 -> FontFamily.Monospace
    else -> null
}

private fun resolveDecoration(underline: Int, lineThrough: Int): TextDecoration? {
    val decos = buildList {
        if (underline == 1) add(TextDecoration.Underline)
        if (lineThrough == 1) add(TextDecoration.LineThrough)
    }
    return if (decos.isEmpty()) null else TextDecoration.combine(decos)
}

// 1 = uppercase, 2 = lowercase, 3 = capitalize (first letter of each word).
private fun applyTransform(s: String, transform: Int): String = when (transform) {
    1 -> s.uppercase()
    2 -> s.lowercase()
    3 -> s.split(" ").joinToString(" ") { w -> w.replaceFirstChar { it.uppercaseChar() } }
    else -> s
}

private fun resolveTextAlign(align: Int): TextAlign {
    return when (align) {
        0 -> TextAlign.Start
        1 -> TextAlign.Center
        2 -> TextAlign.End
        else -> TextAlign.Start
    }
}
