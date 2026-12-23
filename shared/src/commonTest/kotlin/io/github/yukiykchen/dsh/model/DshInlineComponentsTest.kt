package io.github.yukiykchen.dsh.model

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull

class DshInlineComponentsTest {
    @Test
    fun bothPeaksStaySelectableWhenTheSliderReversesTheirHeights() {
        val function = StudyFunction("double-peak", -4.0, 4.0)
        for (a in 2..20) {
            val points = (0..160).map {
                val x = -4.0 + it / 20.0
                StudyPoint("", x, function.value(x, a / 10.0))
            }
            val peaks = points.peakIndices()
            assertEquals(2, peaks.size)
            val heights = peaks.map { requireNotNull(points[it].y) }
            assertEquals(a.compareTo(10), heights[1].compareTo(heights[0]))
            val low = points[peaks[if (a > 10) 0 else 1]]
            assertEquals(1, points.filter { kotlin.math.abs(it.x - low.x) <= 1.15 }.peakIndices().size)
        }
    }
    @Test
    fun ordinaryReplyKeepsItsProsePlotAndGradedChoiceInOrder() {
        val plot = """{"id":"p","version":1,"type":"plot","actions":["inspect-local"],"data":{"title":"双峰","description":"比较峰高","kind":"function","function":"double-peak","from":-4,"to":4}}"""
        val quiz = """{"id":"q","version":1,"type":"quiz","actions":["answer-local"],"data":{"title":"小测","questions":[{"id":"one","kind":"single","prompt":"较低峰也可能是局部极大值吗","options":[{"id":"a","label":"能"},{"id":"b","label":"不能"}],"answers":["a"],"explanation":"只与附近比较"}]}}"""
        val text = "解释\n```puretalk\n$plot\n```\n调节右峰\n```puretalk\n$quiz\n```\n结尾"
        val parts = requireNotNull(dshInlineParts(text))
        assertEquals(5, parts.size)
        assertEquals("double-peak", assertIs<StudyPlot>(parts[1]).function?.key)
        val question = assertIs<StudyQuiz>(parts[3]).questions.single()
        assertEquals(true, question.grade("a"))
        assertEquals(false, question.grade("b"))
        val broken = requireNotNull(dshInlineParts(text.replace(plot, "{bad data}")))
        assertIs<DshInlinePart.Fallback>(broken[1])
        assertEquals(parts.drop(2), broken.drop(2))
        assertEquals(parts.first(), broken.first())
        assertNull(dshInlineParts("你好，今天过得怎么样？"))
    }

    @Test
    fun cardStaysBetweenTheTwoMarkdownParagraphs() {
        val parts = requireNotNull(dshInlineParts("周六下午都可以。\n\n$fenced\n\n确定后可以继续聊。"))
        assertEquals(3, parts.size)
        assertEquals("周六下午都可以。", assertIs<DshInlinePart.Markdown>(parts[0]).text.trim())
        val card = assertIs<DshInlinePart.Choice>(parts[1])
        assertEquals("review-time", card.id)
        assertEquals(listOf("14:00", "16:00"), card.options.map { it.label })
        assertEquals("确定后可以继续聊。", assertIs<DshInlinePart.Markdown>(parts[2]).text.trim())
    }

    @Test
    fun plainMarkdownAndQuotedExamplesKeepTheirOriginalRenderer() {
        assertNull(dshInlineParts("可以说 puretalk，但这里只需要正文。"))
        assertNull(dshInlineParts("````markdown\n$fenced\n````"))
        assertNull(dshInlineParts("~~~markdown\n$fenced\n~~~"))
    }

    @Test
    fun unsupportedVersionOrActionUsesTheTextFallback() {
        val fallback = DshInlinePart.Fallback("可选 14:00 或 16:00。")
        assertEquals(listOf(fallback), dshInlineParts(fenced.replace("\"version\":1", "\"version\":2")))
        assertEquals(listOf(fallback), dshInlineParts(fenced.replace("select-local", "send")))
        assertEquals(listOf(fallback), dshInlineParts(fenced.replace("\"16\"", "\"14\"")))
    }

    @Test
    fun repeatedCardIdsCannotShareASelectionWithinOneReply() {
        val parts = requireNotNull(dshInlineParts("$fenced\n$fenced"))
        assertIs<DshInlinePart.Choice>(parts[0])
        assertEquals(DshInlinePart.Fallback("可选 14:00 或 16:00。"), parts[1])
    }

    @Test
    fun malformedAndOversizedPayloadsUseGenericFallback() {
        val fallback = listOf(DshInlinePart.Fallback("此处的交互组件暂不可用。"))
        assertEquals(fallback, dshInlineParts("```puretalk\n{\n```"))
        assertEquals(fallback, dshInlineParts("```puretalk\n${"x".repeat(4097)}\n```"))
        assertEquals(fallback, dshInlineParts("```puretalk\n{"))
    }

