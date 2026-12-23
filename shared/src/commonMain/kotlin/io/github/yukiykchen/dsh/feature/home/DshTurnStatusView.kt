package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.*
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.directives.velse
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.*
import com.tencent.kuikly.core.views.List
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.model.DshInlinePart
import io.github.yukiykchen.dsh.model.dshTurnStatusLabel
import io.github.yukiykchen.dsh.ui.DshTheme
import io.github.yukiykchen.dsh.model.dshFormatTurnDuration

fun ViewContainer<*, *>.DshTurnStatus(
    visible: () -> Boolean,
    reconnecting: () -> Boolean,
    elapsedMs: () -> Long,
) {
    vif({ visible() }) {
        View {
            attr {
                flexDirectionRow()
                alignItemsCenter()
                height(26f)
                marginTop(4f)
                marginBottom(8f)
            }
            Text {
                attr {
                    text(dshTurnStatusLabel(reconnecting()))
                    fontSize(14f)
                    fontWeightBold()
                    color(Color(TURN_STATUS_BLUE))
                }
            }
            vif({ elapsedMs() >= TURN_STATUS_CLOCK_AFTER_MS }) {
                Text {
                    attr {
                        text(dshFormatTurnDuration(elapsedMs()))
                        fontSize(13f)
                        color(Color(0xFF8A9399))
                        marginLeft(8f)
                    }
                }
            }
        }
    }
}

const val TURN_STATUS_BLUE = 0xFF4D6BFE

const val TURN_STATUS_CLOCK_AFTER_MS = 15_000L

internal fun ViewContainer<*, *>.DshNewSessionHome(
    selections: DshInlineChoiceSelections,
    showWelcome: Boolean = true,
    width: Float,
    copy: (String) -> Unit,
    ask: (String) -> Unit,
) {
    val demoKey = selections.key("builtin-demo", "visible")
    val showDemo = { selections.selected(demoKey) == "1" }
    View {
        attr {
            absolutePositionAllZero()
            zIndex(2)
        }
        vif(showDemo) {
            List {
                attr {
                    absolutePositionAllZero()
                    padding(16f, 18f, 20f, 18f)
                }
                DshInlineButton({ "返回新对话" }, { false }) { selections.toggle(demoKey) }
                DshDemoText("内置示例 · 可离线练习")
                val paneKey = selections.key("builtin-demo", "page")
                val pane = { selections.selected(paneKey).ifEmpty { "practice" } }
                View {
                    attr { flexDirectionRow(); flexWrapWrap() }
                    DshStudyButton("高数练习") { selections.select(paneKey, "practice") }
                    DshStudyButton("错题本") { selections.select(paneKey, "mistakes") }
                    DshStudyButton("交互样例") { selections.select(paneKey, "examples") }
                }
                vbind(pane) {
                    when (pane()) {
                        "mistakes" -> DshStudyShelf(selections) { prompt ->
                            selections.toggle(demoKey)
                            ask(prompt)
                        }
                        "examples" -> DshStudyExtraExamples(selections, width)
                        else -> DshStudyCalculusDemo(selections, width, copy)
                    }
                }
            }
        }
        if (showWelcome) velse {
            View {
                attr {
                    flex(1f)
                    allCenter()
                    paddingLeft(24f)
                    paddingRight(24f)
                }
                Image {
                    attr {
                        src(ImageUri.commonAssets(if (DshTheme.dark) "puretalk-logo-light.png" else "puretalk-logo-dark.png"))
                        size(84f, 56f)
                        marginBottom(17f)
                    }
                }
                Text {
                    attr {
                        text("让梦想成为现实")
                        fontSize(26f)
                        fontWeightBold()
                        color(DshTheme.primary)
                    }
                }
                DshInlineButton({ "体验内置示例" }, { false }) { selections.toggle(demoKey) }
            }
        }
    }
}

private fun ViewContainer<*, *>.DshDemoText(label: String) {
    Text {
        attr {
            text(label)
            lines(Int.MAX_VALUE)
            fontSize(15f)
            color(DshTheme.primary)
            marginTop(12f)
            marginBottom(4f)
        }
    }
}
