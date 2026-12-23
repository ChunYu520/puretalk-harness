package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.PagerScope
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.nvi.serialization.json.JSONObject
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import com.tencent.kuikly.core.views.Input
import io.github.yukiykchen.dsh.data.DshHostClient
import io.github.yukiykchen.dsh.model.DshModelOption
import io.github.yukiykchen.dsh.ui.DshTheme

internal data class DshEngineSetting(
    val namespace: String,
    val key: String,
    val label: String,
    val range: IntRange = 1..Int.MAX_VALUE,
    val options: Map<String, String> = emptyMap(),
    val toggle: Boolean = false,
)

internal data class DshEnginePlugin(val name: String, val module: String, val status: String)

private val billingModes = mapOf("auto" to "自动", "account" to "账号", "api-key" to "API Key")

private val engineGroups = mapOf(
    DshSettingsSection.PROVIDERS to mapOf("官方服务模型参数" to listOf(
        DshEngineSetting("llm-deepseek", "maxTokens", "最大输出 Token"),
        DshEngineSetting("llm-deepseek", "defaultContextWindow", "默认上下文窗口"),
        DshEngineSetting("llm-deepseek", "streamIdleTimeoutMs", "流式响应空闲超时（毫秒）"),
        DshEngineSetting("llm-deepseek", "maxRequestFilesBytes", "每次请求文件大小上限（字节）"),
        DshEngineSetting("llm-deepseek", "maxInlineRequestImageBytes", "内联图片大小上限（字节）"),
        DshEngineSetting("llm-deepseek", "maxImagesPerRequest", "每次请求图片数上限"),
        DshEngineSetting("llm-deepseek", "modelsTimeoutMs", "读取模型列表超时（毫秒）"),
    )),
    DshSettingsSection.AGENTS to mapOf("运行限制" to listOf(
        DshEngineSetting("agent-loop", "maxParallelToolCalls", "并行工具调用上限"),
        DshEngineSetting("subagent", "maxActiveSubagents", "同时运行的子智能体上限"),
        DshEngineSetting("subagent", "maxDepth", "子智能体嵌套深度", range = 0..Int.MAX_VALUE),
    )),
    DshSettingsSection.WEB to mapOf(
        "搜索参数" to listOf(
            DshEngineSetting("web-deepseek-api", "count", "每次搜索结果数", range = 1..50),
            DshEngineSetting("web-deepseek-api", "searchRequestsPerSecond", "每秒搜索请求上限"),
            DshEngineSetting("web-deepseek-api", "sendOriginalQuestion", "搜索时附带原始问题", toggle = true),
            DshEngineSetting("web-search-deepseek", "maxTokens", "搜索模型最大输出 Token"),
            DshEngineSetting("web-search-deepseek", "maxUses", "每次调用可搜索次数"),
        ),
        "官方服务计费" to listOf(
            DshEngineSetting("web-deepseek-api", "searchBilling", "搜索计费", options = billingModes),
            DshEngineSetting("web-deepseek-api", "fetchBilling", "网页读取计费", options = billingModes),
        ),
    ),
    DshSettingsSection.APPEARANCE to mapOf("对话字号" to listOf(
        DshEngineSetting("ui-theme", "fontSize", "正文字号", range = 10..22),
        DshEngineSetting("ui-theme", "codeFontSize", "代码字号", range = 10..16),
    )),
)

