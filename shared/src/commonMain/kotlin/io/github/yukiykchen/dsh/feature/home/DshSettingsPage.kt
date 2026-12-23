package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.directives.vbind
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Modal
import com.tencent.kuikly.core.views.Scroller
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.ui.DshTheme

internal enum class DshSettingsSection(val title: String, val icon: String, val detail: String) {
    PROVIDERS("模型服务商", "context.svg", "自定义 API、官方服务与默认模型"),
    AGENTS("智能体与工具", "tool-skill.svg", "工具并发、子智能体上限"),
    WEB("联网搜索", "tool-web.svg", "搜索结果、频率和计费方式"),
    APPEARANCE("阅读外观", "think.svg", "对话正文与代码字号"),
    PLUGINS("内核插件", "tool-generic.svg", "查看已随应用安装的插件和运行状态"),
}

internal fun ViewContainer<*, *>.DshSettingsPage(
    connectionModeLabel: () -> String,
    localEngine: Boolean,
    engineSettings: DshEngineSettings,
    providerSettings: DshProviderSettings,
    onClose: () -> Unit,
    onOpenConnection: () -> Unit,
    onOpenCredentials: () -> Unit,
    onOpenAbout: () -> Unit,
    onDisconnect: () -> Unit,
) {
    Modal(inWindow = true) {
        attr {
            absolutePositionAllZero()
            backgroundColor(DshTheme.canvas)
            paddingTop(pagerData.statusBarHeight)
            flexDirectionColumn()
        }
        View {
            attr {
                height(56f)
                flexDirectionRow()
                alignItemsCenter()
                paddingLeft(16f)
            }
            View {
                attr {
                    size(44f, 44f)
                    allCenter()
                    borderRadius(22f)
                    backgroundColor(DshTheme.surface)
                }
                Text { attr { text("‹"); color(DshTheme.primary); fontSize(30f) } }
                event {
                    click { if (engineSettings.goBack()) providerSettings.close() else onClose() }
                }
            }
        }
        vbind({ engineSettings.section?.ordinal ?: -1 }) {
            val current = engineSettings.section
            Scroller {
                attr {
                    flex(1f)
                    width(pagerData.pageViewWidth)
                    backgroundColor(DshTheme.canvas)
                    paddingBottom(24f)
                    alignItemsCenter()
                }
                View {
                    attr {
                        width(pagerData.pageViewWidth.coerceAtMost(640f))
                        flexDirectionColumn()
                    }
                    Text {
                        attr {
                            text(current?.title ?: "设置")
                            fontSize(30f)
                            fontWeightBold()
                            color(DshTheme.primary)
                            margin(2f, 20f, 12f, 20f)
                        }
                    }
                    when {
                        current != null -> {
                            if (current == DshSettingsSection.PROVIDERS) {
                                DshProviderSettingsGroup(providerSettings, onOpenCredentials)
                            }
                            if (current == DshSettingsSection.PLUGINS) {
                                DshEnginePluginList(engineSettings)
                            } else {
                                DshEngineSettingsGroups(engineSettings, current)
                            }
                        }
                        else -> {
                            if (localEngine) {
                                DshSettingsCard {
                                    DshSettingsSection.entries.forEachIndexed { index, section ->
                                        DshSettingsRow(section.icon, section.title, { "" }, { engineSettings.open(section) },
                                            subtitle = section.detail,
                                            showDivider = index < DshSettingsSection.entries.lastIndex)
                                    }
                                }
                            } else {
                                DshSettingsCard {
                                    DshSettingsRow("icon-link16.svg", "连接设置", connectionModeLabel, onOpenConnection)
                                    DshSettingsRow("", "断开连接", { "" }, {
                                        onDisconnect()
                                        onClose()
                                    }, danger = true, showChevron = false, showDivider = false)
                                }
                            }
                            DshSettingsCard(topMargin = 14f) {
                                DshSettingsRow("tool-generic.svg", "关于 PureTalk Harness", { "" }, onOpenAbout,
                                    showDivider = false)
                            }
                        }
                    }
                }
            }
        }
    }
}

fun ViewContainer<*, *>.DshSettingsCard(
    topMargin: Float = 0f,
    content: ViewContainer<*, *>.() -> Unit,
) {
    View {
        attr {
            margin(topMargin, 16f, 0f, 16f)
            flexDirectionColumn()
            borderRadius(18f)
            backgroundColor(DshTheme.surface)
        }
        content()
    }
}

fun ViewContainer<*, *>.DshSettingsCardGroupTitle(title: String) {
    Text {
        attr {
            text(title)
            margin(18f, 22f, 8f, 22f)
            fontSize(13f)
            color(DshTheme.secondary)
        }
    }
}

fun ViewContainer<*, *>.DshSettingsRow(
    icon: String,
    title: String,
    value: () -> String,
    onClick: (() -> Unit)?,
    danger: Boolean = false,
    showChevron: Boolean = true,
    showDivider: Boolean = true,
    subtitle: String = "",
) {
    View {
        attr {
            minHeight(if (subtitle.isEmpty()) 52f else 66f)
            flexDirectionRow()
            alignItemsCenter()
            padding(9f, 14f, 9f, 14f)
        }
        if (icon.isNotEmpty()) {
            View {
                attr {
                    size(34f, 34f)
                    allCenter()
                    borderRadius(12f)
                    backgroundColor(DshTheme.accentSurface)
                    marginRight(12f)
                }
                Image {
                    attr {
                        src(ImageUri.commonAssets(icon))
                        size(18f, 18f)
                        tintColor(DshTheme.strongAccent)
                    }
                }
            }
        }
        View {
            attr { flex(1f); flexDirectionColumn() }
            Text {
                attr {
                    text(title)
                    fontSize(15f)
                    color(if (danger) DshTheme.error else DshTheme.primary)
                }
            }
            if (subtitle.isNotEmpty()) {
                Text {
                    attr {
                        text(subtitle)
                        fontSize(12f)
                        color(DshTheme.secondary)
                        marginTop(3f)
                    }
                }
            }
        }
        Text {
            attr {
                text(value())
                maxWidth(128f)
                lines(1)
                marginLeft(6f)
                fontSize(13f)
                color(DshTheme.secondary)
            }
        }
        if (showChevron) {
            Text { attr { text("›"); color(DshTheme.secondary); fontSize(20f); marginLeft(8f) } }
        }
        if (onClick != null) event { click { onClick() } }
    }
    if (showDivider) {
        View { attr { height(1f); margin(0f, 14f, 0f, 14f); backgroundColor(DshTheme.neutralSurface) } }
    }
}
