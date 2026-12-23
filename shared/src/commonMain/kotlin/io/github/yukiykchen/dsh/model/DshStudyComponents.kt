package io.github.yukiykchen.dsh.model

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sin

internal data class StudyPoint(val label: String, val x: Double, val y: Double?)

// Identify the two maxima on the same samples that are drawn, including after a slider change.
internal fun List<StudyPoint>.peakIndices(): List<Int> = (1 until lastIndex).filter { i ->
    val y = this[i].y ?: return@filter false
    y >= (this[i - 1].y ?: return@filter false) && y > (this[i + 1].y ?: return@filter false)
}

internal data class StudyFunction(val key: String, val from: Double, val to: Double) {
    fun value(x: Double, parameter: Double): Double? = when (key) {
        "double-peak" -> exp(-((x + 1.65) * (x + 1.65))) + parameter * exp(-((x - 1.65) * (x - 1.65)))
        "parabola" -> parameter * x * x
        "sine" -> parameter * sin(x)
        "reciprocal" -> if (abs(x) < 0.035) null else parameter / x
        else -> null
    }
}

internal data class StudyPlot(
    val id: String,
    val title: String,
    val description: String,
    val kind: String,
    val unit: String,
    val points: List<StudyPoint> = emptyList(),
    val function: StudyFunction? = null,
) : DshInlinePart

internal data class StudyStep(val expression: String, val explanation: String)
internal data class StudyDerivation(val id: String, val title: String, val steps: List<StudyStep>) : DshInlinePart

internal enum class StudyQuestionKind { SINGLE, MULTIPLE, EXACT, OPEN }

internal data class StudyQuestion(
    val id: String,
    val kind: StudyQuestionKind,
    val prompt: String,
    val options: List<DshInlinePart.Choice.Option>,
    val expected: Set<String>,
    val explanation: String,
)

internal data class StudyQuiz(val id: String, val title: String, val questions: List<StudyQuestion>) : DshInlinePart
internal data class StudyGrade(
    val id: String, val title: String, val question: String, val score: Double, val maxScore: Double,
    val rationale: String, val errorStep: String?, val followUp: String,
) : DshInlinePart
internal data class StudyReviewCard(val id: String, val front: String, val back: String)
internal data class StudyReview(val id: String, val title: String, val cards: List<StudyReviewCard>) : DshInlinePart
internal data class StudyComparison(val id: String, val title: String, val views: List<StudyComparisonView>) : DshInlinePart
internal data class StudyComparisonView(val id: String, val label: String, val rows: List<DshInlinePart.Choice.Option>)
internal data class StudyPowerEstimate(val id: String, val title: String, val watts: Double, val hours: Double,
    val rate: Double) : DshInlinePart

internal fun StudyQuestion.grade(answer: String): Boolean? = when (kind) {
    StudyQuestionKind.OPEN -> null
    StudyQuestionKind.SINGLE, StudyQuestionKind.MULTIPLE -> answer.split(',').filter(String::isNotBlank).toSet() == expected
    StudyQuestionKind.EXACT -> {
        val input = normalizedAnswer(answer)
        expected.any {
            val reference = normalizedAnswer(it)
            input == reference || (input.toDoubleOrNull()?.let { left ->
                reference.toDoubleOrNull()?.let { right -> left.isFinite() && right.isFinite() && left == right }
            } == true)
        }
    }
}

private fun normalizedAnswer(value: String): String =
    value.trim().lowercase().replace('−', '-').replace('．', '.').replace('，', ',')
        .map { char -> if (char in '０'..'９') '0' + (char - '０') else char }.joinToString("")