internal class DshEngineSettings(
    scope: PagerScope,
    private val client: () -> DshHostClient?,
) : PagerScope by scope {
    private var namespaces by observable<Map<String, JSONObject>>(emptyMap())
    var section by observable<DshSettingsSection?>(null)
        private set
    var choosingModel by observable(false)
        private set
    var modelChoices by observable<List<DshModelOption>>(emptyList())
        private set
    private var presets by observable<Map<String, String>>(emptyMap())
    private var selectedPresetLabel by observable("")
    private var webSearchProviders by observable<Map<String, String>>(emptyMap())
    private var webFetchProviders by observable<Map<String, String>>(emptyMap())
    var plugins by observable<List<DshEnginePlugin>>(emptyList())
        private set
    var pluginQuery by observable("")
    var pluginMessage by observable("")
        private set
    var editing by observable<DshEngineSetting?>(null)
        private set
    var draft by observable("")
    var busy by observable(false)
        private set
    var status by observable("")
        private set
    var loadFailed by observable(false)
        private set
    private var writable by observable(false)

    fun values(): Map<String, JSONObject> = namespaces

    fun bodyFontSize(): Float = settingValue("ui-theme")?.optInt("fontSize", 15)?.toFloat() ?: 15f

    fun codeFontSize(): Float = settingValue("ui-theme")?.optInt("codeFontSize", 13)?.toFloat() ?: 13f

    private fun settingValue(namespace: String) = namespaces[namespace]?.optJSONObject("value")

    fun open(destination: DshSettingsSection) {
        section = destination
        cancel()
        val host = client() ?: return
        if (destination == DshSettingsSection.PLUGINS) loadPlugins()
        if (destination == DshSettingsSection.AGENTS) {
            host.listEnginePresets { result, _ ->
                if (client() !== host) return@listEnginePresets
                val list = result?.optJSONArray("presets") ?: return@listEnginePresets
                presets = buildMap {
                    for (index in 0 until list.length()) {
                        val row = list.optJSONObject(index) ?: continue
                        val id = row.optString("id")
                        if (id.isEmpty() || row.optString("broken").isNotEmpty()) continue
                        val label = row.optString("name").ifEmpty { id }
                        if (row.optBoolean("isDefault")) selectedPresetLabel = label
                        put(id, label)
                    }
                }
            }
        }
        if (destination == DshSettingsSection.WEB) {
            host.listWebProviders { result, _ ->
                if (client() !== host || result == null) return@listWebProviders
                fun choices(key: String): Map<String, String> = buildMap {
                    val entries = result.optJSONArray(key) ?: return@buildMap
                    for (index in 0 until entries.length()) {
                        val row = entries.optJSONObject(index) ?: continue
                        val id = row.optString("id")
                        if (id.isNotEmpty()) put(id, row.optString("title").ifEmpty { id })
                    }
                }
                webSearchProviders = choices("search")
                webFetchProviders = choices("fetch")
            }
        }
    }

    fun loadPlugins() {
        val host = client() ?: run {
            pluginMessage = "本机内核尚未连接。"
            return
        }
        pluginMessage = "正在读取插件"
        host.listEnginePlugins { response, error ->
            if (client() !== host) return@listEnginePlugins
            val entries = response?.optJSONArray("entries")
            if (error != null || entries == null) {
                pluginMessage = "无法读取插件列表。"
                return@listEnginePlugins
            }
            plugins = buildList {
                for (index in 0 until entries.length()) {
                    val row = entries.optJSONObject(index) ?: continue
                    val module = row.optString("moduleName")
                    val title = row.optString("entryId").ifEmpty { module }
                    if (title.isEmpty()) continue
                    val phase = if (!row.optBoolean("enabled")) "未启用" else when (row.optString("fiberPhase")) {
                        "active" -> "运行中"
                        "pending" -> "等待依赖"
                        "failed" -> "加载失败"
                        "loading" -> "正在加载"
                        else -> "已启用"
                    }
                    add(DshEnginePlugin(title, module, phase))
                }
            }
            pluginMessage = if (plugins.isEmpty()) "暂无内核插件。" else ""
        }
    }

    fun goBack(): Boolean {
        if (section == null) return false
        resetNavigation()
        return true
    }

    fun resetNavigation() {
        section = null
        choosingModel = false
        cancel()
    }

    fun groups(section: DshSettingsSection): Map<String, List<DshEngineSetting>> {
        val groups = engineGroups[section].orEmpty()
        if (section == DshSettingsSection.AGENTS && presets.isNotEmpty()) {
            return mapOf("新会话" to listOf(
                DshEngineSetting("agent-preset-registry", "selectedDefault", "默认智能体预设", options = presets),
            )) + groups
        }
        if (section == DshSettingsSection.WEB) {
            val choices = listOf(
                DshEngineSetting("web", "searchProvider", "搜索服务商", options = webSearchProviders),
                DshEngineSetting("web", "fetchProvider", "网页读取服务商", options = webFetchProviders),
            ).filter { it.options.isNotEmpty() }
            if (choices.isNotEmpty()) return mapOf("服务商" to choices) + groups
        }
        return groups
    }

    fun display(setting: DshEngineSetting): String {
        val value = settingValue(setting.namespace) ?: return ""
        if (setting.options.isNotEmpty()) {
            val stored = value.optString(setting.key)
            if (stored.isNotEmpty()) return setting.options[stored] ?: stored
            return if (setting.key == "selectedDefault") selectedPresetLabel else "自动"
        }
        return if (setting.toggle) {
            if (value.optBoolean(setting.key)) "开启" else "关闭"
        } else value.optInt(setting.key).toString()
    }

    fun load() {
        if (busy) return
        val host = client() ?: run {
            loadFailed = true
            status = "本机内核尚未连接。"
            return
        }
        busy = true
        loadFailed = false
        status = "正在读取内核设置"
        host.describeEngineSettings { data, error ->
            busy = false
            if (client() !== host || data == null || error != null) {
                loadFailed = true
                status = error?.message ?: "无法读取内核设置。"
                return@describeEngineSettings
            }
            writable = data.optBoolean("writable")
            val rows = data.optJSONArray("namespaces")
            namespaces = buildMap {
                if (rows != null) for (index in 0 until rows.length()) {
                    val row = rows.optJSONObject(index) ?: continue
                    put(row.optString("ns"), row)
                }
            }
            status = if (writable) "" else "本机内核设置当前为只读。"
        }
    }

    fun edit(setting: DshEngineSetting) {
        if (busy || !writable) return
        choosingModel = false
        draft = if (setting.options.isEmpty()) display(setting) else settingValue(setting.namespace)?.optString(setting.key).orEmpty()
        editing = setting
        status = ""
    }

    fun cancel() {
        editing = null
    }

    fun save() {
        val setting = editing ?: return
        if (busy || !writable) return
        val patch = JSONObject()
        if (setting.options.isNotEmpty()) {
            if (draft !in setting.options) return
            patch.put(setting.key, draft)
        } else if (setting.toggle) {
            if (draft !in listOf("开启", "关闭")) return
            patch.put(setting.key, draft == "开启")
        } else {
            val number = draft.trim().toIntOrNull()
            if (number == null || number !in setting.range) {
                status = if (setting.range.last == Int.MAX_VALUE) "请输入不小于 ${setting.range.first} 的整数。"
                    else "请输入 ${setting.range.first} 到 ${setting.range.last} 之间的整数。"
                return
            }
            patch.put(setting.key, number)
        }
        savePatch(setting.namespace, patch)
    }

    fun defaultModel(): String = settingValue("agent-default-model")?.optString("model").orEmpty()

    fun chooseDefaultModel() {
        val host = client() ?: return
        if (busy || !writable) return
        if (choosingModel) {
            choosingModel = false
            return
        }
        cancel()
        status = ""
        busy = true
        host.loadModels("", { catalog ->
            busy = false
            if (client() !== host || section != DshSettingsSection.PROVIDERS) return@loadModels
            modelChoices = catalog.options.distinctBy { it.provider to it.model }
            choosingModel = modelChoices.isNotEmpty()
            if (modelChoices.isEmpty()) status = "暂无可选模型。"
        }, {
            busy = false
            status = "无法读取模型列表。"
        })
    }

    fun saveDefaultModel(choice: DshModelOption) {
        if (busy || !writable || !choosingModel || choice !in modelChoices) return
        savePatch("agent-default-model", JSONObject().apply {
            put("provider", choice.provider)
            put("model", choice.model)
        })
    }

    private fun savePatch(namespace: String, patch: JSONObject) {
        val host = client() ?: return
        val revision = namespaces[namespace]?.optInt("revision", -1) ?: return
        if (revision < 0) return
        busy = true
        status = "正在保存"
        host.updateEngineSetting(namespace, revision, patch) { value, error ->
            busy = false
            if (client() !== host || value == null || error != null) {
                loadFailed = true
                status = error?.message ?: "保存失败。"
                return@updateEngineSetting
            }
            namespaces = namespaces + (namespace to value)
            editing = null
            choosingModel = false
            loadFailed = false
            status = "已保存"
        }
    }
}

