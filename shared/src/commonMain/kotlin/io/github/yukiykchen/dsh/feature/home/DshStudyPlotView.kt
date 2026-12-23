package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.Size
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.views.Canvas
import com.tencent.kuikly.core.views.CanvasContext
import com.tencent.kuikly.core.views.Slider
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.model.StudyPlot
import io.github.yukiykchen.dsh.model.StudyPoint
import io.github.yukiykchen.dsh.model.peakIndices
import io.github.yukiykchen.dsh.ui.DshTheme
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.round
import kotlin.math.roundToInt

internal fun Double.studyNumber(): String {
    val rounded = round(this * 100) / 100
    return if (rounded == rounded.toInt().toDouble()) rounded.toInt().toString() else rounded.toString()
}

internal fun ViewContainer<*, *>.DshStudyPlot(
    plot: StudyPlot,
    key: String,
    selections: DshInlineChoiceSelections,
    width: Float,
    entrance: (() -> Boolean)? = null,
) {
    val twin = plot.function?.key == "double-peak" && plot.function.from <= -2 && plot.function.to >= 2
    val initial = if (twin) 15 else 10
    val parameter = { selections.selected("$key:parameter").toIntOrNull()?.coerceIn(2, 20) ?: initial }
    val zoom = { twin && parameter() != 10 && selections.selected("$key:near") == "1" }
    val side = { selections.selected("$key:peak").toIntOrNull() ?: -1 }
    val grid = { selections.selected("$key:grid") != "off" }
    val selected = { selections.selected("$key:point").toIntOrNull() ?: 0 }
    val count = if (twin) 161 else if (plot.function != null) 81 else plot.points.size
    val points = {
        val function = plot.function
        if (function == null) plot.points else (0 until count).map { index ->
            val x = function.from + (function.to - function.from) * index / (count - 1)
            StudyPoint("x = ${x.studyNumber()}", x, function.value(x, parameter() / 10.0)?.takeIf { abs(it) <= 600.0 })
        }
    }
    val move = { amount: Int ->
        selections.select("$key:point", (selected() + amount).coerceIn(0, count - 1).toString())
    }
    DshInlineSurface("互动图表", { if (twin) "点两座峰比较，拖动滑块调参" else if (plot.function != null) "拖动滑块调参，点图读数" else "点图查看数值" }, entrance) {
        DshInlineLabel { plot.title }
        DshStudyNote({ plot.description })
        val available = (width - 24f).coerceAtLeast(160f)
        vbind({ listOf(parameter(), selected(), side(), if (zoom()) 1 else 0, if (grid()) 1 else 0, if (DshTheme.dark) 1 else 0) }) {
            val all = points()
            val peaks = if (twin) all.peakIndices() else emptyList()
            val near = zoom() && peaks.size == 2
            val low = if (parameter() > 10) 0 else 1
            val active = if (near) low else side()
            val snapshot = if (near) all.filter { abs(it.x - all[peaks[low]].x) <= 1.15 } else all
            val markers = if (near) listOf(snapshot.indexOf(all[peaks[low]])) else peaks
            val chosen = if (twin) markers.getOrNull(if (near) 0 else active) ?: -1 else selected().coerceIn(0, snapshot.lastIndex)
            val gridVisible = grid()
            Canvas(init = {
                attr { width(available); height(168f); marginTop(10f) }
                event {
                    click { position ->
                        val chartWidth = (available - 45f).coerceAtLeast(1f)
                        val fraction = ((position.x - 29f) / chartWidth).coerceIn(0f, 1f)
                        val minX = snapshot.minOf { it.x }
                        val maxX = snapshot.maxOf { it.x }
                        val desired = minX + (maxX - minX) * fraction
                        if (twin) {
                            // Use the full vertical band around each summit as the hit target.
                            val hit = peaks.indices.minByOrNull { abs(all[peaks[it]].x - desired) }
                            if (hit != null) selections.select("$key:peak", hit.toString())
                        } else {
                            val nearest = snapshot.indices.minByOrNull { abs(snapshot[it].x - desired) } ?: 0
                            selections.select("$key:point", nearest.toString())
                        }
                    }
                }
            }) { context, chartWidth, height ->
                context.studyGraph(snapshot, plot.kind, chosen, gridVisible, chartWidth, height, markers)
            }
            Text {
                attr {
                    val point = snapshot.getOrNull(chosen)
                    val name = if (active == 0) "左峰" else "右峰"
                    text(when {
                        !twin && point != null -> "${point.label}  ·  ${point.y?.studyNumber()?.let { "$it${plot.unit}" } ?: "未知"}"
                        parameter() == 10 -> "两峰等高，都是局部极大值，也都达到全区间最大值。"
                        point == null -> "点图中的圆点，比较峰顶与附近、全区间的高度。"
                        active == low -> "$name · 矮峰高于附近各点，是局部极大值，但不是全区间最大值。"
                        else -> "$name · 高峰比另一座峰更高，达到这张图的全区间最大值。"
                    })
                    if (twin) { minHeight(58f); lineHeight(19f); lines(Int.MAX_VALUE) }
                    fontSize(13f); color(if (twin) DshTheme.strongAccent else DshTheme.primary); marginTop(4f)
                }
            }
        }
        View {
            attr { flexDirectionRow(); flexWrapWrap() }
            if (twin) {
                View {
                    attr { marginRight(6f) }
                    DshInlineButton({ if (zoom()) "看全图" else if (parameter() == 10) "恢复峰高差" else "看矮峰附近" }, { false }) {
                        if (parameter() == 10) {
                            selections.select("$key:near", "")
                            selections.select("$key:parameter", initial.toString())
                        } else {
                            selections.select("$key:peak", if (parameter() > 10) "0" else "1")
                            selections.toggle("$key:near")
                        }
                    }
                }
            } else {
                DshStudyButton("上一点") { move(if (count > 24) -5 else -1) }
                DshStudyButton("下一点") { move(if (count > 24) 5 else 1) }
            }
            DshInlineButton({ if (grid()) "隐藏网格" else "显示网格" }, { false }) {
                selections.select("$key:grid", if (grid()) "off" else "on")
            }
        }
        if (plot.function != null) {
            Text { attr { text("参数 a = ${(parameter() / 10.0).studyNumber()}"); fontSize(13f)
                color(DshTheme.secondary); marginTop(8f) } }
            Slider {
                attr {
                    width(available)
                    height(38f)
                    currentProgress((parameter() - 2) / 18f)
                    trackThickness(4f)
                    progressColor(DshTheme.strongAccent)
                    trackColor(DshTheme.divider)
                    thumbColor(DshTheme.primary)
                    thumbSize(Size(16f, 16f))
                }
                event {
                    progressDidChanged { selections.select("$key:parameter", (2 + it * 18).roundToInt().coerceIn(2, 20).toString()) }
                }
            }
            View {
                attr { flexDirectionRow() }
                DshStudyButton("−0.1") { selections.select("$key:parameter", (parameter() - 1).coerceAtLeast(2).toString()) }
                DshStudyButton("+0.1") { selections.select("$key:parameter", (parameter() + 1).coerceAtMost(20).toString()) }
                DshStudyButton("重置") {
                    if (twin) { selections.select("$key:near", ""); selections.select("$key:peak", "") }
                    selections.select("$key:parameter", initial.toString())
                }
            }
        }
    }
}

