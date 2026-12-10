package com.nativephp.plugins.native_ui.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.nativephp.mobile.ui.nativerender.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * A button group draws Material's check before the selected label, and with
 * `android_check` false leaves every label centred in its segment.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ButtonGroupCheckTest {
    @get:Rule val compose = createComposeRule()

    @Test fun drawsACheckBeforeTheSelectedLabel() {
        render()

        assertTrue(offsetOf("Day") > 4.dp)
        assertEquals(0f, offsetOf("Week").value, 0.5f)
    }

    @Test fun centresTheSelectedLabelWithoutTheCheck() {
        render("android_check" to false)

        assertEquals(0f, offsetOf("Day").value, 0.5f)
        assertEquals(0f, offsetOf("Week").value, 0.5f)
    }

    @Test fun movesTheSelectionWithoutTheCheck() {
        render("android_check" to false)

        compose.onNodeWithText("Week").performClick()

        compose.onNodeWithText("Week").assertIsSelected()
        assertEquals(0f, offsetOf("Week").value, 0.5f)
    }

    private fun render(vararg props: Pair<String, Any>) {
        compose.setContent {
            MaterialTheme {
                Box(Modifier.width(320.dp)) {
                    ButtonGroupRenderer.Render(node(*props), Modifier.fillMaxWidth())
                }
            }
        }
    }

    // How far right of its segment's centre a label is drawn.
    private fun offsetOf(label: String): Dp {
        val segment = compose.onNodeWithText(label).getBoundsInRoot()
        val text = compose.onNodeWithText(label, useUnmergedTree = true).getBoundsInRoot()
        return (text.left + text.right) / 2 - (segment.left + segment.right) / 2
    }

    private fun node(vararg props: Pair<String, Any>) = NativeUINode(
        1, "", null, null,
        GenericProps(mapOf("options" to listOf("Day", "Week"), "value" to 0) + props),
        0, 0, emptyList(),
    )
}