internal fun ViewContainer<*, *>.DshEngineSettingsGroups(settings: DshEngineSettings, section: DshSettingsSection) {
    if (section == DshSettingsSection.PROVIDERS) {
        DshSettingsCardGroupTitle("新会话")
        DshSettingsCard {
            DshSettingsRow("", "默认模型", settings::defaultModel, settings::chooseDefaultModel, showDivider = false)
            vif({ settings.choosingModel }) {
                vbind({ settings.modelChoices }) {
                    for (choice in settings.modelChoices) {
                        DshSettingsRow("", choice.name, { "" }, { settings.saveDefaultModel(choice) },
                            subtitle = choice.providerName, showChevron = false)
                    }
                }
            }
        }
    }
    vbind({ settings.values() to settings.groups(section) }) {
        for ((title, fields) in settings.groups(section)) {
            val available = fields.filter { settings.values().containsKey(it.namespace) }
            if (available.isEmpty()) continue
            DshSettingsCardGroupTitle(title)
            DshSettingsCard {
                available.forEachIndexed { index, setting ->
                    DshSettingsRow("", setting.label, { settings.display(setting) }, { settings.edit(setting) },
                        showDivider = index != available.lastIndex)
                    vif({ settings.editing == setting }) {
                        View {
                            attr { padding(0f, 16f, 12f, 16f); flexDirectionColumn() }
                            if (setting.options.isNotEmpty()) {
                                for ((value, label) in setting.options) {
                                    DshInlineButton({ label }, { settings.draft == value }) { settings.draft = value }
                                }
                            } else if (setting.toggle) {
                                for (choice in listOf("开启", "关闭")) {
                                    DshInlineButton({ choice }, { settings.draft == choice }) { settings.draft = choice }
                                }
                            } else {
                                DshConnectionInput(setting.label, { settings.draft }, "", { settings.draft = it })
                            }
                            DshInlineButton({ "保存" }, { false }) { settings.save() }
                            DshInlineButton({ "取消" }, { false }) { settings.cancel() }
                            vif({ settings.status.isNotEmpty() }) {
                                Text { attr { text(settings.status); color(DshTheme.secondary); fontSize(13f); marginTop(8f) } }
                            }
                        }
                    }
                }
            }
        }
    }
    vif({ settings.editing == null && settings.status.isNotEmpty() }) {
        DshSettingsCard(topMargin = 16f) {
            Text {
                attr {
                    text(settings.status)
                    color(DshTheme.secondary)
                    fontSize(13f)
                    margin(12f, 16f, 12f, 16f)
                }
            }
        }
    }
    vif({ settings.loadFailed }) {
        DshSettingsCard(topMargin = 16f) {
            DshSettingsRow("", "重新读取内核设置", { "" }, settings::load, showDivider = false)
        }
    }
}

