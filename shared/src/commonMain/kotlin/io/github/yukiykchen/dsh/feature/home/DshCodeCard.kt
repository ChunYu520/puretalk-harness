package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.PagerScope
import com.tencent.kuikly.core.base.Animation
import com.tencent.kuikly.core.base.Translate
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.views.Canvas
import io.github.yukiykchen.dsh.model.parseRunTable
import io.github.yukiykchen.dsh.model.compactRunLog
import com.tencent.kuikly.core.nvi.serialization.json.JSONObject
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.framework.setTimeout
import io.github.yukiykchen.dsh.model.DshInlinePart
import io.github.yukiykchen.dsh.ui.DshTheme

internal class LocalCodeAction(val available: () -> Boolean, val send: (JSONObject, (JSONObject) -> Unit) -> Unit) {
    // Lazy rows can be removed while a picker, editor or execution is still active.
    val pending = mutableMapOf<Triple<String, String, String>, CodeState>()
    private var sequence = 0L
    fun ticket() = (++sequence).toString()
    fun receive(output: JSONObject) {
        val ticket = output.optString("ticket")
        pending.values.firstOrNull { it.running && it.ticket == ticket }?.log = output.optString("log")
    }
}

internal class CodeFold(scope: PagerScope) : PagerScope by scope {
    var mounted by observable(false)
    var shown by observable(false)
    private var generation = 0
    fun set(open: Boolean) {
        val current = ++generation
        if (open) {
            mounted = true
            // Let the lazy row commit its initial transparent frame before the transition.
            setTimeout(56) { if (current == generation) shown = true }
        } else {
            shown = false
            setTimeout(180) { if (current == generation) mounted = false }
        }
    }
}

private fun ViewContainer<*, *>.FoldBody(fold: CodeFold, body: ViewContainer<*, *>.() -> Unit) {
    vif({ fold.mounted }) {
        View {
            attr {
                val visible = fold.shown
                flexDirectionColumn()
                opacity(if (visible) 1f else 0f)
                transform(Translate(0f, offsetY = if (visible) 0f else -12f))
                animation(Animation.easeInOut(if (visible) 0.28f else 0.16f), visible)
                touchEnable(visible)
                padding(10f,10f,10f,10f); marginTop(6f)
                backgroundColor(DshTheme.surface); borderRadius(10f)
            }
            body()
        }
    }
}

internal class CodeState(scope: PagerScope, val card: DshInlinePart.LocalCode,
    val session: String, val id: String, val bridge: LocalCodeAction) : PagerScope by scope {
    var source by observable(card.source)
    var status by observable("读取中")
    var input by observable("")
    var log by observable("")
    var files by observable("")
    var preview by observable("")
    var visual by observable("")
    var history by observable("")
    var version by observable("1")
    var column by observable(-1)
    var descending by observable(false)
    var chosen by observable(0)
    private var run = ""
    val codeFold = CodeFold(scope)
    val logFold = CodeFold(scope)
    val fileFold = CodeFold(scope)
    var ticket = ""
    var busy by observable(false)
    var running by observable(false)
    private var inputId = ""
    private val key = Triple(session, id, card.source)

    fun act(action: String, name: String = "") {
        if (busy && action != "stop") return
        if (action != "stop") {
            busy = true
            bridge.pending[key] = this
        }
        if (action == "run") {
            ticket = bridge.ticket()
            running = true
            status = "运行中"
            log = ""
            preview = ""; files = ""; visual = ""; column = -1; chosen = 0
        }
        bridge.send(JSONObject().put("action", action).put("session", session).put("inputId", inputId)
            .put("run", run).put("name", name).put("ticket", ticket)
            .put("id", id).put("language", card.language).put("original", card.source).put("source", source)) { r ->
            if (action != "stop") {
                bridge.pending.remove(key)
                busy = false
                running = false
                status = r.optString("status").ifBlank { "暂不可用" }
                log = r.optString("log")
                input = r.optString("input")
                inputId = r.optString("inputId")
                source = r.optString("source").ifBlank { source }
                files = r.optString("files")
                history = r.optString("history")
                version = r.optString("revision").ifBlank { "1" }
                visual = r.optString("visual")
                run = r.optString("run")
                if (action == "view" && r.optString("preview").isNotBlank()) {
                    preview = name + "\n" + r.optString("preview")
                    fileFold.set(true)
                } else if (action != "export") fileFold.set(false)
            }
        }
    }
}

