package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.TextArea
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.model.*
import io.github.yukiykchen.dsh.ui.DshTheme
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal fun ViewContainer<*, *>.DshStudyInline(
    part: DshInlinePart,
    sessionId: String,
    selections: DshInlineChoiceSelections,
    width: Float,
    copy: (String) -> Unit,
    ask: ((String) -> Unit)? = null,
    remediation: Map<String, StudyDerivation> = emptyMap(),
    messageId: String = "",
) {
    when (part) {
        is StudyPlot -> DshStudyPlot(part, selections.key(sessionId, part.id), selections, width,
            selections.cardEntrance(sessionId, messageId, part.id))
        is StudyDerivation -> DshStudyDerivation(part, selections.key(sessionId, part.id), selections, copy)
        is StudyQuiz -> DshStudyQuiz(part, sessionId, selections.key(sessionId, part.id), selections, width,
            ask, remediation, copy, selections.cardEntrance(sessionId, messageId, part.id))
        is StudyGrade -> DshStudyGrade(part, selections.key(sessionId, part.id), selections, ask)
        is StudyReview -> DshStudyReview(part, selections.key(sessionId, part.id), selections)
        is StudyComparison -> DshStudyComparison(part, selections.key(sessionId, part.id), selections)
        is StudyPowerEstimate -> DshStudyEstimate(part, selections.key(sessionId, part.id), selections, width)
        else -> Unit
    }
}

private fun ViewContainer<*, *>.DshStudyDerivation(
    card: StudyDerivation, key: String, store: DshInlineChoiceSelections, copy: (String) -> Unit,
) {
    DshInlineSurface {
        DshInlineLabel { card.title }
        card.steps.forEachIndexed { index, step ->
            val expanded = { store.selected("$key:$index") == "1" }
            DshInlineButton({ (if (expanded()) "收起" else "展开") + "第 ${index + 1} 步" }, expanded) {
                store.toggle("$key:$index")
            }
            vif(expanded) {
                Text {
                    attr {
                        text(step.expression)
                        lines(Int.MAX_VALUE)
                        fontSize(17f)
                        lineHeight(25f)
                        color(DshTheme.primary)
                        marginTop(9f)
                    }
                }
                DshStudyNote { step.explanation }
                DshStudyButton("复制原式") { copy(step.expression) }
            }
        }
    }
}

