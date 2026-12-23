package io.github.yukiykchen.dsh.ui

import com.tencent.kuikly.core.base.*
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.ComposeAttr
import com.tencent.kuikly.core.base.ComposeEvent
import com.tencent.kuikly.core.base.ComposeView
import com.tencent.kuikly.core.base.ViewBuilder
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.base.Rotate
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.reactive.handler.observable
import com.tencent.kuikly.core.views.*
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Scroller
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View

/** The shared compact disclosure chrome used by context and tool rows. */

class DshDisclosureRowView : ComposeView<DshDisclosureRowAttr, ComposeEvent>() {
    override fun createAttr(): DshDisclosureRowAttr = DshDisclosureRowAttr()
    override fun createEvent(): ComposeEvent = ComposeEvent()

    override fun body(): ViewBuilder {
        val ctx = this
        return {
            View {
                attr {
                    flex(1f)
                    flexDirectionColumn()
                    if (ctx.attr.chrome) {
                        padding(4f, 12f, 4f, 12f)
                        borderRadius(14f)
                        backgroundColor(if (ctx.attr.errorSummary) DshTheme.errorSurface else DshTheme.surface)
                        border(Border(1f, BorderStyle.SOLID, DshTheme.divider))
                    }
                }
                View {
                    attr {
                        height(40f)
                        flexDirectionRow()
                        alignItemsCenter()
                    }
                    vif({ ctx.attr.iconAsset.isNotEmpty() }) {
                        Image {
                            attr {
                                src(ImageUri.commonAssets(ctx.attr.iconAsset))
                                size(15f, 15f)
                                tintColor(if (ctx.attr.running) DshTheme.strongAccent else DshTheme.secondary)
                            }
                        }
                    }
                    Text {
                        attr {
                            text(ctx.attr.title)
                            marginLeft(7f)
                            fontSize(13f)
                            fontWeightMedium()
                            color(DshTheme.primary)
                        }
                    }
                    vif({ ctx.attr.summary.isNotEmpty() }) {
                        Text {
                            attr {
                                text("·")
                                marginLeft(7f)
                                marginRight(7f)
                                fontSize(13f)
                                color(DshTheme.secondary)
                            }
                        }
                        Text {
                            attr {
                                text(ctx.attr.summary)
                                flex(1f)
                                lines(1)
                                fontSize(13f)
                                color(if (ctx.attr.errorSummary) DshTheme.error else DshTheme.secondary)
                            }
                        }
                    }
                    vif({ ctx.attr.summary.isEmpty() }) {
                        View { attr { flex(1f) } }
                    }
                    vif({ ctx.attr.expandable }) {
                        Image {
                            attr {
                                src(ImageUri.commonAssets("chevron-down.svg"))
                                size(13f, 13f)
                                marginLeft(8f)
                                tintColor(DshTheme.secondary)
                                transform(Rotate(if (ctx.attr.open) 180f else 0f))
                                animation(Animation.easeInOut(0.18f), ctx.attr.open)
                            }
                        }
                    }
                    DshTapTarget {
                        if (ctx.attr.expandable) {
                            ctx.attr.open = !ctx.attr.open
                            ctx.attr.onToggle()
                        }
                    }
                }
                vif({ ctx.attr.open }) {
                    View {
                        attr {
                            marginTop(6f)
                            marginBottom(8f)
                            flexDirectionColumn()
                        }
                        vif({ ctx.attr.jsonContent.isNotEmpty() }) {
                            DshJsonTree {
                                attr {
                                    content = ctx.attr.jsonContent
                                    this.isExpanded = ctx.attr.isJsonNodeExpanded
                                    this.onToggle = ctx.attr.onToggleJsonNode
                                }
                            }
                        }
                        vif({ ctx.attr.jsonContent.isEmpty() && ctx.attr.body.isNotEmpty() }) {
                            DshLongText {
                                attr {
                                    content = ctx.attr.body
                                    expanded = ctx.attr.bodyExpanded
                                    maxLines = ctx.attr.maxBodyLines
                                    error = ctx.attr.errorSummary
                                    prose = ctx.attr.prose
                                    this.onToggle = {
                                        ctx.attr.bodyExpanded = !ctx.attr.bodyExpanded
                                        ctx.attr.onToggleBody()
                                    }
                                }
                            }
                        }
                        vif({ ctx.attr.jsonContent.isEmpty() && ctx.attr.body.isEmpty() }) {
                            Text {
                                attr {
                                    text("暂无输出")
                                    fontSize(12f)
                                    color(DshTheme.secondary)
                                    margin(10f)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

class DshDisclosureRowAttr : ComposeAttr() {
    var title: String by observable("")
    var summary: String by observable("")
    var body: String by observable("")
    var iconAsset: String by observable("")
    var errorSummary: Boolean by observable(false)
    var open: Boolean by observable(false)
    var expandable: Boolean by observable(false)
    var onToggle: () -> Unit by observable({})
    var bodyExpanded: Boolean by observable(false)
    var onToggleBody: () -> Unit by observable({})
    var maxBodyLines: Int by observable(8)
    var jsonContent: String by observable("")
    var isJsonNodeExpanded: (String) -> Boolean by observable({ false })
    var onToggleJsonNode: (String) -> Unit by observable({})
    var chrome: Boolean by observable(false)
    var running: Boolean by observable(false)
    var prose: Boolean by observable(false)
}

/** Second-level disclosure for long terminal/read/diff bodies. */

class DshLongTextView : ComposeView<DshLongTextAttr, ComposeEvent>() {
    override fun createAttr(): DshLongTextAttr = DshLongTextAttr()
    override fun createEvent(): ComposeEvent = ComposeEvent()

    override fun body(): ViewBuilder {
        val ctx = this
        val expanded = ctx.attr.expanded
        val approximateLines = ctx.attr.content.lineSequence().sumOf {
            ((it.length + 49) / 50).coerceAtLeast(1)
        }
        val hidden = approximateLines - ctx.attr.maxLines
        val capped = hidden > 0 && !expanded
        val joined = if (expanded) {
            ctx.attr.content
        } else {
            ctx.attr.content.dshCollapsedLines(ctx.attr.maxLines).joinToString("\n")
        }
        return {
            View {
                attr {
                    flexDirectionColumn()
                    borderRadius(10f)
                    backgroundColor(DshTheme.canvas)
                    border(Border(1f, BorderStyle.SOLID, DshTheme.divider))
                    padding(10f)
                }
                Scroller {
                    attr {
                        height(
                            when {
                                ctx.attr.maxHeight > 0f -> ctx.attr.maxHeight.coerceAtMost(280f)
                                expanded -> (approximateLines * 20f).coerceIn(20f, 280f)
                                else -> (minOf(ctx.attr.maxLines, approximateLines) * 20f).coerceIn(20f, 280f)
                            },
                        )
                    }
                    Text {
                        attr {
                            text(joined)
                            fontSize(if (ctx.attr.prose) 14f else 12f)
                            lineHeight(20f)
                            if (!ctx.attr.prose) fontFamily("monospace")
                            color(if (ctx.attr.error) DshTheme.error else DshTheme.detail)
                        }
                    }
                }
                vif({ capped }) {
                    View {
                        attr {
                            height(20f)
                            marginTop(6f)
                            justifyContentCenter()
                        }
                        Text {
                            attr {
                                text("展开全文")
                                fontSize(12f)
                                color(DshTheme.strongAccent)
                            }
                        }
                        DshTapTarget {
                            ctx.attr.expanded = true
                            ctx.attr.onToggle()
                        }
                    }
                }
                vif({ expanded && hidden > 0 }) {
                    View {
                        attr {
                            height(20f)
                            marginTop(6f)
                            justifyContentCenter()
                        }
                        Text {
                            attr {
                                text("收起")
                                fontSize(12f)
                                color(DshTheme.strongAccent)
                            }
                        }
                        DshTapTarget {
                            ctx.attr.expanded = false
                            ctx.attr.onToggle()
                        }
                    }
                }
            }
        }
    }
}

class DshLongTextAttr : ComposeAttr() {
    var content: String by observable("")
    var expanded: Boolean by observable(false)
    var maxLines: Int by observable(16)
    var maxHeight: Float by observable(0f)
    var error: Boolean by observable(false)
    var prose: Boolean by observable(false)
    var onToggle: () -> Unit by observable({})
}

fun ViewContainer<*, *>.DshLongText(init: DshLongTextView.() -> Unit) {
    addChild(DshLongTextView(), init)
}

fun ViewContainer<*, *>.DshDisclosureRow(init: DshDisclosureRowView.() -> Unit) {
    addChild(DshDisclosureRowView(), init)
}