internal fun ViewContainer<*, *>.DshCodeCard(card: DshInlinePart.LocalCode, session: String, id: String,
    store: DshInlineChoiceSelections, copy: (String) -> Unit, width: Float) {
    val bridge = store.codeAction ?: return
    val pending = bridge.pending[Triple(session, id, card.source)]
    val state = pending ?: CodeState(store, card, session, id, bridge)
    val python = card.language == "python"
    if (pending == null) store.setTimeout(0) { state.act("inspect") }
    DshInlineSurface(badge = if (python) "Python" else "HTML", hint = { state.status + " · v" + state.version }) {
        vif({ python && !state.logFold.mounted && (state.log.isNotBlank() || state.running) }) {
            Text { attr {
                text(if (state.running && state.log.isBlank()) "等待脚本输出…" else
                    compactRunLog(state.log, state.status == "成功" || state.files.isNotEmpty()))
                lines(5)
                fontSize(14f); color(DshTheme.primary); marginBottom(6f)
            } }
        }
        if (python) RunOutput(state, width)
        View {
            attr { flexDirectionRow() }
            View { attr { flex(1f); marginRight(6f) }
                DshInlineButton({ if (state.codeFold.shown) "收起代码" else "代码" }, { state.codeFold.shown }) {
                    state.codeFold.set(!state.codeFold.shown)
                }
            }
            if (python) View {
                attr { flex(1f); marginRight(6f) }
                DshInlineButton({ if (state.logFold.shown) "收起日志" else if (state.running) "实时日志" else "日志" },
                    { state.logFold.shown }) { state.logFold.set(!state.logFold.shown) }
            }
            DshInlineButton({ "复制" }, { false }) { copy(state.source) }
        }
        FoldBody(state.logFold) {
            DshStudyNote { if (state.running) "实时输出 · v" + state.version else state.history.ifBlank { state.status } }
            Text { attr {
                text(state.log.ifBlank { if (state.running) "等待脚本输出…" else "运行后在这里查看输出和错误。" })
                lines(Int.MAX_VALUE); fontSize(13f); lineHeight(19f); color(DshTheme.primary); marginTop(6f)
            } }
            vif({ state.log.isNotEmpty() }) {
                DshInlineButton({ "复制日志" }, { false }) { copy(state.log) }
            }
        }
        FoldBody(state.codeFold) {
            Text { attr { text(state.source); lines(Int.MAX_VALUE); fontSize(13f); lineHeight(19f); color(DshTheme.primary) } }
        }
        if (python) {
            Text { attr {
                text("本机标准库 · 8 秒 · 最多 4 个 CSV / TXT / JSON")
                fontSize(12f); color(DshTheme.secondary); lines(Int.MAX_VALUE); marginTop(8f)
            } }
            DshInlineButton({ state.input.ifBlank { "选择本地 CSV（可选）" } }, { false }) { state.act("pick") }
            vif({ state.input.isNotBlank() && !state.running }) {
                DshInlineButton({ "移除输入" }, { false }) { state.act("clear") }
            }
        }
        View {
            attr { flexDirectionRow() }
            View { attr { flex(1f); marginRight(6f) }
                DshInlineButton({ if (!python) "静态预览" else if (state.running) "停止"
                    else if (state.log.isNotBlank() || state.source != card.source) "重新运行" else "运行" },
                    { state.running }) {
                    state.act(if (!python) "preview" else if (state.running) "stop" else "run")
                }
            }
            DshInlineButton({ "编辑" }, { false }) { state.act("edit") }
        }
        DshInlineButton({ if (python) "保存代码" else "保存 HTML" }, { false }) { state.act("save") }
        if (python) vif({ state.status in listOf("语法错误", "失败", "资源超限", "已超时") }) {
            DshInlineButton({ "让 AI 修正 · 先预览" }, { false }) { state.act("fix") }
        }
    }
}

private fun ViewContainer<*, *>.RunOutput(state: CodeState, width: Float) {
    vbind({ state.visual }) {
        val data = parseRunTable(state.visual)
        if (data == null && state.visual.isNotEmpty()) DshStudyNote { "图表格式无效，仍可查看日志和文件" }
        if (data != null) {
            if (data.bars.isNotEmpty()) {
                val w = (width - 24f).coerceAtLeast(120f)
                vbind({ state.chosen }) {
                    val current = state.chosen.coerceIn(data.bars.indices)
                    Canvas(init = {
                        attr { width(w); height(130f); marginTop(6f) }
                        event { click { state.chosen = data.hit(it.x, w) } }
                    }) { ctx, cw, ch -> ctx.studyGraph(data.bars, "bar", current, true, cw, ch, emptyList()) }
                    DshInlineLabel { data.selection(current) }
                }
            }
            View {
                attr { flexDirectionRow() }
                data.columns.forEachIndexed { i, title ->
                    View {
                        attr { flex(1f); minHeight(44f); justifyContentCenter() }
                        Text { attr {
                            text(title + if (state.column != i) " ↕" else if (state.descending) " ↓" else " ↑")
                            color(DshTheme.strongAccent); fontSize(13f); lines(2)
                        } }
                        event { click {
                            state.descending = state.column == i && !state.descending
                            state.column = i
                        } }
                    }
                }
            }
            vbind({ state.column to state.descending }) {
                data.sorted(state.column, state.descending).forEachIndexed { i, row ->
                    View {
                        attr { flexDirectionRow(); padding(6f,4f,6f,4f)
                            if (i % 2 == 0) backgroundColor(DshTheme.surface) }
                        row.forEach { cell -> Text { attr {
                            flex(1f); text(cell); fontSize(13f); color(DshTheme.primary); lines(3)
                        } } }
                    }
                }
            }
        }
    }
    vbind({ state.files }) {
        for (item in state.files.split('|').filter { ':' in it }) {
            val name = item.substringBefore(':')
            View {
                attr { flexDirectionRow(); alignItemsCenter(); marginTop(6f) }
                View {
                    attr { flex(1f); minHeight(44f); justifyContentCenter() }
                    Text { attr { text(name); color(DshTheme.strongAccent); fontSize(14f); lines(2) } }
                    DshStudyNote { item.substringAfter(':') + " B · 点按预览" }
                    event { click { state.act("view",name) } }
                }
                DshInlineButton({ "保存" }, { false }) { state.act("export",name) }
            }
        }
    }
    FoldBody(state.fileFold) {
        Text { attr { text(state.preview); lines(Int.MAX_VALUE); fontSize(13f); color(DshTheme.primary) } }
        DshInlineButton({ "收起预览" }, { false }) { state.fileFold.set(false) }
    }
}