private fun ViewContainer<*, *>.DshStudyQuiz(
    quiz: StudyQuiz, sessionId: String, key: String, store: DshInlineChoiceSelections, width: Float,
    ask: ((String) -> Unit)?,
    remediation: Map<String, StudyDerivation>, copy: (String) -> Unit,
    entrance: (() -> Boolean)?,
) {
    val attempt = { store.selected("$key:attempt").toIntOrNull() ?: 1 }
    val submitted = { store.selected("$key:submitted") == "1" }
    val answerKey = { id: String -> "$key:${attempt()}:answer:$id" }
    val stepsKey = { id: String -> "$key:${attempt()}:steps:$id" }
    val photoKey = { id: String -> "$key:${attempt()}:photo:$id" }
    val answered = { question: StudyQuestion ->
        store.selected(answerKey(question.id)).isNotBlank() ||
            (question.kind == StudyQuestionKind.OPEN && store.selected(photoKey(question.id)).isNotBlank())
    }
    val valid = { quiz.questions.all(answered) }
    val instant = quiz.questions.singleOrNull()?.kind == StudyQuestionKind.SINGLE
    DshInlineSurface(if (instant) "单选题" else "答题卡", {
        when {
            submitted() -> "第 ${attempt()} 次练习 · 已提交"
            instant -> "点选答案，立即查看解析"
            else -> "第 ${attempt()} 次练习 · 已完成 ${quiz.questions.count(answered)}/${quiz.questions.size}"
        }
    }, entrance) {
        DshInlineLabel { quiz.title }
        vbind(attempt) {
            for ((index, question) in quiz.questions.withIndex()) {
                val id = answerKey(question.id)
                val imageKey = photoKey(question.id)
                val kind = when (question.kind) {
                    StudyQuestionKind.SINGLE -> "单选"
                    StudyQuestionKind.MULTIPLE -> "多选"
                    StudyQuestionKind.EXACT -> "填空"
                    StudyQuestionKind.OPEN -> "开放题"
                }
                Text {
                    attr {
                        text("${index + 1}. ${question.prompt}")
                        lines(Int.MAX_VALUE); fontSize(15f); marginTop(16f)
                        color(DshTheme.primary)
                    }
                }
                if (!instant) DshStudyNote { kind }
                vif({ !submitted() }) {
                    if (question.options.isEmpty()) {
                        DshStudyInput("填写答案", id, store)
                    } else {
                        for (option in question.options) {
                            val selected = { option.id in store.selected(id).split(',') }
                            DshInlineButton({ (if (selected()) "已选 · " else "") + option.label }, selected) {
                                if (question.kind == StudyQuestionKind.SINGLE) {
                                    if (!submitted()) {
                                        store.select(id, option.id)
                                        if (quiz.questions.size == 1) store.select("$key:submitted", "1")
                                    }
                                } else {
                                    val items = store.selected(id).split(',').filter(String::isNotEmpty).toMutableSet()
                                    if (!items.remove(option.id)) items.add(option.id)
                                    store.select(id, items.sorted().joinToString(","))
                                }
                            }
                        }
                    }
                    DshStudyInput("计算步骤（选填）", stepsKey(question.id), store)
                    store.photos?.let { photos ->
                        DshInlineButton({ if (store.selected(imageKey).isBlank()) "添加手写图" else "更换手写图" }, { false }) {
                            photos.pick { image ->
                                if (submitted() || imageKey != photoKey(question.id)) {
                                    photos.remove(image)
                                } else {
                                    val previous = store.selected(imageKey)
                                    store.select(imageKey, image)
                                    if (previous.isNotBlank() && previous != image) photos.remove(previous)
                                }
                            }
                        }
                        vif({ store.selected(imageKey).isNotBlank() }) {
                            DshStudyButton("移除手写图") {
                                val old = store.selected(imageKey)
                                store.select(imageKey, "")
                                photos.remove(old)
                            }
                        }
                    }
                }
                store.photos?.let { photos ->
                    vif({ store.selected(imageKey).isNotBlank() }) {
                        DshStudyButton("查看手写图") { photos.open(store.selected(imageKey)) }
                    }
                }
                vif(submitted) {
                    val answer = store.selected(id)
                    val result = question.grade(answer)
                    val displayed = if (question.options.isEmpty()) answer else question.options
                        .filter { it.id in answer.split(',') }.joinToString("、") { it.label }
                    DshStudyNote { "你的答案  ${displayed.ifBlank { "见手写图" }}" }
                    Text {
                        attr {
                            marginTop(10f); fontSize(15f)
                            color(when (result) { true -> DshTheme.success; false -> DshTheme.error; null -> DshTheme.secondary })
                            text(when (result) { true -> "正确 · 1 分"; false -> "待巩固 · 0 分"; null -> "开放题 · 可请求 AI 估分" })
                        }
                    }
                    if (result != null) {
                        DshStudyNote { question.explanation }
                        if (!result) {
                            remediation[question.id]?.let { derivation ->
                                val detailKey = "$id:remediation"
                                val expanded = { store.selected(detailKey) == "1" }
                                DshInlineButton({ if (expanded()) "收起链式法则讲解" else "查看扣分步骤 · 链式法则" }, expanded) {
                                    store.toggle(detailKey)
                                }
                                vif(expanded) { DshStudyDerivation(derivation, detailKey, store, copy) }
                            }
                            val savedKey = "$key:saved:${question.id}"
                            DshInlineButton({ if (store.selected(savedKey) == "1") "已加入错题本" else "加入错题本" },
                                { store.selected(savedKey) == "1" }) {
                                store.saveStudyMistake(savedKey, question.prompt, question.explanation)
                            }
                        }
                        if (ask != null) DshStudyButton("再练一题") { ask(practicePrompt(question.prompt, question.explanation)) }
                    }
                    if (ask != null) {
                        vif({ result == null || store.selected(imageKey).isNotBlank() }) {
                            val withPhoto = store.selected(imageKey).isNotBlank()
                            DshStudyButton(if (withPhoto) "用手写图请求批改" else "请模型估分") {
                                val task = if (result == null) "给出 AI 估分，并说明评分依据" else "检查手写计算过程并指出错误步骤"
                                val prompt = "请$task。用下方约定生成一张批改卡，保留可单独阅读的正文。" +
                                    "如果图片或作答无法辨认，请说明需要补充什么，先不要估分。\n题目：${question.prompt}\n" +
                                    "我的文字作答：$displayed\n计算草稿：${store.selected(stepsKey(question.id))}\n" +
                                    "评分参考：${question.explanation}\n\n$gradeFormat"
                                val image = store.selected(imageKey)
                                if (image.isNotBlank()) store.photos?.review?.invoke(sessionId, prompt, image) else ask(prompt)
                            }
                        }
                    }
                }
            }
        }
        vif({ !submitted() && valid() }) {
            DshStudyButton("提交批改") { store.select("$key:submitted", "1") }
        }
        vif({ !instant && !submitted() && !valid() }) { DshStudyNote { "完成所有题目后可以提交批改" } }
        vif(submitted) {
            val graded = quiz.questions.filter { it.kind != StudyQuestionKind.OPEN }
            val points = graded.mapIndexed { index, question ->
                StudyPoint("题 ${quiz.questions.indexOf(question) + 1}", index.toDouble(),
                    if (question.grade(store.selected(answerKey(question.id))) == true) 1.0 else 0.0)
            }
            if (points.isNotEmpty() && !instant) {
                DshStudyNote { "客观题得分 ${points.sumOf { it.y ?: 0.0 }.toInt()}/${points.size}" }
                DshStudyPlot(StudyPlot("scores", "逐题成绩", "点击柱子查看题号与分数。", "bar", " 分", points),
                    "$key:result:${attempt()}", store, (width - 24f).coerceAtLeast(160f))
            }
            DshStudyButton("再练一次") {
                store.select("$key:attempt", (attempt() + 1).toString())
                store.select("$key:submitted", "")
            }
        }
    }
}

