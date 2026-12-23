package io.github.yukiykchen.dsh.model

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull

internal sealed interface DshInlinePart {
    data class Markdown(val text: String) : DshInlinePart
    data class LocalCode(val language: String, val source: String, val position: Int) : DshInlinePart
    data class Fallback(val text: String) : DshInlinePart
    data class Choice(val id: String, val question: String, val options: List<Option>) : DshInlinePart {
        data class Option(val id: String, val label: String)
    }
    data class Checklist(val id: String, val title: String, val items: List<Choice.Option>) : DshInlinePart
    data class Disclosure(val id: String, val label: String, val detail: String) : DshInlinePart
}

private const val MAX_PAYLOAD_LENGTH = 4096
private const val DEFAULT_FALLBACK = "此处的交互组件暂不可用。"
private val fenceLine = Regex("^ {0,3}(`{3,}|~{3,})(.*)$")
private val componentId = Regex("[A-Za-z0-9_-]{1,64}")

/** Reads top-level `puretalk` fences in reply order. Producers assign card IDs unique to the conversation. */
internal fun dshInlineParts(markdown: String, localCode: Boolean = false): List<DshInlinePart>? {
    if ("puretalk" !in markdown && (!localCode || ("```" !in markdown && "~~~" !in markdown))) return null
    val parts = mutableListOf<DshInlinePart>()
    val seenIds = mutableSetOf<String>()
    val text = StringBuilder()
    val payload = StringBuilder()
    var fence = ""
    var insideComponent = false
    var language = ""
    var opening = ""
    var position = 0

    for (line in markdown.lineSequence()) {
        val match = fenceLine.matchEntire(line)
        val marker = match?.groupValues?.get(1).orEmpty()
        val info = match?.groupValues?.get(2)?.trim().orEmpty()
        if (fence.isEmpty() && marker.isNotEmpty()) {
            fence = marker
            if (localCode && position < 8 && info.lowercase() in listOf("py", "python", "python3", "html", "htm")) {
                language = if (info.startsWith("ht", true)) "html" else "python"
                opening = line
                if (text.isNotBlank()) parts.add(DshInlinePart.Markdown(text.toString()))
                text.clear()
                continue
            }
            insideComponent = marker.startsWith('`') && info == "puretalk"
            if (insideComponent) {
                if (text.isNotBlank()) parts.add(DshInlinePart.Markdown(text.toString()))
                text.clear()
                continue
            }
        } else if (fence.isNotEmpty() && marker.startsWith(fence) && info.isEmpty()) {
            fence = ""
            if (language.isNotEmpty()) {
                val source = payload.toString().removeSuffix("\n")
                if (source.isNotBlank() && source.length <= 32768) {
                    parts.add(DshInlinePart.LocalCode(language, source, position++))
                } else text.append(opening).append('\n').append(payload).append(line).append('\n')
                payload.clear()
                language = ""
                continue
            }
            if (insideComponent) {
                parts.add(decodeInlinePart(payload.toString(), seenIds))
                payload.clear()
                insideComponent = false
                continue
            }
        }
        if (language.isNotEmpty()) {
            payload.append(line).append('\n')
        } else if (insideComponent) {
            // Keep at most one extra character so an oversized JSON block always fails validation.
            val remaining = MAX_PAYLOAD_LENGTH + 1 - payload.length
            if (remaining > 0) payload.append(line.take(remaining))
            if (payload.length <= MAX_PAYLOAD_LENGTH) payload.append('\n')
        } else {
            text.append(line).append('\n')
        }
    }

    if (insideComponent) parts.add(DshInlinePart.Fallback(DEFAULT_FALLBACK))
    if (language.isNotEmpty()) text.append(opening).append('\n').append(payload)
    if (parts.isEmpty()) return null
    if (text.isNotBlank()) parts.add(DshInlinePart.Markdown(text.toString().removeSuffix("\n")))
    return parts
}

/** Keep answer keys and incomplete component payloads out of the streamed Markdown. */
internal fun dshStreamingStudyText(markdown: String): String {
    if ("puretalk" !in markdown) return markdown
    var fence = ""
    var component = false
    val visible = mutableListOf<String>()
    for (line in markdown.lineSequence()) {
        val match = fenceLine.matchEntire(line)
        val marker = match?.groupValues?.get(1).orEmpty()
        val info = match?.groupValues?.get(2)?.trim().orEmpty()
        if (fence.isEmpty() && marker.isNotEmpty()) {
            fence = marker
            component = marker.startsWith('`') && info == "puretalk"
            if (component) continue
        } else if (fence.isNotEmpty() && marker.startsWith(fence) && info.isEmpty()) {
            fence = ""
            if (component) {
                component = false
                continue
            }
        }
        if (!component) visible.add(line)
    }
    return visible.joinToString("\n")
}

private fun decodeInlinePart(payload: String, seenIds: MutableSet<String>): DshInlinePart {
    val obj = if (payload.length <= MAX_PAYLOAD_LENGTH) {
        runCatching { Json.parseToJsonElement(payload) as? JsonObject }.getOrNull()
    } else null
    val fallback = DshInlinePart.Fallback(obj?.string("fallback", 240) ?: DEFAULT_FALLBACK)
    if (obj == null) return fallback
    val version = obj["version"] as? JsonPrimitive
    if (version == null || version.isString || version.intOrNull != 1) return fallback
    val id = obj.validId() ?: return fallback
    val data = obj["data"] as? JsonObject ?: return fallback
    val type = obj.string("type", 32) ?: return fallback
    val card = when (type) {
        "single-choice" -> {
            if (!obj.hasAction("select-local")) return fallback
            val question = data.string("question", 120) ?: return fallback
            val options = data.options("options", 2..6) ?: return fallback
            DshInlinePart.Choice(id, question, options)
        }
        "checklist" -> {
            if (!obj.hasAction("toggle-local")) return fallback
            val title = data.string("title", 120) ?: return fallback
            val items = data.options("items", 1..8) ?: return fallback
            DshInlinePart.Checklist(id, title, items)
        }
        "disclosure" -> {
            if (!obj.hasAction("toggle-local")) return fallback
            val label = data.string("label", 80) ?: return fallback
            val detail = data.string("detail", 2000) ?: return fallback
            DshInlinePart.Disclosure(id, label, detail)
        }
        else -> decodeStudyInline(type, id, obj, data) ?: return fallback
    }
    return if (seenIds.add(id)) card else fallback
}

internal fun JsonObject.validId(): String? = string("id", 64)?.takeIf(componentId::matches)

internal fun JsonObject.hasAction(action: String): Boolean =
    this["actions"] == JsonArray(listOf(JsonPrimitive(action)))

internal fun JsonObject.options(key: String, sizeRange: IntRange): List<DshInlinePart.Choice.Option>? {
    val entries = this[key] as? JsonArray ?: return null
    if (entries.size !in sizeRange) return null
    val ids = mutableSetOf<String>()
    return entries.map { entry ->
        val option = entry as? JsonObject ?: return null
        val id = option.validId() ?: return null
        val label = option.string("label", 80) ?: return null
        if (!ids.add(id)) return null
        DshInlinePart.Choice.Option(id, label)
    }
}

internal fun JsonObject.string(key: String, maxLength: Int): String? =
    (get(key) as? JsonPrimitive)?.takeIf { it.isString }?.content
        ?.takeIf { it.isNotBlank() && it.length <= maxLength }
