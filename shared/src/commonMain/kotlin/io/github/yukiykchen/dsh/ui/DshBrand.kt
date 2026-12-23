package io.github.yukiykchen.dsh.ui

import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.views.Text

internal const val PURETALK_APP_NAME = "PureTalk Harness"

fun ViewContainer<*, *>.DshWordmark(height: Float = 22f) {
    Text {
        attr {
            text(PURETALK_APP_NAME)
            fontSize(height - 4f)
            fontWeightBold()
            color(DshTheme.primary)
        }
    }
}
