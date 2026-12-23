package io.github.yukiykchen.dsh.model

import java.io.File
import java.awt.event.MouseEvent
import java.awt.event.MouseAdapter
import javax.swing.JPanel
import kotlinx.serialization.json.*

fun main() {
    val summary = compactRunLog("输入 · scores.csv\n有效人数 4\n平均分 70\n及格率 75%\n最高分 100\n已生成文件",true)
    check(summary.startsWith("平均分 70\n及格率 75%"))
    check(compactRunLog("Step 1\nStep 2\nStep 3\nStep 4\nStep 5\nStep 6\n42",true).endsWith("Step 6\n42"))
    val reply = File(".hvigor/104-reply.md").readText()
    val parts = checkNotNull(dshInlineParts(reply, true))
    check(parts.size == 3 && parts.first() is DshInlinePart.Markdown && parts.last() is DshInlinePart.Markdown)
    val card = parts[1] as DshInlinePart.LocalCode
    check(card.language == "python" && card.source == File("scripts/local-python/fixture.py").readText().trimEnd())
    File(".hvigor/104-code.py").writeText(card.source)
    check(dshInlineParts(reply) == null)
    check(dshInlineParts("hello",true) == null)
    check(dshInlineParts("```python\nprint(1)",true) == null)
    check(dshInlineParts("```js\nalert(1)\n```",true) == null)
    check(dshInlineParts("````text\n$reply\n````",true) == null)
    val mixed = checkNotNull(dshInlineParts(reply+"\n~~~html\n<h1>Hello</h1>\n~~~\n```puretalk\n{\n```\ntail",true))
    check(mixed.filterIsInstance<DshInlinePart.LocalCode>().map { it.position } == listOf(0,1))
    check(mixed.last() is DshInlinePart.Markdown && mixed.any { it is DshInlinePart.Fallback })
    println("Kotlin replay and mixed fence checks passed")
    if (System.getenv("CHECK_RESULTS") == "1") checkResults()
}

private fun checkResults() {
    for (mean in listOf(70,55)) {
        val raw = Json.parseToJsonElement(File(".hvigor/run-$mean.json").readText()).jsonObject
        val table = checkNotNull(parseRunTable(raw.getValue("log").jsonPrimitive.content.substringAfter("PT1 ").trim()))
        val expected = if (mean==70) listOf(1,1,2) else listOf(2,2,0)
        val view = JPanel()
        view.setSize(245,130)
        var selected = ""
        view.addMouseListener(object: MouseAdapter() {
            override fun mouseClicked(e: MouseEvent) {
                selected = table.selection(table.hit(e.x.toFloat(),view.width.toFloat()))
            }
        })
        for(i in expected.indices) {
            view.dispatchEvent(MouseEvent(view,MouseEvent.MOUSE_CLICKED,0,0,29+i*100,88,1,false))
            check(selected == table.rows[i][0]+"  ·  人数 "+expected[i])
            println("Desktop dispatch: $selected")
        }
        check(table.sorted(1,false).map { it[1].toInt() } == expected.sorted())
        check(table.sorted(1,true).map { it[1].toInt() } == expected.sortedDescending())
    }
    listOf("{","""{"columns":["foo","n"],"rows":[["<script>",3]]}""",
      """{"columns":["a","n"],"rows":[["x",1]],"html":"x"}""",
      """{"columns":["a","n"],"rows":[["x","NaN"]],"bar":true}""").forEach { check(parseRunTable(it)==null) }
    println("Sort, bad payload fallback and text-only cells passed")
}
