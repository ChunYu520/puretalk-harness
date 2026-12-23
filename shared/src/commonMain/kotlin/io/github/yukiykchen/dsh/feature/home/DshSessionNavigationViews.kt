package io.github.yukiykchen.dsh.feature.home

import com.tencent.kuikly.core.base.*
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.ViewContainer
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.directives.vif
import com.tencent.kuikly.core.directives.vfor
import com.tencent.kuikly.core.reactive.collection.ObservableList
import com.tencent.kuikly.core.reactive.handler.*
import com.tencent.kuikly.core.views.*
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Scroller
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import com.tencent.kuikly.core.views.compose.Button
import io.github.yukiykchen.dsh.ui.DshTheme
import io.github.yukiykchen.dsh.ui.isConnectionReadyLabel
import io.github.yukiykchen.dsh.ui.topBarConnectingText
import io.github.yukiykchen.dsh.model.DshSession

fun ViewContainer<*, *>.DshTopBar(
    title: () -> String,
    connection: () -> String,
    onOpenHistory: () -> Unit,
    onNewSession: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    View {
        attr {
            height(70f)
            flexDirectionRow()
            alignItemsCenter()
            paddingLeft(16f)
            paddingRight(16f)
            backgroundColor(DshTheme.canvas)
            zIndex(3)
        }
        DshNavigationButton("menu.svg", false, onOpenHistory)
        View {
            attr {
                flex(1f)
                marginLeft(12f)
                marginRight(8f)
                flexDirectionColumn()
            }
            Text {
                attr {
                    text(title())
                    fontSize(19f)
                    fontWeightBold()
                    color(DshTheme.primary)
                    lines(1)
                }
            }
            View {
                attr { flexDirectionRow(); alignItemsCenter(); marginTop(3f) }
                View {
                    attr {
                        size(6f, 6f)
                        borderRadius(3f)
                        backgroundColor(if (isConnectionReadyLabel(connection())) DshTheme.success else DshTheme.neutral)
                    }
                }
                Text {
                    attr {
                        marginLeft(5f)
                        fontSize(11f)
                        color(DshTheme.secondary)
                        lines(1)
                        text(if (isConnectionReadyLabel(connection())) "会话服务已连接" else topBarConnectingText(connection()))
                    }
                }
            }
        }
        DshNavigationButton("sliders.svg", false, onOpenSettings)
        View { attr { width(6f) } }
        DshNavigationButton("plus.svg", true, onNewSession)
    }
}

private fun ViewContainer<*, *>.DshNavigationButton(icon: String, emphasized: Boolean, onClick: () -> Unit) {
    View {
        attr {
            size(44f, 44f)
            allCenter()
            borderRadius(22f)
            backgroundColor(if (emphasized) DshTheme.action else DshTheme.surface)
        }
        Image {
            attr {
                src(ImageUri.commonAssets(icon))
                tintColor(if (emphasized) DshTheme.surface else DshTheme.primary)
                size(20f, 20f)
            }
        }
        event { click { onClick() } }
    }
}

fun ViewContainer<*, *>.DshSessionRail(
    sessions: () -> ObservableList<DshSession>,
    activeId: () -> String,
    compact: Boolean,
    onSelect: (String) -> Unit,
) {
    View {
        attr {
            if (compact) {
                height(92f)
                flexDirectionRow()
            } else {
                width(236f)
                flexDirectionColumn()
            }
            backgroundColor(Color(0xFFF7F7F8))
            padding(14f)
        }
        Text {
            attr {
                text("会话")
                fontSize(13f)
                color(Color(0xFF6F7378))
                marginBottom(9f)
            }
        }
        if (compact) {
            Scroller {
                attr {
                    flex(1f)
                    flexDirectionRow()
                }
                vfor({ sessions() }) { session ->
                    DshSessionButton(session, activeId() == session.id, onSelect)
                }
            }
        } else {
            Scroller {
                attr { flex(1f) }
                vfor({ sessions() }) { session ->
                    DshSessionButton(session, activeId() == session.id, onSelect)
                }
            }
        }
    }
}

fun ViewContainer<*, *>.DshSessionButton(
    session: DshSession,
    active: Boolean,
    onSelect: (String) -> Unit,
) {
    Button {
        attr {
            height(48f)
            width(if (active) 220f else 220f)
            marginBottom(4f)
            borderRadius(7f)
            backgroundColor(Color(if (active) 0xFFE4EDFD else 0x00000000))
            titleAttr {
                text(session.title)
                color(Color(if (active) 0xFF4176E6 else 0xFF3E4247))
                fontSize(13f)
            }
        }
        event { click { onSelect(session.id) } }
    }
}

fun ViewContainer<*, *>.DshSessionDetailsPanel(
    title: () -> String,
    cwd: () -> String,
    modelLabel: () -> String,
    agentPreset: () -> String,
    running: () -> Boolean,
    queueCount: () -> Int,
    jobCount: () -> Int,
) {
    View {
        attr {
            width(280f)
            height(pagerData.pageViewHeight)
            flexDirectionColumn()
            padding(16f)
            backgroundColor(Color(0xFFF7F9FA))
            border(Border(1f, BorderStyle.SOLID, Color(0xFFE5E8EB)))
        }
        Text {
            attr {
                text("Session")
                fontSize(12f)
                color(Color(0xFF7A8790))
            }
        }
        Text {
            attr {
                text(title())
                marginTop(6f)
                fontSize(17f)
                fontWeightSemiBold()
                color(Color(0xFF1F2933))
                lines(2)
            }
        }
        View {
            attr {
                height(1f)
                marginTop(14f)
                backgroundColor(Color(0xFFE5E8EB))
            }
        }
        DshDetailRow("状态", if (running()) "运行中" else "空闲")
        DshDetailRow("模型", modelLabel())
        vif({ agentPreset().isNotEmpty() }) {
            DshDetailRow("Agent Preset", agentPreset())
        }
        DshDetailRow("队列", "${queueCount()} 条")
        DshDetailRow("后台任务", "${jobCount()} 个")
        vif({ cwd().isNotEmpty() }) {
            DshDetailRow("目录", cwd())
        }
    }
}

fun ViewContainer<*, *>.DshDetailRow(
    label: String,
    value: String,
) {
    View {
        attr {
            minHeight(44f)
            marginTop(10f)
            flexDirectionColumn()
            justifyContentCenter()
        }
        Text {
            attr {
                text(label)
                fontSize(11f)
                color(Color(0xFF8B9298))
            }
        }
        Text {
            attr {
                text(value)
                marginTop(2f)
                fontSize(13f)
                color(Color(0xFF343E47))
                lines(2)
            }
        }
    }
}
