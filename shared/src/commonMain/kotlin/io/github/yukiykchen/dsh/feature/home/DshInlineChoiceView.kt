package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.Border
import com.tencent.kuikly.core.base.Animation
import com.tencent.kuikly.core.base.Translate
import com.tencent.kuikly.core.base.BorderStyle
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.PagerScope
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.model.DshInlinePart
import io.github.yukiykchen.dsh.ui.DshTheme
import io.github.yukiykchen.dsh.framework.setTimeout

private class CardEntrance(scope: PagerScope) : PagerScope by scope {
    var shown by observable(false)
}

internal class DshInlineChoiceSelections(
    scope: PagerScope,
    private val connectionId: () -> String,
    private val load: (String) -> String,
    private val save: (String, String) -> Unit,
    private val photoActions: StudyPhotoActions? = null,
    val codeAction: LocalCodeAction? = null,
    val saveReplyNote: ((String, String) -> Unit)? = null,
    val rememberReply: ((String, String, String) -> Unit)? = null,
    val replyMenu: (Boolean, (String) -> Unit) -> Unit,
) : PagerScope by scope {
    val photos: StudyPhotoActions? get() = photoActions?.takeIf { it.available() }
    private val selections = mutableMapOf<String, String>()
    private var revision by observable(0)
    private var incoming: Pair<String, String>? = null
    private val mounted = mutableSetOf<String>()

    fun beginCardEntrance(sessionId: String, messageId: String) {
        val turn = sessionId to messageId
        incoming = turn
        mounted.clear()
        setTimeout(1200) { if (incoming == turn) incoming = null }
    }

    fun cardEntrance(sessionId: String, messageId: String, cardId: String): (() -> Boolean)? {
        if (incoming != (sessionId to messageId) || !mounted.add(cardId)) return null
        val state = CardEntrance(this)
        setTimeout(32 + (mounted.size - 1).coerceAtMost(2) * 55) { state.shown = true }
        return { state.shown }
    }

    // Live rows and replayed Host rows can have different message IDs.
    fun key(sessionId: String, cardId: String): String =
        listOf(connectionId(), sessionId, cardId)
            .joinToString(separator = "", prefix = "puretalk.choice.v1:") { "${it.length}:$it" }

    fun selected(key: String): String {
        revision
        return selections.getOrPut(key) { load(key) }
    }

    fun select(key: String, optionId: String) {
        if (selected(key) == optionId) return
        save(key, optionId)
        selections[key] = optionId
        revision += 1
    }

    fun toggle(key: String) = select(key, if (selected(key) == "1") "" else "1")
}

internal class StudyPhotoActions(
    val available: () -> Boolean,
    val pick: ((String) -> Unit) -> Unit,
    val open: (String) -> Unit,
    val remove: (String) -> Unit,
    val review: (String, String, String) -> Unit,
)

internal fun ViewContainer<*, *>.DshInlineChoice(
    card: DshInlinePart.Choice,
    key: String,
    selections: DshInlineChoiceSelections,
) {
    DshInlineSurface {
        DshInlineLabel { card.question }
        for (option in card.options) {
            val selected = { selections.selected(key) == option.id }
            DshInlineButton({ if (selected()) "已选 · ${option.label}" else option.label }, selected) {
                selections.select(key, option.id)
            }
        }
    }
}

internal fun ViewContainer<*, *>.DshInlineChecklist(
    card: DshInlinePart.Checklist,
    key: String,
    selections: DshInlineChoiceSelections,
) {
    DshInlineSurface {
        DshInlineLabel { card.title }
        Text {
            attr {
                text("已完成 ${card.items.count { selections.selected("$key:${it.id}") == "1" }}/${card.items.size}")
                fontSize(12f)
                color(DshTheme.secondary)
                marginTop(4f)
            }
        }
        for (item in card.items) {
            val itemKey = "$key:${item.id}"
            val checked = { selections.selected(itemKey) == "1" }
            DshInlineButton({ if (checked()) "☑ ${item.label}" else "☐ ${item.label}" }, checked) {
                selections.toggle(itemKey)
            }
        }
    }
}

internal fun ViewContainer<*, *>.DshInlineDisclosure(
    card: DshInlinePart.Disclosure,
    key: String,
    selections: DshInlineChoiceSelections,
) {
    val expanded = { selections.selected(key) == "1" }
    DshInlineSurface {
        DshInlineButton({ if (expanded()) "收起 · ${card.label}" else "展开 · ${card.label}" }, expanded) {
            selections.toggle(key)
        }
        vif(expanded) {
            Text {
                attr {
                    text(card.detail)
                    lines(Int.MAX_VALUE)
                    fontSize(14f)
                    color(DshTheme.detail)
                    margin(8f, 12f, 4f, 12f)
                }
            }
        }
    }
}

internal fun ViewContainer<*, *>.DshInlineSurface(
    badge: String? = null,
    hint: () -> String = { "" },
    entrance: (() -> Boolean)? = null,
    content: ViewContainer<*, *>.() -> Unit,
) {
    View {
        attr {
            flexDirectionColumn()
            marginTop(8f)
            marginBottom(8f)
            padding(12f, 12f, 12f, 12f)
            borderRadius(if (badge == null) 12f else 16f)
            backgroundColor(if (badge == null) DshTheme.neutralSurface else DshTheme.accentSurface)
            if (badge != null) border(Border(1f, BorderStyle.SOLID, DshTheme.disabledAction))
            // Animate paint only. Keep final bounds from frame one for scrolling and hit testing.
            if (entrance != null) {
                val visible = entrance()
                opacity(if (visible) 1f else 0f)
                transform(Translate(0f, offsetY = if (visible) 0f else 8f))
                animation(Animation.easeOut(0.24f), visible)
            }
        }
        if (badge != null) {
            View {
                attr { flexDirectionRow(); alignItemsCenter(); marginBottom(10f) }
                View {
                    attr { backgroundColor(DshTheme.action); borderRadius(7f); padding(4f, 8f, 4f, 8f) }
                    Text { attr { text(badge); fontSize(12f); color(Color(0xFFFFFFFF)) } }
                }
                Text {
                    attr {
                        flex(1f); marginLeft(8f); lines(Int.MAX_VALUE)
                        text(hint()); fontSize(12f); color(DshTheme.strongAccent)
                    }
                }
            }
        }
        content()
    }
}

internal fun ViewContainer<*, *>.DshInlineLabel(label: () -> String) {
    Text {
        attr {
            text(label())
            lines(Int.MAX_VALUE)
            fontSize(15f)
            color(DshTheme.primary)
        }
    }
}

internal fun ViewContainer<*, *>.DshInlineButton(
    label: () -> String,
    selected: () -> Boolean,
    onClick: () -> Unit,
) {
    View {
        attr {
            minHeight(44f)
            padding(11f, 12f, 11f, 12f)
            marginTop(6f)
            borderRadius(8f)
            backgroundColor(if (selected()) DshTheme.segmentedTrack else DshTheme.surface)
        }
        DshInlineLabel(label)
        event { click { onClick() } }
    }
}