internal fun ViewContainer<*, *>.DshEnginePluginList(settings: DshEngineSettings) {
    DshSettingsCard {
        View {
            attr { height(44f); margin(8f, 12f, 8f, 12f); paddingLeft(10f); paddingRight(10f) }
            Input {
                attr {
                    flex(1f)
                    fontSize(14f)
                    color(DshTheme.primary)
                    placeholder("查找插件")
                    text(settings.pluginQuery)
                }
                event { textDidChange { settings.pluginQuery = it.text } }
            }
        }
    }
    vbind({ settings.plugins to settings.pluginQuery }) {
        val keyword = settings.pluginQuery.trim()
        val visible = settings.plugins.filter { it.name.contains(keyword, true) || it.module.contains(keyword, true) }
        if (visible.isNotEmpty()) {
            DshSettingsCard(topMargin = 12f) {
                visible.forEachIndexed { index, plugin ->
                    DshSettingsRow("", plugin.name, { plugin.status }, null,
                        subtitle = plugin.module, showChevron = false, showDivider = index < visible.lastIndex)
                }
            }
        } else if (keyword.isNotEmpty()) {
            DshSettingsCardGroupTitle("未找到匹配的插件")
        }
    }
    vif({ settings.pluginMessage.isNotEmpty() }) {
        Text {
            attr {
                text(settings.pluginMessage)
                fontSize(13f)
                color(DshTheme.secondary)
                margin(14f, 20f, 8f, 20f)
            }
        }
    }
}