private fun ViewContainer<*, *>.DshStudyInput(hint: String, key: String, store: DshInlineChoiceSelections) {
    TextArea {
        attr {
            text(store.selected(key)); placeholder(hint); editable(true)
            minHeight(44f); maxHeight(100f)
            marginTop(6f); fontSize(14f); color(DshTheme.primary)
            backgroundColor(DshTheme.surface); borderRadius(10f)
        }
        event { textDidChange { store.select(key, it.text.take(1200)) } }
    }
}

private fun practicePrompt(question: String, reason: String): String =
    "请根据下面的题目和错因出一道不同但考查同一知识点的题。用可作答的 quiz 卡展示，" +
        "正确答案只放入卡片 JSON，正文先不要揭晓。\n原题：$question\n复习依据：$reason"

private val gradeFormat = "批改卡使用 puretalk 围栏，内放版本 1 的 grade JSON 对象，" +
    "id 在会话内唯一，actions 为 [\"inspect-local\"]，提供文字 fallback。" +
    "data 含 title、question（原题）、score、maxScore（总分 10）、rationale（评分依据）、" +
    "errorStep（失分时必填，说明首个错误步骤或缺失依据）、followUp（一道同类新题的题面）。"

private fun ViewContainer<*, *>.DshStudyGrade(
    card: StudyGrade, key: String, store: DshInlineChoiceSelections, ask: ((String) -> Unit)?,
) {
    DshInlineSurface {
        DshInlineLabel { card.title }
        DshStudyNote { "AI 估分 · ${card.score.studyNumber()} / ${card.maxScore.studyNumber()} 分" }
        DshStudyNote { card.question }
        DshStudyNote { "评分依据：${card.rationale}" }
        card.errorStep?.let { step ->
            DshStudyNote { "失分位置：$step" }
            val savedKey = "$key:saved"
            DshInlineButton({ if (store.selected(savedKey) == "1") "已加入错题本" else "加入错题本" },
                { store.selected(savedKey) == "1" }) {
                store.saveStudyMistake(savedKey, card.question, step)
            }
        }
        DshStudyNote { "复练题：${card.followUp}" }
        if (ask != null) DshStudyButton("再练一题") {
            ask("请把这道题做成一张可作答的 quiz 卡，正确答案只放入卡片 JSON。\n${card.followUp}")
        }
    }
}

private fun ViewContainer<*, *>.DshStudyReview(
    card: StudyReview, key: String, store: DshInlineChoiceSelections, ask: ((String) -> Unit)? = null,
) {
    val current = { (store.selected("$key:index").toIntOrNull() ?: 0).coerceIn(card.cards.indices) }
    DshInlineSurface {
        DshInlineLabel { card.title }
        vbind(current) {
            val item = card.cards[current()]
            val itemKey = "$key:${item.id}"
            val flipped = { store.selected("$itemKey:face") == "1" }
            DshStudyNote { "${current() + 1}/${card.cards.size} · ${store.selected("$itemKey:known").ifEmpty { "待复习" }}" }
            DshInlineLabel { if (flipped()) item.back else item.front }
            DshInlineButton({ if (flipped()) "返回题面" else "翻面看解释" }, flipped) { store.toggle("$itemKey:face") }
            View {
                attr { flexDirectionRow(); flexWrapWrap() }
                DshStudyButton("上一张") { store.select("$key:index", (current() - 1).coerceAtLeast(0).toString()) }
                DshStudyButton("下一张") { store.select("$key:index", (current() + 1).coerceAtMost(card.cards.lastIndex).toString()) }
                DshStudyButton("已掌握") { store.select("$itemKey:known", "已掌握") }
                DshStudyButton("还需复习") { store.select("$itemKey:known", "还需复习") }
                if (ask != null) DshStudyButton("按错因再练一题") { ask(practicePrompt(item.front, item.back)) }
            }
        }
    }
}

