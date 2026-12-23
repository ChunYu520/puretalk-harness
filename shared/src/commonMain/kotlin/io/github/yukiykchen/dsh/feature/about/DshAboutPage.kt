package io.github.yukiykchen.dsh.feature.about

import com.tencent.kuikly.core.annotations.Page
import com.tencent.kuikly.core.base.Color
import com.tencent.kuikly.core.base.ViewBuilder
import com.tencent.kuikly.core.base.attr.ImageUri
import com.tencent.kuikly.core.module.RouterModule
import com.tencent.kuikly.core.nvi.serialization.json.JSONObject
import com.tencent.kuikly.core.views.Image
import com.tencent.kuikly.core.views.Scroller
import com.tencent.kuikly.core.views.Text
import com.tencent.kuikly.core.views.View
import io.github.yukiykchen.dsh.platform.BasePager
import io.github.yukiykchen.dsh.ui.PURETALK_APP_NAME

private const val ABOUT_PAGE = "about"

internal fun BasePager.openDshAboutPage() {
    acquireModule<RouterModule>(RouterModule.MODULE_NAME).openPage(ABOUT_PAGE, JSONObject())
}

@Page(ABOUT_PAGE)
class DshAboutPage : BasePager() {
    override fun body(): ViewBuilder {
        val page = this
        return {
            View {
                attr {
                    flex(1f)
                    flexDirectionColumn()
                    paddingTop(pagerData.statusBarHeight)
                    backgroundColor(Color.WHITE)
                }
                View {
                    attr {
                        height(52f)
                        flexDirectionRow()
                        alignItemsCenter()
                        paddingLeft(16f)
                        paddingRight(16f)
                    }
                    View {
                        attr { size(44f, 44f); allCenter() }
                        Image { attr { src(ImageUri.commonAssets("chevron-left.svg")); size(20f, 20f) } }
                        event { click { page.closeAbout() } }
                    }
                    Text { attr { text("关于"); fontSize(17f); fontWeightBold(); color(Color(0xFF0F1115)) } }
                }
                Scroller {
                    attr {
                        flex(1f)
                        padding(24f, 24f, 24f, 24f)
                    }
                    Text {
                        attr {
                            text(PURETALK_APP_NAME)
                            fontSize(24f)
                            fontWeightBold()
                            color(Color(0xFF0F1115))
                        }
                    }
                    Text {
                        attr {
                            text("PureTalk Harness 基于 DeepSeek Harness 二次开发。鸿蒙客户端沿用社区项目 DeepSeek Harness Mobile 的 ohosApp 与 Kotlin/Kuikly 共享层。")
                            marginTop(12f)
                            fontSize(15f)
                            lineHeight(23f)
                            lines(Int.MAX_VALUE)
                            color(Color(0xFF61666B))
                        }
                    }
                }
            }
        }
    }

    private fun closeAbout() = acquireModule<RouterModule>(RouterModule.MODULE_NAME).closePage()
}