internal fun CanvasContext.studyGraph(
    points: List<StudyPoint>, kind: String, selected: Int, grid: Boolean, width: Float, height: Float,
    markers: List<Int>,
) {
    if (width <= 45f || height <= 30f) return
    val left = 29f
    val right = width - 16f
    val top = if (markers.isEmpty()) 10f else 19f
    val bottom = height - 22f
    val minX = points.minOf { it.x }
    val spanX = (points.maxOf { it.x } - minX).takeIf { it > 0 } ?: 1.0
    val values = points.mapNotNull { it.y }
    val minY = minOf(0.0, values.minOrNull() ?: 0.0)
    val spanY = (maxOf(0.0, values.maxOrNull() ?: 0.0) - minY).takeIf { it > 0 } ?: 1.0
    fun x(point: StudyPoint) = if (points.size == 1) (left + right) / 2 else left + ((point.x - minX) / spanX * (right - left)).toFloat()
    fun y(value: Double) = bottom - ((value - minY) / spanY * (bottom - top)).toFloat()
    if (grid) {
        strokeStyle(DshTheme.divider)
        fillStyle(DshTheme.secondary)
        font(9f, "sans-serif")
        for (line in 0..4) {
            val value = minY + spanY * line / 4
            beginPath(); moveTo(left, y(value)); lineTo(right, y(value)); stroke()
            fillText(value.studyNumber().take(6), 0f, y(value) + 3)
        }
    }
    strokeStyle(DshTheme.secondary)
    lineWidth(1f)
    beginPath(); moveTo(left, top); lineTo(left, bottom); lineTo(right, bottom); stroke()
    strokeStyle(DshTheme.strongAccent)
    fillStyle(DshTheme.strongAccent)
    lineWidth(2f)
    if (kind == "line" || kind == "function") {
        beginPath()
        var connected = false
        for (point in points) {
            val value = point.y
            if (value == null) { connected = false; continue }
            if (connected) lineTo(x(point), y(value)) else moveTo(x(point), y(value))
            connected = true
        }
        stroke()
    }
    points.forEachIndexed { index, point ->
        val value = point.y ?: return@forEachIndexed
        if (kind == "bar") {
            fillStyle(if (index == selected) DshTheme.strongAccent else DshTheme.secondary)
            val half = ((right - left) / (points.size + 1) / 3).coerceIn(3f, 16f)
            beginPath(); moveTo(x(point) - half, y(0.0)); lineTo(x(point) - half, y(value))
            lineTo(x(point) + half, y(value)); lineTo(x(point) + half, y(0.0)); closePath(); fill()
        }
        if (index in markers) {
            val active = index == selected
            fillStyle(if (active) DshTheme.strongAccent else DshTheme.surface)
            strokeStyle(DshTheme.strongAccent); lineWidth(2f)
            beginPath(); arc(x(point), y(value), if (active) 10f else 7f, 0f, (2 * PI).toFloat(), false); fill(); stroke()
            fillStyle(if (active) DshTheme.surface else DshTheme.strongAccent)
            beginPath(); arc(x(point), y(value), 3f, 0f, (2 * PI).toFloat(), false); fill()
        } else if (kind == "scatter" || index == selected) {
            fillStyle(if (index == selected) DshTheme.primary else DshTheme.strongAccent)
            beginPath(); arc(x(point), y(value), if (index == selected) 5f else 3.5f, 0f, (2 * PI).toFloat(), false); fill()
            fillStyle(DshTheme.strongAccent)
        }
    }
    fillStyle(DshTheme.secondary)
    font(10f, "sans-serif")
    fillText(if (kind == "function") minX.studyNumber() else points.first().label.take(9), left, height - 6)
    fillText(if (kind == "function") (minX + spanX).studyNumber() else points.last().label.take(9),
        (right - 35).coerceAtLeast(left), height - 6)
}

internal fun ViewContainer<*, *>.DshStudyButton(label: String, onClick: () -> Unit) {
    View {
        attr { marginRight(6f) }
        DshInlineButton({ label }, { false }, onClick)
    }
}

internal fun ViewContainer<*, *>.DshStudyNote(text: () -> String) {
    Text {
        attr {
            text(text()); lines(Int.MAX_VALUE); fontSize(13f); lineHeight(19f)
            marginTop(5f); color(DshTheme.secondary)
        }
    }
}