internal fun decodeStudyInline(type: String, id: String, envelope: JsonObject, data: JsonObject): DshInlinePart? {
    val title = data.string("title", 100) ?: return null
    return when (type) {
        "plot" -> if (envelope.hasAction("inspect-local")) decodePlot(id, title, data) else null
        "derivation" -> if (envelope.hasAction("toggle-local")) {
            StudyDerivation(id, title, data.objects("steps", 1..8) { step ->
                StudyStep(step.string("expression", 240) ?: return@objects null,
                    step.string("explanation", 340) ?: return@objects null)
            } ?: return null)
        } else null
        "quiz" -> if (envelope.hasAction("answer-local")) {
            StudyQuiz(id, title, data.objects("questions", 1..6, ::decodeQuestion).uniqueBy { it.id } ?: return null)
        } else null
        "grade" -> if (envelope.hasAction("inspect-local")) {
            val maxScore = data.number("maxScore", 1.0..100.0) ?: return null
            val score = data.number("score", 0.0..maxScore) ?: return null
            val errorStep = data.string("errorStep", 400)
            if (score < maxScore && errorStep == null) return null
            StudyGrade(id, title, data.string("question", 260) ?: return null, score, maxScore,
                data.string("rationale", 500) ?: return null, errorStep,
                data.string("followUp", 260) ?: return null)
        } else null
        "review" -> if (envelope.hasAction("review-local")) {
            StudyReview(id, title, data.objects("cards", 1..8) { row ->
                StudyReviewCard(row.validId() ?: return@objects null, row.string("front", 180) ?: return@objects null,
                    row.string("back", 400) ?: return@objects null)
            }.uniqueBy { it.id } ?: return null)
        } else null
        "comparison" -> if (envelope.hasAction("inspect-local")) {
            StudyComparison(id, title, data.objects("views", 2..4) { row ->
                StudyComparisonView(row.validId() ?: return@objects null,
                    row.string("label", 40) ?: return@objects null, row.options("rows", 1..6) ?: return@objects null)
            }.uniqueBy { it.id } ?: return null)
        } else null
        "power-estimate" -> if (envelope.hasAction("adjust-local")) {
            StudyPowerEstimate(id, title, data.number("watts", 0.0..10000.0) ?: return null,
                data.number("hours", 0.0..24.0) ?: return null, data.number("rate", 0.0..20.0) ?: return null)
        } else null
        else -> null
    }
}

private fun decodeQuestion(data: JsonObject): StudyQuestion? {
    val kind = when (data.string("kind", 16)) {
        "single" -> StudyQuestionKind.SINGLE
        "multiple" -> StudyQuestionKind.MULTIPLE
        "exact" -> StudyQuestionKind.EXACT
        "open" -> StudyQuestionKind.OPEN
        else -> return null
    }
    val options = if (kind <= StudyQuestionKind.MULTIPLE) data.options("options", 2..6) ?: return null else emptyList()
    val expected = if (kind == StudyQuestionKind.OPEN) emptySet() else {
        val raw = data["answers"] as? JsonArray ?: return null
        if (raw.size !in 1..6) return null
        raw.map { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content
            ?.takeIf { v -> v.isNotBlank() && v.length <= 80 } ?: return null }.toSet()
    }
    if (kind == StudyQuestionKind.SINGLE && expected.size != 1) return null
    if (options.isNotEmpty() && expected.any { answer -> options.none { it.id == answer } }) return null
    return StudyQuestion(data.validId() ?: return null, kind, data.string("prompt", 260) ?: return null, options,
        expected, data.string("explanation", 500) ?: return null)
}

private fun decodePlot(id: String, title: String, data: JsonObject): StudyPlot? {
    val kind = data.string("kind", 16) ?: return null
    val description = data.string("description", 240) ?: return null
    val unit = data.string("unit", 20).orEmpty()
    if (kind == "function") {
        val key = data.string("function", 16)?.takeIf { it in setOf("double-peak", "parabola", "sine", "reciprocal") }
            ?: return null
        val from = data.number("from", -20.0..20.0) ?: return null
        val to = data.number("to", -20.0..20.0) ?: return null
        if (from >= to) return null
        return StudyPlot(id, title, description, kind, unit, function = StudyFunction(key, from, to))
    }
    if (kind !in setOf("line", "bar", "scatter")) return null
    val points = data.objects("points", 1..24) { value ->
        val x = value.number("x", -1.0e7..1.0e7) ?: return@objects null
        val label = value.string("label", 45) ?: return@objects null
        val y = if (value["y"] == kotlinx.serialization.json.JsonNull) null else
            value.number("y", -1.0e7..1.0e7) ?: return@objects null
        StudyPoint(label, x, y)
    } ?: return null
    return StudyPlot(id, title, description, kind, unit, points)
}

private inline fun <T> JsonObject.objects(key: String, range: IntRange, decode: (JsonObject) -> T?): List<T>? {
    val entries = this[key] as? JsonArray ?: return null
    if (entries.size !in range) return null
    return entries.map { decode(it as? JsonObject ?: return null) ?: return null }
}

private fun <T, K> List<T>?.uniqueBy(key: (T) -> K): List<T>? =
    this?.takeIf { it.distinctBy(key).size == it.size }

private fun JsonObject.number(key: String, range: ClosedFloatingPointRange<Double>): Double? =
    (this[key] as? JsonPrimitive)?.takeUnless { it.isString }?.doubleOrNull?.takeIf { it.isFinite() && it in range }
