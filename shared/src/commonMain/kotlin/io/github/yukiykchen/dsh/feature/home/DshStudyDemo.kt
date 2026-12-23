package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.ViewContainer
import io.github.yukiykchen.dsh.model.*
import io.github.yukiykchen.dsh.model.DshInlinePart.Choice.Option

internal fun ViewContainer<*, *>.DshStudyCalculusDemo(
    store: DshInlineChoiceSelections, width: Float, copy: (String) -> Unit,
) {
    DshStudyNote { "两个峰顶都可能是局部极大值。调节右峰高度，比较哪一处是图上最高点。" }
    val example = StudyPlot("peaks", "双峰函数 · 比较极值和最值",
        "左、右各有一处峰值。参数 a 调整右峰，点按图或用下方按钮读取坐标。", "function", "",
        function = StudyFunction("double-peak", -4.0, 4.0))
    DshStudyInline(example, "builtin-demo", store, width, copy)
    DshStudyNote { "再看渐近线。判断方向时，区分 x 趋近一个有限值和 x 趋向无穷大。" }
    DshStudyInline(StudyComparison("asymptotes", "三种渐近线", listOf(
        StudyComparisonView("vertical", "竖直", listOf(Option("line", "x = 0"), Option("example", "f(x) = 1/x 在 x → 0 时发散。"))),
        StudyComparisonView("horizontal", "水平", listOf(Option("line", "y = 0"), Option("example", "f(x) = 1/x 在 x → ±∞ 时趋于 0。"))),
        StudyComparisonView("oblique", "斜", listOf(Option("line", "y = x"), Option("example", "f(x) = x + 1/x 与 y = x 的差趋于 0。"))),
    )), "builtin-demo", store, width, copy)
    val chainRule = StudyDerivation("chain-rule-demo", "链式法则推导", listOf(
        StudyStep("u = 3x + 1,  y = u²", "先把复合函数拆成外函数和内函数。"),
        StudyStep("dy/du = 2u,  du/dx = 3", "分别求导，再把两个导数相乘。"),
        StudyStep("dy/dx = 2(3x + 1) × 3 = 6(3x + 1)", "漏乘 3 是这一题常见的错误。"),
    ))
    DshStudyInline(chainRule, "builtin-demo", store, width, copy)
    val limitRule = StudyDerivation("limit-rule-demo", "洛必达法则中的链式法则", listOf(
        StudyStep("e^(3x) − 1 → 0,  x → 0", "当 x 趋近 0 时是 0/0 型。分母导数为 1。"),
        StudyStep("(e^(3x) − 1)′ = e^(3x) × 3", "外层指数函数求导后，还要乘以内层 3x 的导数。"),
        StudyStep("lim (3e^(3x) / 1) = 3", "当 x 趋近 0 时，指数项趋近 1。"),
    ))
    DshStudyInline(StudyQuiz("calculus-quiz", "练一轮 · 极值、渐近线与求导", listOf(
        StudyQuestion("extremum", StudyQuestionKind.SINGLE, "一个局部极大值是否一定是全局最大值？",
            listOf(Option("yes", "一定是"), Option("no", "不一定")), setOf("no"),
            "局部极大值只与附近点比较。全局最大值要与定义域里所有点比较。"),
        StudyQuestion("asymptote", StudyQuestionKind.MULTIPLE, "选出 f(x) = 1/x 的渐近线。",
            listOf(Option("x", "x = 0"), Option("y", "y = 0"), Option("diag", "y = x")), setOf("x", "y"),
            "靠近 x = 0 时函数发散。x 趋向正或负无穷时，函数趋于 0。"),
        StudyQuestion("chain", StudyQuestionKind.EXACT, "y = (3x + 1)²，求 x = 0 处的导数。",
            emptyList(), setOf("6"), "链式法则给出 y′ = 6(3x + 1)。把 x = 0 代入，得到 6。"),
    )), "builtin-demo", store, width, copy, remediation = mapOf("chain" to chainRule))
    DshStudyInline(StudyQuiz("calculus-limit-quiz", "加练 · 洛必达法则", listOf(
        StudyQuestion("limit", StudyQuestionKind.EXACT, "用洛必达法则求 (e^(3x) − 1) / x 在 x → 0 时的极限。",
            emptyList(), setOf("3"), "指数的内层是 3x。分子导数为 3e^(3x)，分母导数为 1，极限为 3。"),
    )), "builtin-demo", store, width, copy, remediation = mapOf("limit" to limitRule))
    DshStudyInline(StudyReview("calculus-review", "复习卡 · 把容易漏的步骤记下来", listOf(
        StudyReviewCard("global", "什么时候要比较整个定义域？", "判断全局最大值或最小值时，需要比较整个定义域。"),
        StudyReviewCard("chain", "求 (2x − 1)³ 的导数时，内层贡献了什么？", "内层导数是 2，最后得到 6(2x − 1)²。"),
    )), "builtin-demo", store, width, copy)
}

internal fun ViewContainer<*, *>.DshStudyExtraExamples(store: DshInlineChoiceSelections, width: Float) {
    DshInlineChoice(
        DshInlinePart.Choice("time", "周六几点复习？", listOf(Option("14", "14:00"), Option("16", "16:00"))),
        store.key("builtin-demo", "time"), store,
    )
    DshInlineChecklist(
        DshInlinePart.Checklist("work", "复习清单", listOf(Option("notes", "回顾链式法则"), Option("exercise", "完成一道练习"))),
        store.key("builtin-demo", "work"), store,
    )
    DshStudyInline(StudyPowerEstimate("power", "软路由一年用多少电？", 12.0, 24.0, 0.65),
        "builtin-demo", store, width, {})
    DshStudyInline(StudyComparison("screens", "按用途对比屏幕", listOf(
        StudyComparisonView("programming", "编程", listOf(Option("a", "屏幕 A · 27 英寸 4K，字体更细腻"),
            Option("b", "屏幕 B · 27 英寸 2K，最低亮度未知"))),
        StudyComparisonView("gaming", "游戏", listOf(Option("a", "屏幕 A · 60 Hz，响应时间未知"),
            Option("b", "屏幕 B · 165 Hz，优先考虑高帧率游戏"))),
    )), "builtin-demo", store, width, {})
}
