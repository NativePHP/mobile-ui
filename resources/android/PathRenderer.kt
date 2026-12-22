package com.nativephp.plugins.native_ui.ui

import android.graphics.DashPathEffect
import android.graphics.PathMeasure
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.toComposePathEffect
import androidx.compose.ui.unit.dp
import com.nativephp.mobile.ui.nativerender.GenericProps
import com.nativephp.mobile.ui.nativerender.NativeUINode
import com.nativephp.mobile.ui.nativerender.SharedValuePath
import com.nativephp.mobile.ui.nativerender.SharedValueStore
import com.nativephp.mobile.ui.nativerender.argbToComposeColor
import com.nativephp.plugins.native_ui.NativeUITheme
import kotlin.math.min

/**
 * `<native:path>`: a line or a shape from SVG path data. What it is drawn
 * with can follow shared values, which are read while drawing: a frame of
 * them composes and measures nothing.
 *
 * iOS twin: `NativeUIPathRenderer`.
 */
object PathRenderer {
    @Composable
    fun Render(node: NativeUINode, modifier: Modifier) {
        val theme = if (isSystemInDarkTheme()) NativeUITheme.dark else NativeUITheme.light
        val line = remember(node.props) { PathLine(node.props) }

        Canvas(modifier) {
            val path = line.path(size.width, size.height)
            val fill = line.color("fill_color")
            val stroke = line.color("stroke")

            if (fill != null) drawPath(path, fill, style = Fill)
            // A path that names no colour at all is a line in the text's.
            if (stroke != null || fill == null) {
                val width = line.number("stroke_width", 2f).coerceAtLeast(0f).dp.toPx()
                if (width > 0f) drawPath(line.trimmed(path), stroke ?: theme.onSurface, style = line.stroke(width, density))
            }
        }
    }
}

/** What the props of a path say, with the shared values as they are now. */
private class PathLine(private val props: GenericProps) {
    private val still = SharedValuePath.parse(props.getString("d", ""))
    private val stops = if (props.has("d_sv")) {
        SharedValuePath.Stops.parse(props.getString("d_stops", ""), props.getString("d_paths", ""))
    } else {
        null
    }

    private val dash = props.getString("dash", "").split(",").mapNotNull { it.toFloatOrNull() }

    private val cap = when (props.getString("cap", "")) {
        "butt" -> StrokeCap.Butt
        "square" -> StrokeCap.Square
        else -> StrokeCap.Round
    }

    private val join = when (props.getString("join", "")) {
        "miter" -> StrokeJoin.Miter
        "bevel" -> StrokeJoin.Bevel
        else -> StrokeJoin.Round
    }

    /** The line, fitted into the space there is with its box in the middle. */
    fun path(width: Float, height: Float): Path {
        val boxWidth = props.getFloat("box_width", 1f)
        val boxHeight = props.getFloat("box_height", 1f)
        var x = width / boxWidth
        var y = height / boxHeight
        if (!props.getBool("stretch")) {
            x = min(x, y)
            y = x
        }

        val line = stops?.let { stops -> SharedValueStore.number(props.getString("d_sv", ""))?.let { stops.path(it) } } ?: still
        return line.path(
            scaleX = x,
            scaleY = y,
            left = width / 2 - (props.getFloat("box_x", 0f) + boxWidth / 2) * x,
            top = height / 2 - (props.getFloat("box_y", 0f) + boxHeight / 2) * y,
        )
    }

    /** The part from `trim-start` to `trim-end`, of all its lines together. */
    fun trimmed(path: Path): Path {
        val start = number("trim_start", 0f).coerceIn(0f, 1f)
        val end = number("trim_end", 1f).coerceIn(0f, 1f)
        val (from, to) = min(start, end) to maxOf(start, end)
        if (from <= 0f && to >= 1f) return path

        val whole = path.asAndroidPath()
        val measure = PathMeasure(whole, false)
        var total = 0f
        do { total += measure.length } while (measure.nextContour())

        val part = android.graphics.Path()
        measure.setPath(whole, false)
        var passed = 0f
        do {
            val length = measure.length
            val first = (from * total - passed).coerceAtLeast(0f)
            val last = (to * total - passed).coerceAtMost(length)
            if (first < last) measure.getSegment(first, last, part, true)
            passed += length
        } while (measure.nextContour())
        return part.asComposePath()
    }

    fun stroke(width: Float, density: Float): Stroke {
        val offset = number("dash_offset", 0f) * density
        // Android wants an even number of them, so an odd one goes round twice.
        val pattern = (if (dash.size % 2 == 0) dash else dash + dash).map { it * density }.toFloatArray()

        return Stroke(
            width = width,
            cap = cap,
            join = join,
            miter = 10f,
            pathEffect = if (pattern.sum() > 0f) DashPathEffect(pattern, offset).toComposePathEffect() else null,
        )
    }

    fun number(prop: String, default: Float): Float {
        val literal = props.getFloat(prop, default)
        return SharedValueStore.bound(prop, props, literal) ?: literal
    }

    /** Null when PHP names none. */
    fun color(prop: String): Color? {
        if (!props.has(prop)) return null
        val argb = props.getColor(prop, 0)
        return argbToComposeColor(SharedValueStore.boundColor(prop, props, argb) ?: argb)
    }
}