    @Test
    fun aPlotOnlyAcceptsRegisteredFunctionsAndPreservesMissingValues() {
        val plot = """{"title":"双峰","description":"比较两座峰","kind":"function","function":"double-peak","from":-4,"to":4}"""
        val parsed = assertIs<StudyPlot>(studyPart("plot", "inspect-local", plot))
        val function = requireNotNull(parsed.function)
        assertEquals(true, function.value(1.65, 2.0)!! > function.value(-1.65, 2.0)!!)
        assertIs<DshInlinePart.Fallback>(studyPart("plot", "inspect-local", plot.replace("double-peak", "eval")))
        val sparse = assertIs<StudyPlot>(studyPart("plot", "inspect-local",
            """{"title":"成绩","description":"未知不算零","kind":"bar","points":[{"x":0,"label":"题 1","y":null},{"x":1,"label":"题 2","y":0}]}"""))
        assertNull(sparse.points.first().y)
        assertEquals(0.0, sparse.points.last().y)
    }

    @Test
    fun streamingTextHidesUnfinishedInteractivePayloadButKeepsCodeSamples() {
        val reply = "解释\n\n```puretalk\n{\"answers\":[\"6\"]"
        assertEquals("解释\n", dshStreamingStudyText(reply))
        val sample = "````markdown\n$fenced\n````"
        assertEquals(sample, dshStreamingStudyText(sample))
    }

    @Test
    fun validQuizGradesSetsAndNumericAnswersWithoutGradingOpenAnswers() {
        val data = """{"title":"小测","questions":[
            {"id":"q1","kind":"multiple","prompt":"二选二","options":[{"id":"a","label":"甲"},{"id":"b","label":"乙"}],"answers":["a","b"],"explanation":"都成立"},
            {"id":"q2","kind":"exact","prompt":"求导","answers":["6"],"explanation":"链式法则"},
            {"id":"q3","kind":"open","prompt":"讨论","explanation":"给依据"}]}"""
        val quiz = assertIs<StudyQuiz>(studyPart("quiz", "answer-local", data))
        assertEquals(true, quiz.questions[0].grade("b,a"))
        assertEquals(false, quiz.questions[0].grade("a"))
        assertEquals(true, quiz.questions[1].grade("６．０"))
        assertEquals(false, quiz.questions[1].grade("9"))
        assertNull(quiz.questions[2].grade("一个论证"))
        assertIs<DshInlinePart.Fallback>(studyPart("quiz", "send", data))
        assertIs<DshInlinePart.Fallback>(studyPart("quiz", "answer-local", data.replace("\"a\",\"b\"", "\"a\",\"c\"")))
    }

    @Test
    fun estimatedGradeRequiresAValidScoreAndAReasonForLostPoints() {
        val data = """{"title":"链式法则批改","question":"求导","score":7,"maxScore":10,
            "rationale":"外层求导正确","errorStep":"第二步漏乘常数 3","followUp":"求 (4x+1)² 的导数"}"""
        val grade = assertIs<StudyGrade>(studyPart("grade", "inspect-local", data))
        assertEquals(7.0, grade.score)
        assertEquals(10.0, grade.maxScore)
        assertEquals("第二步漏乘常数 3", grade.errorStep)
        assertIs<DshInlinePart.Fallback>(studyPart("grade", "send", data))
        assertIs<DshInlinePart.Fallback>(studyPart("grade", "inspect-local", data.replace("\"score\":7", "\"score\":11")))
        assertIs<DshInlinePart.Fallback>(studyPart("grade", "inspect-local", data.replace("第二步漏乘常数 3", "")))
        assertIs<StudyGrade>(studyPart("grade", "inspect-local", data.replace("\"score\":7", "\"score\":10")
            .replace("第二步漏乘常数 3", "")))
    }

    private fun studyPart(type: String, action: String, data: String): DshInlinePart? =
        dshInlineParts("```puretalk\n{\"id\":\"study\",\"type\":\"$type\",\"version\":1," +
            "\"actions\":[\"$action\"],\"data\":$data,\"fallback\":\"阅读正文\"}\n```")?.singleOrNull()

    private val fenced = """
        ```puretalk
        {"id":"review-time","type":"single-choice","version":1,"data":{"question":"几点复习？","options":[{"id":"14","label":"14:00"},{"id":"16","label":"16:00"}]},"actions":["select-local"],"fallback":"可选 14:00 或 16:00。"}
        ```
    """.trimIndent()
}
