package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.PagerScope
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.nvi.serialization.json.JSONArray
import com.tencent.kuikly.core.nvi.serialization.json.JSONObject
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.data.DshHostClient
import io.github.yukiykchen.dsh.ui.DshTheme
import kotlin.random.Random

private const val PROVIDER_NAMESPACE = "llm-pi-ai"
private val httpsEndpoint = Regex("""https://[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:/[^\s?#]*)?""", RegexOption.IGNORE_CASE)

internal class DshProviderSettings(
    scope: PagerScope,
    private val client: () -> DshHostClient?,
    private val onSaved: () -> Unit,
) : PagerScope by scope {
    var expanded by observable(false)
        private set
    var name by observable("")
    var endpoint by observable("")
    var model by observable("")
    var key by observable("")
    var busy by observable(false)
        private set
    var message by observable("")
        private set

    fun open() {
        message = ""
        expanded = true
    }

    fun close() {
        expanded = false
        key = ""
        message = ""
    }

    fun save() {
        if (busy) return
        val label = name.trim()
        val baseUrl = endpoint.trim().trimEnd('/')
        val modelId = model.trim()
        val token = key.trim()
        if (label.isEmpty() || label.length > 80 || modelId.isEmpty() || modelId.length > 160 ||
            !httpsEndpoint.matches(baseUrl) || baseUrl.any { it == '\\' || it == '@' } ||
            token.isEmpty() || token.any { it.code !in 0x21..0x7E }
        ) {
            message = "请填写服务商名称、HTTPS API 地址、模型 ID 和 API Key。"
            return
        }
        val host = client() ?: run {
            message = "本机内核尚未连接。"
            return
        }
        val suffix = Random.nextLong().toULong().toString(16)
        val providerId = "puretalk-$suffix"
        val credentialRef = "PURETALK_PROVIDER_${suffix.uppercase()}"
        busy = true
        message = "正在保存服务商"
        host.describeEngineSettings { data, error ->
            val rows = data?.optJSONArray("namespaces")
            val namespace = (0 until (rows?.length() ?: 0)).asSequence()
                .mapNotNull { rows?.optJSONObject(it) }
                .firstOrNull { it.optString("ns") == PROVIDER_NAMESPACE }
            val revision = namespace?.optInt("revision", -1) ?: -1
            if (client() !== host || error != null || data?.optBoolean("writable") != true || revision < 0) {
                finish("无法读取自定义服务商配置。")
                return@describeEngineSettings
            }
            val currentProviders = namespace?.optJSONObject("value")?.optJSONObject("providers")
            val providers = JSONObject(currentProviders?.toString() ?: "{}")
            providers.put(providerId, JSONObject().apply {
                put("displayName", label)
                put("api", "openai-completions")
                put("baseURL", baseUrl)
                put("apiKeyEnv", credentialRef)
                put("models", JSONArray().apply { put(JSONObject().apply { put("id", modelId) }) })
            })
            host.saveApiKey(credentialRef, token, onSuccess = {
                val patch = JSONObject().apply { put("providers", providers) }
                host.updateEngineSetting(PROVIDER_NAMESPACE, revision, patch) { _, updateError ->
                    if (client() !== host || updateError != null) {
                        finish("服务商配置未保存，请重试。")
                        return@updateEngineSetting
                    }
                    name = ""
                    endpoint = ""
                    model = ""
                    close()
                    finish("已添加 $label，可在对话中选择 $modelId。")
                    onSaved()
                }
            }, onError = { finish("无法保存 API Key，请重试。") })
        }
    }

    private fun finish(status: String) {
        busy = false
        message = status
    }
}

internal fun ViewContainer<*, *>.DshProviderSettingsGroup(
    settings: DshProviderSettings,
    onOpenBuiltInCredential: () -> Unit,
) {
    DshSettingsCardGroupTitle("模型服务商")
    DshSettingsCard {
        DshSettingsRow("", "添加自定义服务商", { "" }, settings::open)
        vif({ settings.expanded }) {
            View {
                attr { padding(0f, 16f, 16f, 16f); flexDirectionColumn() }
                DshConnectionInput("服务商名称", { settings.name }, "自定义名称", { settings.name = it })
                DshConnectionInput("API 地址", { settings.endpoint }, "https://example.com/v1", { settings.endpoint = it })
                DshConnectionInput("模型 ID", { settings.model }, "服务商提供的模型 ID", { settings.model = it })
                DshConnectionInput("API Key", { settings.key }, "", { settings.key = it }, password = true)
                Text {
                    attr {
                        text("使用兼容的 Chat Completions 接口。选择这个模型后，消息会发送到你填写的地址。")
                        marginTop(8f)
                        fontSize(13f)
                        color(DshTheme.secondary)
                    }
                }
                DshInlineButton({ if (settings.busy) "保存中" else "保存服务商" }, { false }, settings::save)
                DshInlineButton({ "取消" }, { false }) { if (!settings.busy) settings.close() }
            }
        }
        DshSettingsRow("", "DeepSeek 官方服务", { "" }, onOpenBuiltInCredential, showDivider = false)
        vif({ settings.message.isNotEmpty() }) {
            Text {
                attr {
                    text(settings.message)
                    fontSize(13f)
                    color(DshTheme.secondary)
                    margin(6f, 16f, 12f, 16f)
                }
            }
        }
    }
}
