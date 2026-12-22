package com.nativephp.plugins.native_ui.ui

import com.nativephp.mobile.ui.nativerender.SharedValueAnimator
import com.nativephp.mobile.ui.nativerender.SharedValueMotion
import org.json.JSONArray
import org.json.JSONObject

/** What `$value->timing(to: $to, ms: 0)` in PHP does to a value: a motion that lands at once. */
internal fun jumpFromPhp(id: Int, to: Float) {
    val step = JSONObject().put("kind", "timing").put("to", to.toDouble()).put("ms", 0).put("curve", JSONArray(listOf(0, 0, 1, 1)))
    val motion = requireNotNull(SharedValueMotion.parse(mapOf("steps" to JSONArray(listOf(step)))))
    SharedValueAnimator.animate(id, motion, from = null, initial = 0.0)
}
