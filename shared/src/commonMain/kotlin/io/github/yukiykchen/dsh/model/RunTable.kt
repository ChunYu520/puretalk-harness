package io.github.yukiykchen.dsh.model

import kotlinx.serialization.json.*
import kotlin.math.abs

internal fun compactRunLog(log: String, success: Boolean): String {
    if (!success) return log.trim().lines().takeLast(3).joinToString("\n").takeLast(240)
    val lines = log.lineSequence().filter { it.isNotBlank() && !it.startsWith("输入 · ") }.toList()
    // Keep the first statistics visible even when print() ends with file receipts.
    val metrics = lines.filter { it.contains("平均") || it.contains("及格率") ||
        it.contains("mean", true) || it.contains("pass rate", true) }
    if (metrics.isEmpty()) return lines.takeLast(4).joinToString("\n").takeLast(240)
    return (metrics + lines).distinct().take(4).joinToString("\n").take(240)
}

// Data only. No markup, commands, binding expressions or callbacks in the result protocol.
internal data class RunTable(val columns: List<String>, val rows: List<List<String>>, val bars: List<StudyPoint>) {
    fun sorted(column: Int, descending: Boolean): List<List<String>> {
        if (column !in columns.indices) return rows
        val numeric = rows.all { it[column].toDoubleOrNull()?.isFinite() == true }
        val result = if (numeric) rows.sortedBy { it[column].toDouble() } else rows.sortedBy { it[column] }
        return if (descending) result.reversed() else result
    }

    fun hit(x: Float, width: Float): Int {
        val fraction = ((x - 29f) / (width - 45f).coerceAtLeast(1f)).coerceIn(0f,1f)
        return bars.indices.minByOrNull { abs(it - fraction * (bars.size - 1)) } ?: 0
    }
    fun selection(index: Int): String = bars[index].let { "${it.label}  ·  ${columns[1]} ${rows[index][1]}" }
}

internal fun parseRunTable(text: String): RunTable? {
    if (text.length !in 1..4096 || text.count { it == '[' || it == '{' } > 20) return null
    return runCatching {
        fun cell(item: JsonElement): String {
            val scalar = item.jsonPrimitive
            require(scalar.isString || scalar.doubleOrNull?.isFinite() == true)
            val s = scalar.content
            require(s.isNotBlank() && s.length <= 40 && s.none { it < ' ' || it == '<' || it == '>' || it == '`' })
            return s
        }
        val obj = Json.parseToJsonElement(text).jsonObject
        require(obj.keys.all { it in setOf("columns","rows","bar") })
        val columns = obj.getValue("columns").jsonArray.map(::cell)
        require(columns.size in 2..4 && columns.distinct().size == columns.size)
        val rows = obj.getValue("rows").jsonArray.map { it.jsonArray.map(::cell) }
        require(rows.size in 1..12 && rows.all { it.size == columns.size })
        val bar = obj["bar"]?.let { require(!it.jsonPrimitive.isString); it.jsonPrimitive.boolean } ?: false
        val points = if (!bar) emptyList() else rows.mapIndexed { i, row ->
            val y = row[1].toDouble()
            require(y.isFinite() && abs(y) <= 1000000000)
            StudyPoint(row[0],i.toDouble(),y)
        }
        RunTable(columns,rows,points)
    }.getOrNull()
}