private fun ViewContainer<*, *>.DshStudyComparison(card: StudyComparison, key: String, store: DshInlineChoiceSelections) {
    val active = { card.views.find { it.id == store.selected(key) } ?: card.views.first() }
    DshInlineSurface {
        DshInlineLabel { card.title }
        View {
            attr { flexDirectionRow(); flexWrapWrap() }
            for (view in card.views) {
                View {
                    attr { marginRight(6f) }
                    DshInlineButton({ view.label }, { active().id == view.id }) { store.select(key, view.id) }
                }
            }
        }
        vbind(active) {
            active().rows.forEach { DshStudyNote { it.label } }
        }
    }
}

private fun ViewContainer<*, *>.DshStudyEstimate(
    card: StudyPowerEstimate, key: String, store: DshInlineChoiceSelections, width: Float,
) {
    val watts = { store.selected("$key:w").toDoubleOrNull() ?: card.watts }
    val hours = { store.selected("$key:h").toDoubleOrNull() ?: card.hours }
    val price = { store.selected("$key:p").toDoubleOrNull() ?: card.rate }
    DshInlineSurface {
        DshInlineLabel { card.title }
        DshStudyNote { "示例参数。年用电约 ${(watts() * hours() * 365 / 1000).studyNumber()} kWh，" +
            "年电费约 ${(watts() * hours() * price() * 365 / 1000).studyNumber()} 元。" }
        val controls = listOf(Triple("功率 W", watts, 1.0), Triple("每天小时", hours, 1.0), Triple("电价 元/kWh", price, 0.1))
        controls.forEachIndexed { index, (title, read, step) ->
            val suffix = listOf("w", "h", "p")[index]
            val upper = listOf(10000.0, 24.0, 20.0)[index]
            DshStudyNote { "$title  ${read().studyNumber()}" }
            View {
                attr { flexDirectionRow(); width((width - 24f).coerceAtLeast(160f)) }
                DshStudyButton("−${step.studyNumber()}") { store.select("$key:$suffix", (read() - step).coerceAtLeast(0.0).toString()) }
                DshStudyButton("+${step.studyNumber()}") { store.select("$key:$suffix", (read() + step).coerceAtMost(upper).toString()) }
            }
        }
    }
}

private fun DshInlineChoiceSelections.mistakesKey(): String = key("local-study", "mistakes")

private fun DshInlineChoiceSelections.readMistakes(): List<JsonObject> =
    runCatching { Json.parseToJsonElement(selected(mistakesKey())) as? JsonArray }.getOrNull()
        ?.mapNotNull { it as? JsonObject }.orEmpty()

private fun DshInlineChoiceSelections.saveStudyMistake(id: String, question: String, explanation: String) {
    val current = readMistakes()
    if (current.none { it.string("id", 512) == id }) {
        val entry = JsonObject(mapOf("id" to JsonPrimitive(id), "front" to JsonPrimitive(question),
            "back" to JsonPrimitive(explanation)))
        select(mistakesKey(), JsonArray((listOf(entry) + current).take(100)).toString())
    }
    select(id, "1")
}

internal fun ViewContainer<*, *>.DshStudyShelf(store: DshInlineChoiceSelections, ask: (String) -> Unit) {
    vbind({ store.selected(store.mistakesKey()) }) {
        val cards = store.readMistakes().mapIndexedNotNull { index, entry ->
            val front = entry.string("front", 260) ?: return@mapIndexedNotNull null
            val back = entry.string("back", 500) ?: return@mapIndexedNotNull null
            StudyReviewCard(entry.string("id", 512) ?: "mistake-$index", front, back)
        }
        if (cards.isEmpty()) {
            DshInlineSurface {
                DshInlineLabel { "错题本" }
                DshStudyNote { "批改后可以把需要复习的题加入这里。" }
            }
        } else DshStudyReview(StudyReview("mistakes", "错题本 · ${cards.size} 题", cards),
            store.key("local-study", "review-progress"), store, ask)
    }
}
