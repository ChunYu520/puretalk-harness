package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.*
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.layout.FlexAlign
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.*
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.ui.DshMarkdown
import io.github.yukiykchen.dsh.ui.iconAsset
import io.github.yukiykchen.dsh.ui.DshStreamingMarkdown
import io.github.yukiykchen.dsh.ui.DshDisclosureRow
import io.github.yukiykchen.dsh.ui.DshTheme
import io.github.yukiykchen.dsh.model.DshMessageRole
import io.github.yukiykchen.dsh.model.DshMessage
import io.github.yukiykchen.dsh.model.DshInlinePart
import io.github.yukiykchen.dsh.model.dshInlineParts
import io.github.yukiykchen.dsh.model.dshStreamingStudyText
import io.github.yukiykchen.dsh.model.DshToolCardType
import io.github.yukiykchen.dsh.model.DshRemoteToolKind
import io.github.yukiykchen.dsh.model.dshAskReadableBody
import io.github.yukiykchen.dsh.data.dshLooksLikeJson
import io.github.yukiykchen.dsh.data.dshReasoningSummary
import io.github.yukiykchen.dsh.data.boundedContextText
import io.github.yukiykchen.dsh.data.contextCanExpand

internal fun ViewContainer<*, *>.DshMessageRow(
    message: DshMessage,
    replyOccurrence: () -> Int,
    sessionId: String,
    inlineChoices: DshInlineChoiceSelections,
    contentWidth: Float,
    bodyFontSize: () -> Float,
    codeFontSize: () -> Float,
    pageStreaming: () -> Boolean,
    isExpanded: () -> Boolean,
    onToggle: () -> Unit,
    isBodyExpanded: () -> Boolean = { false },
    onToggleBody: () -> Unit = {},
    isJsonNodeExpanded: (String) -> Boolean = { false },
    onToggleJsonNode: (String) -> Unit = {},
    onCopyToolContent: (String) -> Unit = {},
    onOpenLink: (String) -> Unit = {},
    onExportReply: ((String) -> Unit)? = null,
    onStudyPrompt: ((String) -> Unit)? = null,
    attachmentDataUrl: (String) -> String? = { null },
    contentProvider: (() -> String)? = null,
) {
    if (message.hidden) return
    val isUser = message.role == DshMessageRole.USER
    val isError = message.role == DshMessageRole.ERROR
    val proseWidth = contentWidth.coerceIn(0f, 640f)
    val renderedContent = contentProvider?.invoke() ?: message.content
    if (
        message.role == DshMessageRole.ASSISTANT &&
        !message.isReasoning &&
        pageStreaming() &&
        renderedContent.isEmpty()
    ) {
        return
    }
    if (message.isContextInjection) {
        View {
            attr {
                width(contentWidth)
                marginBottom(12f)
            }
            DshDisclosureRow {
                attr {
                    title = "上下文注入"
                    iconAsset = "context.svg"
                    summary = message.toolName.orEmpty()
                    body = if (message.contextCatalog.isNotEmpty()) {
                        message.contextCatalog.joinToString("\n") { "${it.name}\n${it.description}" }
                    } else if (message.contextSections.isNotEmpty()) {
                        message.contextSections.joinToString("\n\n") {
                            "${it.title}\n${boundedContextText(it.body)}"
                        }
                    } else if (message.contextRecalls.isNotEmpty()) {
                        message.contextRecalls.joinToString("\n") {
                            "${it.label} · 保留 ${it.retainedMessages} · 省略 ${it.omittedMessages}${if (it.truncated) " · 已截断" else ""}"
                        } + "\n\n" + boundedContextText(message.contextBody)
                    } else if (message.contextInstructions.isNotEmpty()) {
                        message.contextInstructions.joinToString("\n") { "${it.path} · ${it.action}" } +
                            "\n\n" + boundedContextText(message.contextBody)
                    } else if (message.contextRelaySender.isNotEmpty()) {
                        "来自 ${message.contextRelaySender}\n\n${boundedContextText(message.contextBody)}"
                    } else {
                        boundedContextText(message.contextBody)
                    }
                    open = isExpanded()
                    expandable = message.contextCanExpand()
                    this.onToggle = onToggle
                    bodyExpanded = isBodyExpanded()
                    this.onToggleBody = onToggleBody
                    maxBodyLines = 8
                }
            }
        }
        return
    }
    if (message.attachmentId != null) {
        val dataUrl = attachmentDataUrl(message.attachmentId)
        View {
            attr {
                width((pagerData.pageViewWidth - 36f).coerceAtLeast(0f))
                height(220f)
                marginBottom(12f)
                borderRadius(8f)
                backgroundColor(DshTheme.surface)
                border(Border(1f, BorderStyle.SOLID, DshTheme.divider))
                justifyContentCenter()
                alignItemsCenter()
            }
            if (dataUrl != null) {
                Image {
                    attr {
                        src(dataUrl)
                        width((pagerData.pageViewWidth - 40f).coerceAtLeast(0f))
                        height(216f)
                        resizeCover()
                    }
                }
            } else {
                Text {
                    attr {
                        text("图片加载中")
                        fontSize(12f)
                        color(DshTheme.secondary)
                    }
                }
            }
        }
        return
    }
    if (message.isReasoning) {
        View {
            attr {
                width(contentWidth)
                marginBottom(12f)
            }
            DshDisclosureRow {
                attr {
                    title = if (message.streaming) "正在思考" else "思考过程"
                    iconAsset = "think.svg"
                    summary = message.content.dshReasoningSummary(message.streaming)
                    body = message.content
                    open = isExpanded()
                    expandable = message.content.isNotEmpty()
                    this.onToggle = onToggle
                    bodyExpanded = isBodyExpanded()
                    this.onToggleBody = onToggleBody
                    maxBodyLines = 8
                    chrome = true
                    running = message.streaming
                    prose = true
                }
            }
        }
        return
    }
    if (message.remoteTool?.kind == DshRemoteToolKind.SKILL) {
        val remoteTool = message.remoteTool
        View {
            attr {
                width((pagerData.pageViewWidth - 36f).coerceAtLeast(0f))
                marginBottom(12f)
            }
            DshDisclosureRow {
                attr {
                    title = "Skill"
                    iconAsset = "tool-skill.svg"
                    summary = remoteTool.summary
                    errorSummary = message.toolError
                    body = message.content
                    open = isExpanded()
                    expandable = message.content.isNotEmpty()
                    this.onToggle = onToggle
                    bodyExpanded = isBodyExpanded()
                    this.onToggleBody = onToggleBody
                    maxBodyLines = 8
                    chrome = true
                    running = message.toolRunning
                }
            }
        }
        return
    }
    if (message.role == DshMessageRole.TOOL) {
        val remoteTool = message.remoteTool
        val isRemoteSpecial = remoteTool?.kind == DshRemoteToolKind.ASK_QUESTION ||
            remoteTool?.kind == DshRemoteToolKind.TODO
        val toolBody = when {
            remoteTool == null -> message.content.trimEnd()
            remoteTool.kind == DshRemoteToolKind.ASK_QUESTION ->
                dshAskReadableBody(remoteTool.input, remoteTool.output).ifBlank { remoteTool.body }
            remoteTool.running || isRemoteSpecial -> remoteTool.body.ifBlank { remoteTool.input }
            else -> {
                val result = remoteTool.body.ifBlank { remoteTool.output }
                val error = remoteTool.error?.takeIf { it.isNotBlank() && it != result }
                val output = listOfNotNull(error, result.takeIf { it.isNotBlank() }).joinToString("\n\n")
                val input = remoteTool.input.takeIf { it.isNotBlank() && it != output }
                when {
                    input == null -> output
                    output.isBlank() -> "本次调用没有返回内容\n\n调用参数\n$input"
                    else -> "返回结果\n$output\n\n调用参数\n$input"
                }
            }
        }
        val trimmedBody = toolBody.trimStart()
        val isJson = !isRemoteSpecial &&
            (trimmedBody.startsWith("{") || trimmedBody.startsWith("["))
        val cardLabel = remoteTool?.title ?: when (message.toolCardType) {
            DshToolCardType.TERMINAL -> "终端"
            DshToolCardType.READ -> "读取文件"
            DshToolCardType.DIFF -> "文件改动"
            DshToolCardType.SEARCH -> "搜索"
            DshToolCardType.WEB -> "网页"
            DshToolCardType.JSON -> "JSON"
            DshToolCardType.GENERIC -> message.toolName ?: "工具"
        }
        val summary = remoteTool?.summary?.takeUnless { it.dshLooksLikeJson() }
            ?: if (remoteTool?.kind == DshRemoteToolKind.ASK_QUESTION) "已完成" else
                toolBody.lineSequence().firstOrNull().orEmpty().takeUnless { it.dshLooksLikeJson() }.orEmpty()
        View {
            attr {
                width((pagerData.pageViewWidth - 36f).coerceAtLeast(0f))
                marginBottom(12f)
            }
            DshDisclosureRow {
                attr {
                    title = if (cardLabel.dshLooksLikeJson()) (remoteTool?.toolName ?: "工具") else cardLabel
                    iconAsset = remoteTool?.iconAsset() ?: message.toolCardType.iconAsset()
                    this.summary = summary.takeUnless { it.startsWith("call_") }.orEmpty().ifBlank {
                        when {
                            message.toolError -> "执行失败"
                            message.toolRunning -> "执行中"
                            else -> "已完成"
                        }
                    }
                    errorSummary = message.toolError
                    body = if (isJson) "" else toolBody.ifBlank {
                        if (message.toolRunning) "正在等待工具返回" else "本次调用没有返回内容"
                    }
                    jsonContent = if (isJson) toolBody else ""
                    open = isExpanded()
                    expandable = true
                    this.onToggle = onToggle
                    bodyExpanded = isBodyExpanded()
                    this.onToggleBody = onToggleBody
                    maxBodyLines = 8
                    this.isJsonNodeExpanded = isJsonNodeExpanded
                    this.onToggleJsonNode = onToggleJsonNode
                    chrome = true
                    running = message.toolRunning
                }
            }
        }
        return
    }
        View {
            attr {
                flexDirectionColumn()
                alignItems(if (isUser) FlexAlign.FLEX_END else FlexAlign.FLEX_START)
                marginBottom(22f)
        }
        Text {
            attr {
                text(when (message.role) {
                    DshMessageRole.USER -> "你"
                    DshMessageRole.TOOL -> message.toolName ?: "工具"
                    DshMessageRole.ERROR -> "错误"
                    DshMessageRole.ASSISTANT -> message.generatedBy?.label ?: "助手"
                })
                fontSize(11f)
                color(if (isError) DshTheme.error else DshTheme.secondary)
                marginBottom(6f)
            }
        }
        View {
            attr {
                if (!isUser && !isError) {
                    width(proseWidth)
                }
                maxWidth(640f)
                if (isUser || isError) padding(10f, 14f, 10f, 14f)
                borderRadius(if (isUser || isError) 18f else 0f)
                backgroundColor(when {
                    isUser -> DshTheme.accentSurface
                    isError -> DshTheme.errorSurface
                    else -> DshTheme.transparent
                })
            }
            if (isUser || isError) {
                Text {
                    attr {
                        text(message.content)
                        lines(Int.MAX_VALUE)
                        fontSize(bodyFontSize())
                        color(if (isUser) DshTheme.primary else DshTheme.error)
                    }
                }
            } else {
                View {
                    attr {
                        flexDirectionColumn()
                    }
                    val inlineParts = {
                        if (pageStreaming()) emptyList()
                        else dshInlineParts(contentProvider?.invoke() ?: message.content,
                            message.role == DshMessageRole.ASSISTANT && !message.isReasoning &&
                                inlineChoices.codeAction?.available?.invoke() == true).orEmpty()
                    }
                    val markdownBody = {
                        val value = contentProvider?.invoke() ?: message.content
                        if (pageStreaming()) dshStreamingStudyText(value) else value
                    }
                    vbind(inlineParts) {
                        val parts = inlineParts()
                        if (parts.isEmpty()) {
                            DshMarkdown {
                                attr {
                                    this.contentWidth = proseWidth
                                    bodySize = bodyFontSize()
                                    codeSize = codeFontSize()
                                    content = markdownBody()
                                    liveContent = markdownBody
                                    streamingProvider = pageStreaming
                                    streaming = pageStreaming()
                                    darkMode = DshTheme.dark
                                    onLink = onOpenLink
                                }
                            }
                        }
                        for (part in parts) {
                            when (part) {
                                is DshInlinePart.LocalCode -> DshCodeCard(part, sessionId,
                                    "${markdownBody().hashCode()}:${replyOccurrence()}:${part.position}",
                                    inlineChoices, onCopyToolContent, proseWidth)
                                is DshInlinePart.Markdown -> DshMarkdown {
                                    attr {
                                        this.contentWidth = proseWidth
                                        bodySize = bodyFontSize()
                                        codeSize = codeFontSize()
                                        content = part.text
                                        darkMode = DshTheme.dark
                                        onLink = onOpenLink
                                    }
                                }
                                is DshInlinePart.Fallback -> Text {
                                    attr {
                                        text(part.text)
                                        lines(Int.MAX_VALUE)
                                        fontSize(14f)
                                        color(DshTheme.secondary)
                                        marginTop(6f)
                                        marginBottom(6f)
                                    }
                                }
                                is DshInlinePart.Choice -> DshInlineChoice(
                                    part,
                                    inlineChoices.key(sessionId, part.id),
                                    inlineChoices,
                                )
                                is DshInlinePart.Checklist -> DshInlineChecklist(
                                    part,
                                    inlineChoices.key(sessionId, part.id),
                                    inlineChoices,
                                )
                                is DshInlinePart.Disclosure -> DshInlineDisclosure(
                                    part,
                                    inlineChoices.key(sessionId, part.id),
                                    inlineChoices,
                                )
                                else -> DshStudyInline(part, sessionId, inlineChoices, proseWidth,
                                    onCopyToolContent, onStudyPrompt, messageId = message.id)
                            }
                        }
                    }
                    vif({ pageStreaming() && (contentProvider?.invoke() ?: message.content).isNotEmpty() }) {
                        Text {
                            attr {
                                text(DshStreamingMarkdown.CURSOR)
                                fontSize(14f)
                                color(DshTheme.strongAccent)
                                marginTop(2f)
                            }
                        }
                    }
                    if (onExportReply != null) {
                        vif({ !pageStreaming() && (contentProvider?.invoke() ?: message.content).isNotBlank() }) {
                            View {
                                attr { flexDirectionRow(); marginTop(4f) }
                                DshReplyAction("复制", "reply-copy.svg") {
                                    onCopyToolContent(contentProvider?.invoke() ?: message.content)
                                }
                                DshReplyAction("更多回复操作", "reply-more.svg") {
                                    val body = contentProvider?.invoke() ?: message.content
                                    val reference = dshStreamingStudyText(body)
                                    inlineChoices.replyMenu(reference.isNotBlank()) { action ->
                                        when (action) {
                                            "export" -> onExportReply(body)
                                            "note" -> inlineChoices.saveReplyNote?.invoke(sessionId, body)
                                            "remember" -> inlineChoices.rememberReply?.invoke(sessionId, message.id, reference)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun ViewContainer<*, *>.DshReplyAction(label: String, icon: String, onClick: () -> Unit) {
    View {
        attr {
            size(48f, 48f)
            alignItemsCenter()
            justifyContentCenter()
            accessibility(label)
        }
        Image {
            attr {
                src(ImageUri.commonAssets(icon))
                size(19f, 19f)
                tintColor(DshTheme.secondary)
            }
        }
        event { click { onClick() } }
    }
}
